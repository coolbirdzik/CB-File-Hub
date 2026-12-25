//! Permanent deletion of exact approved targets, on bounded Rust workers.
//! Recycle Bin operations deliberately remain with the Windows Shell.
//!
//! Progress counters: 0 targets finished, 1 targets requested, 2 targets
//! failed, 3 file bytes removed so far. A directory is removed file by file,
//! so counter 3 and the current path move while a large folder is still being
//! deleted instead of jumping when it ends.
use crate::{
    job::Job,
    wire::{Reader, Writer},
};
use std::{
    fs, io,
    path::{Component, Path},
    sync::{
        atomic::{AtomicUsize, Ordering},
        Arc,
    },
};

fn delete_target(path: &Path, job: Option<&Job>) -> io::Result<()> {
    // Never interpret an empty/relative path or a volume root as a target.
    if !path.is_absolute()
        || path.file_name().is_none()
        || path
            .components()
            .any(|part| matches!(part, Component::ParentDir))
    {
        return Err(io::Error::new(
            io::ErrorKind::InvalidInput,
            "expected an absolute file or directory target",
        ));
    }
    let metadata = match fs::symlink_metadata(path) {
        Ok(metadata) => metadata,
        Err(error) if error.kind() == io::ErrorKind::NotFound => return Ok(()),
        Err(error) => return Err(error),
    };
    #[cfg(windows)]
    {
        use std::os::windows::fs::MetadataExt;
        // Delete directory symlinks and junctions themselves, never their target.
        let attributes = metadata.file_attributes();
        if attributes & 0x400 != 0 && attributes & 0x10 != 0 {
            return fs::remove_dir(path);
        }
    }
    let result = if metadata.is_dir() {
        remove_dir_tree(path, job)
    } else {
        fs::remove_file(path).inspect(|()| {
            if let Some(job) = job {
                job.add_counter(3, metadata.len());
            }
        })
    };
    match result {
        Err(error) if error.kind() == io::ErrorKind::NotFound => match fs::symlink_metadata(path) {
            Err(check) if check.kind() == io::ErrorKind::NotFound => Ok(()),
            _ => Err(error),
        },
        other => other,
    }
}

/// Windows: removes the tree file by file through directory handles, like
/// std's `remove_dir_all`, so a directory replaced by a link mid-walk is
/// never followed. Progress is reported as on Unix.
#[cfg(windows)]
fn remove_dir_tree(path: &Path, job: Option<&Job>) -> io::Result<()> {
    crate::win_tree::remove(path, job)
}

#[cfg(not(any(unix, windows)))]
fn remove_dir_tree(path: &Path, _job: Option<&Job>) -> io::Result<()> {
    fs::remove_dir_all(path)
}

/// Unix: removes the tree file by file through directory descriptors opened
/// with `O_NOFOLLOW`, like std's `remove_dir_all`, so a directory swapped for
/// a link mid-walk is refused rather than followed. Each removed file adds
/// its size to counter 3 and becomes the current path.
#[cfg(unix)]
fn remove_dir_tree(path: &Path, job: Option<&Job>) -> io::Result<()> {
    use rustix::{
        fd::AsFd,
        fs::{openat, Mode, OFlags, CWD},
    };
    let (Some(parent), Some(name)) = (path.parent(), path.file_name()) else {
        return Err(io::Error::new(
            io::ErrorKind::InvalidInput,
            "expected a directory with a parent",
        ));
    };
    // Parent components resolve normally, as they do for std.
    let parent_fd = openat(
        CWD,
        parent,
        OFlags::RDONLY | OFlags::DIRECTORY | OFlags::CLOEXEC,
        Mode::empty(),
    )?;
    unix_tree::remove(parent_fd.as_fd(), name, path, job)
}

#[cfg(unix)]
mod unix_tree {
    use super::Job;
    use rustix::{
        fd::{AsFd, BorrowedFd},
        fs::{openat, statat, unlinkat, AtFlags, Dir, FileType, Mode, OFlags},
        io::Errno,
    };
    use std::{ffi::OsStr, ffi::OsString, io, os::unix::ffi::OsStrExt, path::Path};

    fn gone(error: &Errno) -> bool {
        *error == Errno::NOENT
    }

    /// Removes directory [name] inside [parent]; [display] is its full path.
    pub fn remove(
        parent: BorrowedFd<'_>,
        name: &OsStr,
        display: &Path,
        job: Option<&Job>,
    ) -> io::Result<()> {
        let dir_fd = openat(
            parent,
            name,
            OFlags::RDONLY | OFlags::DIRECTORY | OFlags::NOFOLLOW | OFlags::CLOEXEC,
            Mode::empty(),
        )?;
        // Read the whole listing first: removing entries while readdir is
        // still running can skip some on macOS. Dir uses its own descriptor,
        // released here, so only one descriptor is held per tree level.
        let mut names = Vec::<OsString>::new();
        {
            let mut dir = Dir::read_from(dir_fd.as_fd())?;
            while let Some(entry) = dir.read() {
                let entry = entry?;
                let bytes = entry.file_name().to_bytes();
                if bytes != b"." && bytes != b".." {
                    names.push(OsStr::from_bytes(bytes).to_owned());
                }
            }
        }
        for child in &names {
            if job.is_some_and(|job| job.cancelled()) {
                return Err(io::Error::new(io::ErrorKind::Interrupted, "cancelled"));
            }
            let stat = match statat(dir_fd.as_fd(), child.as_os_str(), AtFlags::SYMLINK_NOFOLLOW) {
                Ok(stat) => stat,
                Err(error) if gone(&error) => continue,
                Err(error) => return Err(error.into()),
            };
            let child_path = display.join(child);
            if FileType::from_raw_mode(stat.st_mode as _) == FileType::Directory {
                remove(dir_fd.as_fd(), child, &child_path, job)?;
                continue;
            }
            match unlinkat(dir_fd.as_fd(), child.as_os_str(), AtFlags::empty()) {
                Ok(()) => {
                    if let Some(job) = job {
                        job.add_counter(3, stat.st_size.max(0) as u64);
                        if let Some(text) = child_path.to_str() {
                            job.set_current(text);
                        }
                    }
                }
                Err(error) if gone(&error) => {}
                Err(error) => return Err(error.into()),
            }
        }
        drop(dir_fd);
        match unlinkat(parent, name, AtFlags::REMOVEDIR) {
            Err(error) if gone(&error) => Ok(()),
            other => other.map_err(Into::into),
        }
    }
}

pub fn start(port: i64, config: &[u8]) -> Option<Arc<Job>> {
    let mut r = Reader::new(config);
    let paths = r.strs()?;
    let concurrency = (r.u32()? as usize).clamp(1, 8);
    if !r.is_empty() {
        return None;
    }
    Some(Job::spawn(port, "cb_permanent_delete", move |job| {
        let next = AtomicUsize::new(0);
        job.set_counter(1, paths.len() as u64);
        std::thread::scope(|scope| {
            for _ in 0..concurrency.min(paths.len()) {
                let paths = &paths;
                let next = &next;
                scope.spawn(move || loop {
                    if job.cancelled() {
                        break;
                    }
                    let index = next.fetch_add(1, Ordering::Relaxed);
                    let Some(path) = paths.get(index) else {
                        break;
                    };
                    job.set_current(path);
                    let result = delete_target(Path::new(path), Some(job));
                    let mut record = Writer::default();
                    record.u32(index as u32);
                    match result {
                        Ok(()) => {
                            record.i64(0);
                            record.str("");
                        }
                        Err(error) => {
                            record.i64(i64::from(error.raw_os_error().unwrap_or(-1)));
                            record.str(&error.to_string());
                            job.add_counter(2, 1);
                        }
                    }
                    // Append whole records so Dart never observes a partial one.
                    job.append(&record.into_bytes());
                    job.add_counter(0, 1);
                });
            }
        });
        Ok(())
    }))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::job::{testing::wait, JOB_DONE};
    use std::time::{SystemTime, UNIX_EPOCH};

    #[test]
    fn deletes_only_requested_targets_and_reports_every_result() {
        let root = std::env::temp_dir().join(format!(
            "cb_delete_{}_{}",
            std::process::id(),
            SystemTime::now()
                .duration_since(UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        fs::create_dir_all(root.join("selected/deep")).unwrap();
        fs::write(root.join("selected/deep/file"), "delete").unwrap();
        fs::write(root.join("keep"), "keep").unwrap();
        let mut config = Writer::default();
        config.u32(3);
        config.str(root.join("selected").to_str().unwrap());
        config.str(root.join("missing").to_str().unwrap());
        config.str(""); // Invalid input must not fall back to deleting cwd.
        config.u32(4);
        let job = start(0, &config.into_bytes()).unwrap();
        let (state, output) = wait(&job);
        assert_eq!(state, JOB_DONE);
        let mut r = Reader::new(&output);
        let mut outcomes = Vec::new();
        while !r.is_empty() {
            outcomes.push((r.u32().unwrap(), r.i64().unwrap(), r.str().unwrap()));
        }
        outcomes.sort_by_key(|outcome| outcome.0);
        assert_eq!(outcomes.len(), 3);
        assert_eq!(outcomes[0].1, 0);
        assert_eq!(outcomes[1].1, 0);
        assert_ne!(outcomes[2].1, 0);
        assert!(!root.join("selected").exists());
        assert_eq!(fs::read_to_string(root.join("keep")).unwrap(), "keep");
        assert_eq!(job.progress().0[..3], [3, 3, 1]);
        fs::remove_dir_all(root).unwrap();
    }

    #[cfg(unix)]
    #[test]
    fn directory_progress_counts_bytes_of_every_removed_file() {
        let root = std::env::temp_dir().join(format!(
            "cb_delete_bytes_{}_{}",
            std::process::id(),
            SystemTime::now()
                .duration_since(UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        fs::create_dir_all(root.join("selected/a/b")).unwrap();
        fs::write(root.join("selected/one"), [0u8; 100]).unwrap();
        fs::write(root.join("selected/a/two"), [0u8; 20]).unwrap();
        fs::write(root.join("selected/a/b/three"), [0u8; 3]).unwrap();
        fs::create_dir_all(root.join("outside")).unwrap();
        fs::write(root.join("outside/keep"), "keep").unwrap();
        std::os::unix::fs::symlink(root.join("outside"), root.join("selected/a/link")).unwrap();
        let mut config = Writer::default();
        config.u32(1);
        config.str(root.join("selected").to_str().unwrap());
        config.u32(1);
        let job = start(0, &config.into_bytes()).unwrap();
        let (state, output) = wait(&job);
        assert_eq!(state, JOB_DONE);
        let mut r = Reader::new(&output);
        assert_eq!((r.u32().unwrap(), r.i64().unwrap()), (0, 0));
        assert!(!root.join("selected").exists());
        assert_eq!(
            fs::read_to_string(root.join("outside/keep")).unwrap(),
            "keep"
        );
        // The link is removed as an entry; its length is not file content
        // inside the tree, but it is removed space, so it is counted too.
        let link_len = root.join("outside").to_str().unwrap().len() as u64;
        assert_eq!(job.progress().0[3], 123 + link_len);
        fs::remove_dir_all(root).unwrap();
    }

    #[test]
    fn directory_links_do_not_delete_their_destination() {
        let root = std::env::temp_dir().join(format!(
            "cb_delete_links_{}_{}",
            std::process::id(),
            SystemTime::now()
                .duration_since(UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        fs::create_dir_all(root.join("outside")).unwrap();
        fs::create_dir_all(root.join("selected")).unwrap();
        fs::write(root.join("outside/keep"), "keep").unwrap();
        #[cfg(windows)]
        let linked =
            std::os::windows::fs::symlink_dir(root.join("outside"), root.join("selected/link"));
        #[cfg(not(windows))]
        let linked = std::os::unix::fs::symlink(root.join("outside"), root.join("selected/link"));
        if let Err(error) = linked {
            // Windows without Developer Mode requires symlink privilege.
            assert_eq!(error.raw_os_error(), Some(1314));
            fs::remove_dir_all(root).unwrap();
            return;
        }
        delete_target(&root.join("selected/link"), None).unwrap();
        assert_eq!(
            fs::read_to_string(root.join("outside/keep")).unwrap(),
            "keep"
        );
        #[cfg(windows)]
        std::os::windows::fs::symlink_dir(root.join("outside"), root.join("selected/link"))
            .unwrap();
        #[cfg(not(windows))]
        std::os::unix::fs::symlink(root.join("outside"), root.join("selected/link")).unwrap();
        delete_target(&root.join("selected"), None).unwrap();
        assert_eq!(
            fs::read_to_string(root.join("outside/keep")).unwrap(),
            "keep"
        );
        fs::remove_dir_all(root).unwrap();
    }

    #[cfg(windows)]
    #[test]
    fn reports_locked_target_and_continues_with_other_targets() {
        use std::os::windows::fs::OpenOptionsExt;
        let root = std::env::temp_dir().join(format!(
            "cb_delete_locked_{}_{}",
            std::process::id(),
            SystemTime::now()
                .duration_since(UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        fs::create_dir_all(&root).unwrap();
        fs::write(root.join("locked"), "keep").unwrap();
        fs::write(root.join("other"), "delete").unwrap();
        let held = fs::OpenOptions::new()
            .read(true)
            .share_mode(0)
            .open(root.join("locked"))
            .unwrap();
        let mut config = Writer::default();
        config.u32(2);
        config.str(root.join("locked").to_str().unwrap());
        config.str(root.join("other").to_str().unwrap());
        config.u32(2);
        let (state, output) = wait(&start(0, &config.into_bytes()).unwrap());
        assert_eq!(state, JOB_DONE);
        let mut r = Reader::new(&output);
        let mut codes = [0, -1];
        while !r.is_empty() {
            let index = r.u32().unwrap() as usize;
            codes[index] = r.i64().unwrap();
            let message = r.str().unwrap();
            assert_eq!(message.is_empty(), codes[index] == 0);
        }
        assert!(
            codes[0] == 32 || codes[0] == 5,
            "expected sharing violation/access denied: {codes:?}"
        );
        assert_eq!(codes[1], 0);
        assert!(!root.join("other").exists());
        drop(held);
        assert_eq!(fs::read_to_string(root.join("locked")).unwrap(), "keep");
        fs::remove_dir_all(root).unwrap();
    }

    #[cfg(windows)]
    #[test]
    fn windows_directory_progress_counts_bytes_and_spares_junction_targets() {
        let root = std::env::temp_dir().join(format!(
            "cb_delete_win_{}_{}",
            std::process::id(),
            SystemTime::now()
                .duration_since(UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        let selected = root.join("selected");
        // Deeper than MAX_PATH, as node_modules folders get.
        let deep = (0..12).fold(selected.join("a"), |dir, _| dir.join("n".repeat(30)));
        fs::create_dir_all(&deep).unwrap();
        fs::write(selected.join("one"), [0u8; 100]).unwrap();
        fs::write(selected.join("a/t\u{1ec7}p hai"), [0u8; 20]).unwrap();
        fs::write(deep.join("three"), [0u8; 3]).unwrap();
        let read_only = selected.join("a/read-only");
        fs::write(&read_only, [0u8; 7]).unwrap();
        let mut permissions = fs::metadata(&read_only).unwrap().permissions();
        permissions.set_readonly(true);
        fs::set_permissions(&read_only, permissions).unwrap();
        fs::create_dir_all(root.join("outside")).unwrap();
        fs::write(root.join("outside/keep"), "keep").unwrap();
        // Junctions need no privilege, unlike symlinks.
        let made = std::process::Command::new("cmd")
            .args(["/c", "mklink", "/J"])
            .arg(selected.join("a").join("link"))
            .arg(root.join("outside"))
            .output()
            .unwrap();
        assert!(made.status.success(), "{made:?}");

        let mut config = Writer::default();
        config.u32(1);
        config.str(selected.to_str().unwrap());
        config.u32(1);
        let job = start(0, &config.into_bytes()).unwrap();
        let (state, output) = wait(&job);
        assert_eq!(state, JOB_DONE);
        let mut r = Reader::new(&output);
        assert_eq!((r.u32().unwrap(), r.i64().unwrap()), (0, 0));
        assert!(!selected.exists());
        assert_eq!(
            fs::read_to_string(root.join("outside/keep")).unwrap(),
            "keep"
        );
        assert_eq!(job.progress().0[3], 130);
        fs::remove_dir_all(root).unwrap();
    }

    #[cfg(windows)]
    #[test]
    fn windows_directory_bytes_advance_before_the_folder_is_gone() {
        let root = std::env::temp_dir().join(format!(
            "cb_delete_live_{}_{}",
            std::process::id(),
            SystemTime::now()
                .duration_since(UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        for dir in 0..20 {
            fs::create_dir_all(root.join(dir.to_string())).unwrap();
            for file in 0..100 {
                fs::write(root.join(format!("{dir}/{file}")), [0u8; 10]).unwrap();
            }
        }
        let mut config = Writer::default();
        config.u32(1);
        config.str(root.to_str().unwrap());
        config.u32(1);
        let job = start(0, &config.into_bytes()).unwrap();
        let mut partial = 0;
        while job.poll().0 == crate::job::JOB_RUNNING {
            let bytes = job.progress().0[3];
            if bytes > 0 && bytes < 20_000 {
                partial += 1;
            }
            std::thread::yield_now();
        }
        assert!(partial > 0, "no progress seen inside the folder");
        assert_eq!(job.progress().0[3], 20_000);
        assert!(!root.exists());
    }

    #[cfg(windows)]
    #[test]
    fn windows_locked_child_fails_the_folder_with_its_own_error() {
        use std::os::windows::fs::OpenOptionsExt;
        let root =
            std::env::temp_dir().join(format!("cb_delete_child_lock_{}", std::process::id()));
        fs::create_dir_all(root.join("sub")).unwrap();
        fs::write(root.join("sub/locked"), "keep").unwrap();
        let held = fs::OpenOptions::new()
            .read(true)
            .share_mode(0)
            .open(root.join("sub/locked"))
            .unwrap();
        let error = delete_target(&root, None).unwrap_err();
        assert_eq!(error.raw_os_error(), Some(32));
        drop(held);
        delete_target(&root, None).unwrap();
        assert!(!root.exists());
    }
}

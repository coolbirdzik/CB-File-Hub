//! Windows directory removal that reports every file as it goes.
//!
//! `std::fs::remove_dir_all` says nothing until the whole tree is gone, so
//! the Disk Cleaner's bar stood still for as long as a large folder took.
//! This does the same walk, and keeps std's protection against a directory
//! being swapped for a junction mid-walk: every child is opened relative to
//! its parent's handle, links are never followed, and entries are deleted
//! through the handle that was opened, never by looking a path up again.

use std::ffi::c_void;
use std::fs::{File, OpenOptions};
use std::io;
use std::mem::size_of;
use std::os::windows::fs::{MetadataExt, OpenOptionsExt};
use std::os::windows::io::{AsRawHandle, FromRawHandle};
use std::path::Path;
use std::ptr;
use std::sync::atomic::{AtomicU32, Ordering};
use std::thread;
use std::time::Duration;

use windows_sys::Wdk::Foundation::OBJECT_ATTRIBUTES;
use windows_sys::Wdk::Storage::FileSystem::{
    NtOpenFile, FILE_DIRECTORY_FILE, FILE_OPEN_FOR_BACKUP_INTENT, FILE_OPEN_REPARSE_POINT,
    FILE_SYNCHRONOUS_IO_NONALERT,
};
use windows_sys::Win32::Foundation::{
    GetLastError, RtlNtStatusToDosError, ERROR_DIR_NOT_EMPTY, ERROR_FILE_NOT_FOUND,
    ERROR_INVALID_FUNCTION, ERROR_INVALID_PARAMETER, ERROR_NOT_SUPPORTED, ERROR_NO_MORE_FILES,
    ERROR_PATH_NOT_FOUND, ERROR_SHARING_VIOLATION, HANDLE, OBJ_DONT_REPARSE, STATUS_DELETE_PENDING,
    STATUS_INVALID_PARAMETER, UNICODE_STRING,
};
use windows_sys::Win32::Storage::FileSystem::{
    FileDispositionInfo, FileDispositionInfoEx, FileIdBothDirectoryInfo,
    FileIdBothDirectoryRestartInfo, GetFileInformationByHandleEx, SetFileInformationByHandle,
    DELETE, FILE_ATTRIBUTE_DIRECTORY, FILE_ATTRIBUTE_REPARSE_POINT, FILE_DISPOSITION_FLAG_DELETE,
    FILE_DISPOSITION_FLAG_IGNORE_READONLY_ATTRIBUTE, FILE_DISPOSITION_FLAG_POSIX_SEMANTICS,
    FILE_DISPOSITION_INFO, FILE_DISPOSITION_INFO_EX, FILE_FLAG_BACKUP_SEMANTICS,
    FILE_FLAG_OPEN_REPARSE_POINT, FILE_ID_BOTH_DIR_INFO, FILE_LIST_DIRECTORY, FILE_SHARE_DELETE,
    FILE_SHARE_READ, FILE_SHARE_WRITE, SYNCHRONIZE,
};
use windows_sys::Win32::System::IO::IO_STATUS_BLOCK;

use crate::job::Job;

/// Set on reparse tags that name another location (symlinks, junctions), as
/// opposed to cloud placeholders, which are ordinary folders with a tag.
const NAME_SURROGATE: u32 = 0x2000_0000;

/// A scanner or indexer can hold an entry for a moment after it was deleted.
const RETRIES: u32 = 8;

struct Entry {
    name: Vec<u16>,
    is_dir: bool,
    /// A symlink or junction: removed itself, its destination untouched.
    is_link: bool,
    size: u64,
}

/// Removes the directory at [path] and everything in it. Stops at the first
/// entry that cannot be removed. Each removed file adds its size to counter 3
/// and becomes the current path.
pub fn remove(path: &Path, job: Option<&Job>) -> io::Result<()> {
    let dir = OpenOptions::new()
        .access_mode(FILE_LIST_DIRECTORY | SYNCHRONIZE)
        .custom_flags(FILE_FLAG_BACKUP_SEMANTICS | FILE_FLAG_OPEN_REPARSE_POINT)
        .open(path)?;
    let attributes = dir.metadata()?.file_attributes();
    if attributes & FILE_ATTRIBUTE_DIRECTORY == 0 {
        return Err(io::Error::new(
            io::ErrorKind::NotADirectory,
            "expected a directory",
        ));
    }
    remove_open(dir, path, job)
}

fn remove_open(dir: File, display: &Path, job: Option<&Job>) -> io::Result<()> {
    for entry in list(&dir)? {
        if job.is_some_and(|job| job.cancelled()) {
            return Err(io::Error::new(io::ErrorKind::Interrupted, "cancelled"));
        }
        let child_path = display.join(String::from_utf16_lossy(&entry.name));
        if entry.is_dir && !entry.is_link {
            let access = FILE_LIST_DIRECTORY | SYNCHRONIZE;
            match open_child(&dir, &entry.name, access, FILE_DIRECTORY_FILE) {
                Ok(child) => remove_open(child, &child_path, job)?,
                Err(error) if gone(&error) => {}
                Err(error) => return Err(error),
            }
            continue;
        }
        match open_child(&dir, &entry.name, DELETE, 0).and_then(|file| delete(&file)) {
            Ok(()) => {
                if let Some(job) = job {
                    job.add_counter(3, entry.size);
                    if let Some(text) = child_path.to_str() {
                        job.set_current(text);
                    }
                }
            }
            Err(error) if gone(&error) => {}
            Err(error) => return Err(error),
        }
    }
    let mut attempt = 0;
    loop {
        // An empty name reopens the directory itself, still not by path.
        match open_child(&dir, &[], DELETE, FILE_DIRECTORY_FILE).and_then(|own| delete(&own)) {
            Ok(()) => return Ok(()),
            Err(error) if gone(&error) => return Ok(()),
            Err(error) if attempt < RETRIES && transient(&error) => {
                attempt += 1;
                thread::sleep(Duration::from_millis(u64::from(attempt) * 5));
            }
            Err(error) => return Err(error),
        }
    }
}

fn code(error: &io::Error) -> u32 {
    error.raw_os_error().unwrap_or(0) as u32
}

fn gone(error: &io::Error) -> bool {
    matches!(code(error), ERROR_FILE_NOT_FOUND | ERROR_PATH_NOT_FOUND)
}

fn transient(error: &io::Error) -> bool {
    matches!(code(error), ERROR_DIR_NOT_EMPTY | ERROR_SHARING_VIOLATION)
}

/// Opens [name] inside [parent] without following a link.
fn open_child(parent: &File, name: &[u16], access: u32, options: u32) -> io::Result<File> {
    // Older systems reject OBJ_DONT_REPARSE; remember that after one failure.
    static ATTRIBUTES: AtomicU32 = AtomicU32::new(OBJ_DONT_REPARSE);

    let bytes = u16::try_from(name.len() * 2)
        .map_err(|_| io::Error::new(io::ErrorKind::InvalidInput, "file name too long"))?;
    let object_name = UNICODE_STRING {
        Length: bytes,
        MaximumLength: bytes,
        Buffer: name.as_ptr().cast_mut(),
    };
    loop {
        let attributes = ATTRIBUTES.load(Ordering::Relaxed);
        let object = OBJECT_ATTRIBUTES {
            Length: size_of::<OBJECT_ATTRIBUTES>() as u32,
            RootDirectory: parent.as_raw_handle(),
            ObjectName: &object_name,
            Attributes: attributes,
            SecurityDescriptor: ptr::null(),
            SecurityQualityOfService: ptr::null(),
        };
        let mut handle: HANDLE = ptr::null_mut();
        let mut status_block = IO_STATUS_BLOCK::default();
        // Synchronous I/O is only valid together with SYNCHRONIZE.
        let sync = if access & SYNCHRONIZE != 0 {
            FILE_SYNCHRONOUS_IO_NONALERT
        } else {
            0
        };
        // SAFETY: every pointer refers to a local that outlives the call.
        let status = unsafe {
            NtOpenFile(
                &mut handle,
                access,
                &object,
                &mut status_block,
                FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                FILE_OPEN_REPARSE_POINT | FILE_OPEN_FOR_BACKUP_INTENT | sync | options,
            )
        };
        if status >= 0 {
            // SAFETY: the call succeeded, so the handle is open and ours.
            return Ok(unsafe { File::from_raw_handle(handle) });
        }
        if status == STATUS_INVALID_PARAMETER && attributes != 0 {
            ATTRIBUTES.store(0, Ordering::Relaxed);
            continue;
        }
        // Already deleted, waiting for someone's last handle to close.
        let code = if status == STATUS_DELETE_PENDING {
            ERROR_FILE_NOT_FOUND
        } else {
            unsafe { RtlNtStatusToDosError(status) }
        };
        return Err(io::Error::from_raw_os_error(code as i32));
    }
}

/// Deletes the entry [file] was opened on.
fn delete(file: &File) -> io::Result<()> {
    let info = FILE_DISPOSITION_INFO_EX {
        // POSIX semantics free the name at once, so the parent is really
        // empty when its turn comes.
        Flags: FILE_DISPOSITION_FLAG_DELETE
            | FILE_DISPOSITION_FLAG_POSIX_SEMANTICS
            | FILE_DISPOSITION_FLAG_IGNORE_READONLY_ATTRIBUTE,
    };
    // SAFETY: the buffer is a live value of the type the class expects.
    let ok = unsafe {
        SetFileInformationByHandle(
            file.as_raw_handle(),
            FileDispositionInfoEx,
            ptr::from_ref(&info).cast::<c_void>(),
            size_of::<FILE_DISPOSITION_INFO_EX>() as u32,
        )
    };
    if ok != 0 {
        return Ok(());
    }
    let error = io::Error::last_os_error();
    // FAT, exFAT and many network shares only know the older request.
    if !matches!(
        code(&error),
        ERROR_NOT_SUPPORTED | ERROR_INVALID_PARAMETER | ERROR_INVALID_FUNCTION
    ) {
        return Err(error);
    }
    let info = FILE_DISPOSITION_INFO { DeleteFile: true };
    // SAFETY: as above.
    let ok = unsafe {
        SetFileInformationByHandle(
            file.as_raw_handle(),
            FileDispositionInfo,
            ptr::from_ref(&info).cast::<c_void>(),
            size_of::<FILE_DISPOSITION_INFO>() as u32,
        )
    };
    if ok != 0 {
        Ok(())
    } else {
        Err(io::Error::last_os_error())
    }
}

/// The whole listing of [dir]: deleting while it is still being read could
/// skip entries.
fn list(dir: &File) -> io::Result<Vec<Entry>> {
    // u64 storage keeps the records 8-byte aligned.
    let mut buffer = vec![0u64; 64 * 1024 / 8];
    let mut class = FileIdBothDirectoryRestartInfo;
    let mut entries = Vec::new();
    loop {
        // SAFETY: the buffer is writable for the length passed.
        let ok = unsafe {
            GetFileInformationByHandleEx(
                dir.as_raw_handle(),
                class,
                buffer.as_mut_ptr().cast::<c_void>(),
                (buffer.len() * 8) as u32,
            )
        };
        class = FileIdBothDirectoryInfo;
        if ok == 0 {
            let error = unsafe { GetLastError() };
            // FAT volumes report an empty root listing as "not found".
            if error == ERROR_NO_MORE_FILES || error == ERROR_FILE_NOT_FOUND {
                return Ok(entries);
            }
            return Err(io::Error::from_raw_os_error(error as i32));
        }
        let base = buffer.as_ptr().cast::<u8>();
        let mut offset = 0usize;
        loop {
            // SAFETY: the API fills the buffer with a chain of records, each
            // starting at an 8-aligned offset given by NextEntryOffset.
            let info = unsafe { &*base.add(offset).cast::<FILE_ID_BOTH_DIR_INFO>() };
            let name = unsafe {
                std::slice::from_raw_parts(
                    ptr::addr_of!(info.FileName).cast::<u16>(),
                    info.FileNameLength as usize / 2,
                )
            };
            const DOT: u16 = b'.' as u16;
            if name != [DOT] && name != [DOT, DOT] {
                let attributes = info.FileAttributes;
                entries.push(Entry {
                    name: name.to_vec(),
                    is_dir: attributes & FILE_ATTRIBUTE_DIRECTORY != 0,
                    // EaSize holds the reparse tag of a reparse point.
                    is_link: attributes & FILE_ATTRIBUTE_REPARSE_POINT != 0
                        && info.EaSize & NAME_SURROGATE != 0,
                    size: info.EndOfFile.max(0) as u64,
                });
            }
            if info.NextEntryOffset == 0 {
                break;
            }
            offset += info.NextEntryOffset as usize;
        }
    }
}

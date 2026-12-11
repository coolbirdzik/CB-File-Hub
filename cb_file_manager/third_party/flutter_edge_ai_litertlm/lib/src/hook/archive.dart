import 'dart:io';

/// Extracts a verified bundle without letting Git Bash's GNU tar interpret a
/// Windows drive letter in the archive path as a remote host.
Future<ProcessResult> extractNativeArchive(
  File archive,
  Directory destination,
) {
  var tar = 'tar';
  if (Platform.isWindows) {
    final windows =
        Platform.environment['SYSTEMROOT'] ?? Platform.environment['WINDIR'];
    if (windows == null || windows.isEmpty) {
      throw StateError('Cannot locate Windows tar.exe: SYSTEMROOT is missing.');
    }
    // An absolute executable also avoids GNU tar when Git's usr/bin leads PATH
    // in GitHub Actions or in the local bash build recipes.
    tar = '$windows\\System32\\tar.exe';
  }
  return Process.run(tar, ['-xzf', archive.path, '-C', destination.path]);
}

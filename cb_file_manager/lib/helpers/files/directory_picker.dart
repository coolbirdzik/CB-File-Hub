import 'package:file_picker/file_picker.dart';

/// Asks the user for a folder and returns its filesystem path, or `null` when
/// they cancel.
///
/// The single place that calls the deprecated [FilePicker.getDirectoryPath].
/// Its replacement, `pickDirectory()`, returns a `content://` tree URI on
/// Android, which `dart:io` cannot open; every caller here needs a real path
/// (the app holds MANAGE_EXTERNAL_STORAGE to read it).
Future<String?> pickDirectoryPath({
  String? dialogTitle,
  String? initialDirectory,
  WindowsOptions windowsOptions = const WindowsOptions(),
}) {
  // ignore: deprecated_member_use
  return FilePicker.getDirectoryPath(
    dialogTitle: dialogTitle,
    initialDirectory: initialDirectory,
    windowsOptions: windowsOptions,
  );
}

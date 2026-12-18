import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:material_ui/material_ui.dart';
import 'package:win32/win32.dart' as win32;

import '../../../config/languages/app_localizations.dart';
import '../../../services/disk_cleaner/disk_tree_node.dart';

/// The "Last modified" line of one scanned file or folder.
///
/// The date is read when the line is shown instead of being carried by every
/// scanned node, so it is the entry's own date, as in its Properties: a folder
/// changes when something directly inside it is added, removed or renamed.
class CleanerModifiedDate extends StatefulWidget {
  CleanerModifiedDate({
    super.key,
    required this.node,
    required this.formatDate,
    this.style,
  }) : _entries = node.children;

  final DiskTreeNode node;
  final String Function(DateTime date) formatDate;
  final TextStyle? style;

  /// Refreshing or cleaning a folder keeps its node but replaces this list,
  /// which is also when the folder's own date changes.
  final List<DiskTreeNode> _entries;

  @override
  State<CleanerModifiedDate> createState() => _CleanerModifiedDateState();
}

class _CleanerModifiedDateState extends State<CleanerModifiedDate> {
  DateTime? _modified;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(CleanerModifiedDate oldWidget) {
    super.didUpdateWidget(oldWidget);
    final sameNode = identical(oldWidget.node, widget.node);
    if (sameNode && identical(oldWidget._entries, widget._entries)) return;
    if (!sameNode) _modified = null;
    _load();
  }

  Future<void> _load() async {
    final node = widget.node;
    final entries = widget._entries;
    final modified = await readCleanerModifiedDate(node.fullPath);
    if (!mounted ||
        !identical(node, widget.node) ||
        !identical(entries, widget._entries)) {
      return;
    }
    setState(() => _modified = modified);
  }

  @override
  Widget build(BuildContext context) {
    final modified = _modified;
    // An empty line keeps its height, so a row does not grow with its date.
    return Text(
      modified == null
          ? ''
          : AppLocalizations.of(
              context,
            )!.cleanerOldFilesModified(widget.formatDate(modified)),
      style: widget.style,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// When [path] was last modified, or null if it is missing or unreadable.
@visibleForTesting
Future<DateTime?> readCleanerModifiedDate(String path) async {
  final stat = await FileStat.stat(path);
  if (stat.type != FileSystemEntityType.notFound) return stat.modified;
  return Platform.isWindows ? _modifiedFromListing(path) : null;
}

/// Files Windows keeps open, such as pagefile.sys, cannot be opened for their
/// details, but their folder's listing still has the date.
DateTime? _modifiedFromListing(String path) => using((arena) {
  final data = arena<win32.WIN32_FIND_DATA>();
  final handle = win32.FindFirstFile(
    win32.PCWSTR(path.toNativeUtf16(allocator: arena)),
    data,
  ).value;
  if (!handle.isValid) return null;
  win32.FindClose(handle);
  final time = data.ref.ftLastWriteTime;
  final ticks =
      ((time.dwHighDateTime & 0xffffffff) << 32) |
      (time.dwLowDateTime & 0xffffffff);
  // FILETIME counts 100 ns from 1601; Dart counts from 1970.
  return DateTime.fromMicrosecondsSinceEpoch(
    (ticks - 116444736000000000) ~/ 10,
  );
});

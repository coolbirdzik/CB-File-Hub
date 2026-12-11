import 'package:flutter/foundation.dart';

import '../../../helpers/core/text_utils.dart';
import '../../../services/ssh/ssh_profile_store.dart';

enum SshHostSortField {
  name,
  host,
  username,
  group,
  lastUsed,
  created;

  /// Dates open newest first; text fields open A to Z.
  bool get startsAscending => this != lastUsed && this != created;
}

/// Sort order of the saved-host collection, persisted like
/// `GridListViewController` persists the view mode. Choosing the active field
/// again flips its direction.
class SshHostSortController extends ChangeNotifier {
  SshHostSortController({this.load, this.save});

  final Future<String?> Function()? load;
  final Future<void> Function(String)? save;

  // Group, then name: the order the workspace used before sorting existed.
  SshHostSortField _field = SshHostSortField.group;
  bool _ascending = true;
  bool _changed = false, _disposed = false, _initialized = false;

  SshHostSortField get field => _field;
  bool get ascending => _ascending;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    final restored = await load?.call();
    if (_disposed || _changed || restored == null) return;
    final [name, direction, ...] = '$restored:'.split(':');
    final field = SshHostSortField.values.asNameMap()[name];
    if (field == null) return;
    _field = field;
    _ascending = direction != 'desc';
    notifyListeners();
  }

  Future<void> select(SshHostSortField field) async {
    _changed = true;
    _ascending = field == _field ? !_ascending : field.startsAscending;
    _field = field;
    notifyListeners();
    await save?.call('${_field.name}:${_ascending ? 'asc' : 'desc'}');
  }

  int compare(SshProfile a, SshProfile b) {
    final dates = _compareDates(a, b);
    if (dates != null) return dates;
    final primary = switch (_field) {
      SshHostSortField.name => 0,
      SshHostSortField.host => _compareAddress(a, b),
      SshHostSortField.username => TextUtils.compareNatural(
        a.username,
        b.username,
      ),
      SshHostSortField.group => TextUtils.compareNatural(a.group, b.group),
      SshHostSortField.lastUsed || SshHostSortField.created => 0,
    };
    if (primary != 0) return _ascending ? primary : -primary;
    final name = TextUtils.compareNatural(a.name, b.name);
    if (name != 0) {
      return _field == SshHostSortField.name && !_ascending ? -name : name;
    }
    return a.id.compareTo(b.id);
  }

  /// A host without the date (never used, or saved before dates were kept)
  /// goes after the dated ones in either direction. Null when the field is
  /// not a date or both dates are equal.
  int? _compareDates(SshProfile a, SshProfile b) {
    DateTime? date(SshProfile p) => switch (_field) {
      SshHostSortField.lastUsed => p.lastUsedAt,
      SshHostSortField.created => p.createdAt,
      _ => null,
    };
    if (_field.startsAscending) return null;
    final (x, y) = (date(a), date(b));
    if (x == null || y == null) {
      return x == null && y == null ? null : (x == null ? 1 : -1);
    }
    final order = x.compareTo(y);
    if (order == 0) return null;
    return _ascending ? order : -order;
  }

  static int _compareAddress(SshProfile a, SshProfile b) {
    final host = TextUtils.compareNatural(a.host, b.host);
    return host != 0 ? host : a.port.compareTo(b.port);
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

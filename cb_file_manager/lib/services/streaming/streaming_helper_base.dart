/// Base class for all streaming helpers
abstract class StreamingHelperBase {
  /// Name of the streaming helper
  String get name;

  /// Priority of this helper (higher = more preferred)
  int get priority;
}

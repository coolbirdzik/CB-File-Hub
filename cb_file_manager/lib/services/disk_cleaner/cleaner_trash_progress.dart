import 'dart:math' as math;

import '../../helpers/files/windows_file_operations.dart';

/// Turns what the Windows Shell reports about one Recycle Bin batch into how
/// far the batch is.
///
/// The Shell first counts everything inside the targets, then moves each
/// target in one step. Both take time in proportion to the number of files,
/// but only the counting is reported file by file: a folder of 30,000 files
/// took 2 s to count and then 4 s to move, without a single callback. The
/// counting and every finished target are therefore measured, and only the
/// target being moved right now is estimated, from how long counting took.
/// The estimate slows down as it approaches the end of that target and never
/// reaches it.
class CleanerTrashProgress {
  /// [entryCounts] holds the scanned file count of each target, in batch
  /// order; null where the scan did not count.
  CleanerTrashProgress(this._entryCounts)
    : _expected = _entryCounts.contains(null)
          ? null
          : _entryCounts.fold<int>(
              0,
              (sum, count) => sum + math.max(1, count!),
            );

  /// Counting's part of the bar; moving takes about twice as long.
  static const double _countingShare = 0.35;

  final List<int?> _entryCounts;
  final int? _expected;

  Duration? _countingTook;
  Duration _targetStartedAt = Duration.zero;
  int _completed = 0;
  double _fraction = 0;

  /// Entries the Shell has counted so far; zero once it is moving targets.
  int get counted => _counted;
  int _counted = 0;

  /// Reads [progress], taken [elapsed] into the batch, and returns the
  /// fraction of the batch that is done. Never goes backward.
  double update(ShellDeleteProgress progress, Duration elapsed) {
    final next = progress.isCounting
        ? _counting(progress)
        : _moving(progress, elapsed);
    _fraction = math.max(_fraction, next.clamp(0.0, 1.0));
    return _fraction;
  }

  double _counting(ShellDeleteProgress progress) {
    _counted = progress.counted;
    final expected = _expected;
    // An unknown size would make any fraction a guess.
    if (expected == null) return 0;
    return _countingShare * math.min(1, _counted / expected);
  }

  double _moving(ShellDeleteProgress progress, Duration elapsed) {
    _counted = 0;
    if (_countingTook == null) {
      _countingTook = elapsed;
      _targetStartedAt = elapsed;
    }
    if (progress.completed > _completed) {
      _completed = progress.completed;
      _targetStartedAt = elapsed;
    }
    final measured = math.max(
      _shareBefore(_completed),
      // Moves too large for the bin: the Shell deletes file by file and
      // reports each one.
      progress.total > 0 ? progress.done / progress.total : 0.0,
    );
    var running = 0.0;
    if (_completed < _entryCounts.length) {
      final share = _shareBefore(_completed + 1) - _shareBefore(_completed);
      final typical = _countingTook!.inMicroseconds * share;
      if (typical > 0) {
        final waited = (elapsed - _targetStartedAt).inMicroseconds;
        running = share * 0.95 * (1 - math.exp(-waited / typical));
      }
    }
    final moved = math.max(measured, _shareBefore(_completed) + running);
    return _countingShare + (1 - _countingShare) * moved;
  }

  /// Share of the batch's entries inside its first [targets] targets.
  double _shareBefore(int targets) {
    final count = math.min(targets, _entryCounts.length);
    final expected = _expected;
    if (expected == null) return count / _entryCounts.length;
    var entries = 0;
    for (var i = 0; i < count; i++) {
      entries += math.max(1, _entryCounts[i]!);
    }
    return entries / expected;
  }
}

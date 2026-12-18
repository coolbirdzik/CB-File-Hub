import 'package:cb_file_manager/helpers/files/windows_file_operations.dart';
import 'package:cb_file_manager/services/disk_cleaner/cleaner_trash_progress.dart';
import 'package:flutter_test/flutter_test.dart';

Duration _ms(int value) => Duration(milliseconds: value);

void main() {
  test('one large folder moves the bar through both Shell phases', () {
    // Timings measured on a folder of 30,000 files.
    final batch = CleanerTrashProgress([30000]);
    final values = [
      for (var ms = 0; ms <= 2200; ms += 100)
        batch.update(ShellDeleteProgress(ticks: ms * 14), _ms(ms)),
    ];
    expect(batch.counted, 2200 * 14);
    const moving = ShellDeleteProgress(
      ticks: 30203,
      total: 30202,
      currentPath: r'C:\big',
    );
    for (var ms = 2300; ms <= 6500; ms += 100) {
      values.add(batch.update(moving, _ms(ms)));
    }
    expect(batch.counted, 0);
    for (var i = 1; i < values.length; i++) {
      expect(values[i], greaterThanOrEqualTo(values[i - 1]));
    }
    // It kept moving in the silent phase without claiming to be done.
    expect(values.last, greaterThan(values[23] + 0.3));
    expect(values.last, lessThan(0.98));
    expect(
      batch.update(
        const ShellDeleteProgress(
          ticks: 30205,
          total: 30202,
          done: 30202,
          completed: 1,
          currentPath: r'C:\big',
        ),
        _ms(6600),
      ),
      1,
    );
  });

  test('an uncounted batch reports no fraction until targets finish', () {
    final batch = CleanerTrashProgress([null, 5]);
    expect(batch.update(const ShellDeleteProgress(ticks: 900), _ms(100)), 0);
    expect(batch.counted, 900);
    expect(
      batch.update(
        const ShellDeleteProgress(
          ticks: 950,
          total: 940,
          completed: 1,
          currentPath: r'C:\b',
        ),
        _ms(200),
      ),
      greaterThan(0.5),
    );
  });
}

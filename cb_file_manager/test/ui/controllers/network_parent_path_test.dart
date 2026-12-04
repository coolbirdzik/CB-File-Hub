import 'package:cb_file_manager/ui/controllers/navigation_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const root = '#network/FTP/user%40host%3A21';

  test('Up from an FTP subfolder goes to its parent', () {
    expect(computeParentPathRaw('$root/a/b'), '$root/a');
    expect(computeParentPathRaw('$root/a/b/'), '$root/a');
    expect(computeParentPathRaw('$root/a'), root);
  });

  test('the server root has no parent, with or without a trailing slash', () {
    expect(computeParentPathRaw('$root/'), isNull);
    expect(computeParentPathRaw(root), isNull);
  });
}

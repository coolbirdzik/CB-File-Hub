import 'package:cb_file_manager/ui/utils/safe_navigation_wrapper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('a Navigator in widget diagnostics does not trigger recovery', (
    tester,
  ) async {
    await tester.pumpWidget(
      const SafeNavigationWrapper(child: MaterialApp(home: Text('Home'))),
    );

    final error = FlutterError.fromParts([
      ErrorSummary('No Material widget found.'),
      ErrorDescription('The ancestors of this widget include a Navigator.'),
    ]);
    FlutterError.reportError(FlutterErrorDetails(exception: error));
    expect(tester.takeException(), same(error));

    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

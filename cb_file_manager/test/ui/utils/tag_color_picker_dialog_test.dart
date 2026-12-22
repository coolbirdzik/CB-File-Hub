import 'package:cb_file_manager/config/languages/app_localizations_delegate.dart';
import 'package:cb_file_manager/ui/tab_manager/components/tag_context_menu.dart';
import 'package:cb_file_manager/ui/utils/legacy_material_bridge.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('tag color picker switches from RGB to HSV under Fluent UI', (
    tester,
  ) async {
    await tester.pumpWidget(
      fluent.FluentApp(
        localizationsDelegates: const [
          AppLocalizationsDelegate(),
          DefaultMaterialLocalizations.delegate,
        ],
        builder: (context, child) => Theme(
          data: ThemeData(),
          child: LegacyMaterialBridge(child: child!),
        ),
        home: Builder(
          builder: (context) => Center(
            child: fluent.Button(
              onPressed: () => showTagColorPickerDialog(context, 'Sample'),
              child: const Text('Open color picker'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Open color picker'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('RGB'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('HSV').last);
    await tester.pumpAndSettle();
    expect(find.text('HSV'), findsOneWidget);
    expect(find.text('RGB'), findsNothing);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Open color picker'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

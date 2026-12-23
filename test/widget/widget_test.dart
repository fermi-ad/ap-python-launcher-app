import 'package:ap_python_launcher_app/config.dart' show Config;
import 'package:ap_python_launcher_app/launcher_page.dart' show LauncherPage;
import 'package:ap_python_launcher_app/main.dart' show ApPythonLauncherApp;
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/material.dart';
import 'package:flutter_controls_core/flutter_controls_core.dart'
    show BisonThemeData;
import 'package:flutter_test/flutter_test.dart';

import '../unit_tests/fakes.dart' show FakeApiService, FakeJobStore;

void main() {
  testWidgets('App builds', (final tester) async {
    await tester.pumpWidget(const ApPythonLauncherApp(config: Config.defaults));
    expect(find.text('AP Python Launcher'), findsOneWidget);
  });

  testWidgets('launcher scrolls vertically from both page edges', (
    final tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1800, 180));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: BisonThemeData.dark(),
        home: LauncherPage(
          config: Config.defaults,
          apiService: FakeApiService(),
          jobStore: FakeJobStore(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final header = find.text('AP Python Launcher');
    for (final edge in [const Offset(8, 90), const Offset(1792, 90)]) {
      final previousY = tester.getTopLeft(header).dy;
      await tester.sendEventToBinding(
        PointerScrollEvent(position: edge, scrollDelta: const Offset(0, 20)),
      );
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(header).dy, lessThan(previousY));
    }
  });
}

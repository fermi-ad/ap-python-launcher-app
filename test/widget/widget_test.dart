import 'package:ap_python_launcher_app/api_service.dart'
    show AppInfo, LaunchCapacity;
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
    await tester.pumpWidget(const SizedBox.shrink());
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
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('polls capacity every ten seconds only while visible', (
    final tester,
  ) async {
    AppInfo app(final int occupied, final String tag) => AppInfo(
      repo: 'ap-python/demo',
      tag: tag,
      allTags: [tag],
      launchCapacity: LaunchCapacity(
        occupiedSlots: occupied,
        maxConcurrentLaunches: 1,
      ),
    );
    final api = FakeApiService()..apps = [app(1, 'original')];
    final binding = tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    addTearDown(() {
      if (binding.lifecycleState == AppLifecycleState.hidden) {
        binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      }
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: BisonThemeData.dark(),
        home: LauncherPage(
          config: Config.defaults,
          apiService: api,
          jobStore: FakeJobStore(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final launch = find.widgetWithText(FilledButton, 'Launch');
    expect(tester.widget<FilledButton>(launch).onPressed, isNull);

    api.apps = [app(0, 'new')];
    await tester.pump(const Duration(seconds: 9));
    expect(tester.widget<FilledButton>(launch).onPressed, isNull);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.widget<FilledButton>(launch).onPressed, isNotNull);
    expect(find.byTooltip('Tag: original'), findsOneWidget);
    expect(find.text('Loaded 1 app'), findsOneWidget);

    binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    api.apps = [app(1, 'new')];
    await tester.pump(const Duration(seconds: 10));
    expect(tester.widget<FilledButton>(launch).onPressed, isNotNull);
    binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 10));
    expect(tester.widget<FilledButton>(launch).onPressed, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

/// Smoke tests for the Widgetbook demo entry point.
library;

import 'package:ap_python_launcher_app/launcher_page.dart' show LauncherPage;
import 'package:ap_python_launcher_app/widgetbook.dart' show LauncherWidgetbook;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('full launcher previews the page and simulates jobs', (
    final tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1500, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const LauncherWidgetbook());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Navigation'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('LauncherPage'));
    await tester.pumpAndSettle();
    expect(find.byType(LauncherPage), findsOneWidget);
    expect(find.text('Launch status'), findsOneWidget);
    expect(find.text('orbit-monitor'), findsOneWidget);
    expect(find.text('Refresh'), findsOneWidget);
    expect(find.text('Connect'), findsOneWidget);

    final launch = find.widgetWithText(FilledButton, 'Launch').first;
    await tester.tap(launch);
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Connect'), findsNWidgets(2));

    await tester.tap(find.widgetWithText(FilledButton, 'End').first);
    await tester.pumpAndSettle();
    expect(find.text('Job ended'), findsOneWidget);
    expect(find.text('Connect'), findsOneWidget);
    expect(find.textContaining('2/5'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'End'));
    await tester.pumpAndSettle();
    expect(find.textContaining('1/5'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}

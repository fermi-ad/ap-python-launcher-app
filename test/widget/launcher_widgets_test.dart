import 'dart:ui' show PointerDeviceKind;

import 'package:ap_python_launcher_app/api_service.dart' as api;
import 'package:ap_python_launcher_app/launcher/models.dart' as models;
import 'package:ap_python_launcher_app/launcher/widgets.dart'
    show AppsTable, LaunchStatusPanel, StatusText;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter_controls_core/flutter_controls_core.dart'
    show BisonButton, BisonThemeData;
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('StatusText', () {
    testWidgets('renders plain text when no url present', (final tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: StatusText(text: 'Ready')),
        ),
      );

      expect(find.text('Ready'), findsOneWidget);
    });

    testWidgets('renders url as tappable text when url present', (
      final tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: StatusText(text: 'foo is reachable: http://host:80/'),
          ),
        ),
      );

      expect(find.text('http://host:80/'), findsOneWidget);
      expect(find.byType(InkWell), findsOneWidget);
    });
  });

  group('LaunchStatusPanel', () {
    testWidgets('displays failure JSON as selectable text', (
      final tester,
    ) async {
      const json = '{"error":"Storage collision. Launch again."}';
      await tester.pumpWidget(
        MaterialApp(
          theme: BisonThemeData.dark(),
          home: const Scaffold(body: LaunchStatusPanel(text: json)),
        ),
      );

      expect(find.text(json), findsOneWidget);
      expect(find.byType(SelectableText), findsOneWidget);
    });
  });

  group('AppsTable', () {
    testWidgets('failed row shows Failed and allows launching again', (
      final tester,
    ) async {
      var launches = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: BisonThemeData.dark(),
          home: Scaffold(
            body: SizedBox(
              width: 400,
              child: AppsTable(
                apps: [
                  api.AppInfo(
                    repo: 'ap-python/foo',
                    tag: 'latest',
                    allTags: const [],
                  ),
                ],
                rowStateFor: (final repo, final tag) => const models.RowState(
                  kind: models.RowStateKind.failed,
                ),
                onLaunch: (final repo, final tag) async {
                  launches++;
                },
                onEnd: (final id, final repo, final tag) async {},
              ),
            ),
          ),
        ),
      );
      expect(find.text('Status: Failed'), findsOneWidget);
      expect(find.text('Launch'), findsOneWidget);
      expect(find.text('Connect'), findsNothing);
      expect(find.text('End'), findsNothing);
      expect(find.text('Retry'), findsNothing);
      await tester.tap(find.text('Launch'));
      expect(launches, 1);
    });

    testWidgets('launch is disabled at capacity and explains why on hover', (
      final tester,
    ) async {
      var launches = 0;
      Future<void> showApp(final int occupiedSlots) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: BisonThemeData.dark(),
            home: Scaffold(
              body: SizedBox(
                width: 400,
                child: AppsTable(
                  apps: [
                    api.AppInfo(
                      repo: 'ap-python/foo',
                      tag: 'latest',
                      allTags: const [],
                      launchCapacity: api.LaunchCapacity(
                        occupiedSlots: occupiedSlots,
                        maxConcurrentLaunches: 1,
                      ),
                    ),
                  ],
                  rowStateFor: (final repo, final tag) =>
                      const models.RowState(kind: models.RowStateKind.idle),
                  onLaunch: (final repo, final tag) async {
                    launches++;
                  },
                  onEnd: (final id, final repo, final tag) async {},
                ),
              ),
            ),
          ),
        );
      }

      final launch = find.widgetWithText(FilledButton, 'Launch');
      await showApp(1);
      expect(tester.widget<FilledButton>(launch).onPressed, isNull);
      await tester.tap(launch);
      expect(launches, 0);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer();
      await mouse.moveTo(tester.getCenter(launch));
      await tester.pumpAndSettle();
      expect(find.text('Maximum concurrent launches reached'), findsOneWidget);
      await mouse.removePointer();

      await showApp(0);
      await tester.pumpAndSettle();
      await tester.tap(launch);
      expect(launches, 1);
    });

    testWidgets('renders app rows with actions next to the repository', (
      final tester,
    ) async {
      const longName = 'beam-diagnostics-dashboard-for-shift-operators';
      await tester.binding.setSurfaceSize(const Size(1104, 600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final launchedRepos = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: BisonThemeData.dark(),
          darkTheme: BisonThemeData.dark(),
          home: Scaffold(
            body: SizedBox(
              width: 1104,
              child: AppsTable(
                apps: [
                  api.AppInfo.fromJson({
                    'repo': 'ap-python/$longName',
                    'tag': 'latest',
                    'tagTimestamp': '2026-09-15T16:00:00Z',
                    'launchCapacity': {
                      'occupiedSlots': 2,
                      'maxConcurrentLaunches': 3,
                      'runningLaunches': 1,
                    },
                  }),
                  api.AppInfo.fromJson({'repo': 'ap-python/bar', 'tag': 'v1'}),
                ],
                rowStateFor: (final repo, final tag) =>
                    const models.RowState(kind: models.RowStateKind.idle),
                onLaunch: (final repo, final tag) async {
                  launchedRepos.add(repo);
                },
                onEnd: (final launchId, final repo, final tag) async {},
              ),
            ),
          ),
        ),
      );

      expect(find.byType(DataTable), findsOneWidget);
      final repositoryName = find.descendant(
        of: find.byTooltip('ap-python/$longName'),
        matching: find.text(longName),
      );
      expect(
        tester.widget<Text>(repositoryName).overflow,
        TextOverflow.ellipsis,
      );
      expect(find.text('bar'), findsOneWidget);
      expect(find.text('Updated'), findsOneWidget);
      final table = tester.widget<DataTable>(find.byType(DataTable));
      String? cellText(final Widget cell) => switch (cell) {
        SizedBox(child: Text(:final data)) => data,
        _ => null,
      };
      final launchesIndex = table.columns.indexWhere(
        (final column) => cellText(column.label) == 'Launches',
      );
      expect(launchesIndex, isNonNegative);
      expect(cellText(table.rows[0].cells[launchesIndex].child), '2/3');
      expect(cellText(table.rows[1].cells[launchesIndex].child), '—');
      final timestamp = find.textContaining('Sep');
      final tagInfo = find.byTooltip('Tag: latest');
      expect(tester.getCenter(tagInfo).dy, tester.getCenter(timestamp).dy);
      expect(
        tester.getTopLeft(tagInfo).dx,
        closeTo(tester.getTopRight(timestamp).dx + 4, 0.1),
      );
      expect(find.byTooltip(RegExp('^Timezone:')), findsOneWidget);
      const headers = [
        'Repository',
        'Actions',
        'Status',
        'Launches',
        'Updated',
      ];
      final positions = [
        for (final header in headers) tester.getTopLeft(find.text(header)).dx,
      ];
      for (var i = 1; i < positions.length; i++) {
        expect(positions[i], greaterThan(positions[i - 1]), reason: headers[i]);
      }
      final launchButtons = find.widgetWithText(FilledButton, 'Launch');
      expect(launchButtons, findsNWidgets(2));
      await tester.tap(launchButtons.at(1));
      expect(launchedRepos, ['ap-python/bar']);
      final tableScroll = tester.state<ScrollableState>(
        find.byType(Scrollable),
      );
      expect(tableScroll.position.maxScrollExtent, 0);

      final wideRepositoryWidth = tester.getSize(repositoryName).width;
      final wideActionWidth = tester.getSize(launchButtons.first).width;
      await tester.binding.setSurfaceSize(const Size(966, 600));
      await tester.pumpAndSettle();
      expect(
        tester.getSize(repositoryName).width,
        lessThan(wideRepositoryWidth),
      );
      expect(
        tester.getSize(launchButtons.first).width,
        lessThan(wideActionWidth),
      );
      expect(tableScroll.position.maxScrollExtent, 0);

      await tester.binding.setSurfaceSize(const Size(965, 600));
      await tester.pumpAndSettle();
      expect(find.byType(DataTable), findsNothing);
      expect(find.textContaining('Updated:'), findsNWidgets(2));
    });

    testWidgets('ready actions align with both edges of Launch', (
      final tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1400, 600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      models.RowState stateFor(final String repo, final String tag) {
        if (repo == 'ap-python/bar') {
          return const models.RowState(kind: models.RowStateKind.idle);
        }
        return const models.RowState(
          kind: models.RowStateKind.ready,
          launchId: 'id1',
          connectUrl: 'http://host:80/',
        );
      }

      await tester.pumpWidget(
        MaterialApp(
          theme: BisonThemeData.dark(),
          darkTheme: BisonThemeData.dark(),
          home: Scaffold(
            body: SizedBox(
              width: 1400,
              child: AppsTable(
                apps: [
                  api.AppInfo(
                    repo: 'ap-python/foo',
                    tag: 'latest',
                    allTags: const [],
                    launchCapacity: const api.LaunchCapacity(
                      occupiedSlots: 1,
                      maxConcurrentLaunches: 1,
                    ),
                  ),
                  api.AppInfo(
                    repo: 'ap-python/bar',
                    tag: 'latest',
                    allTags: const [],
                  ),
                ],
                rowStateFor: stateFor,
                onLaunch: (final repo, final tag) async {},
                onEnd: (final launchId, final repo, final tag) async {},
              ),
            ),
          ),
        ),
      );

      final launch = tester.getRect(
        find.widgetWithText(FilledButton, 'Launch'),
      );
      final connect = tester.getRect(
        find.widgetWithText(FilledButton, 'Connect'),
      );
      final end = tester.getRect(find.widgetWithText(FilledButton, 'End'));
      expect(connect.left, closeTo(launch.left, 0.1));
      expect(end.right, closeTo(launch.right, 0.1));
      expect(end.left - connect.right, closeTo(12, 0.1));
      expect(connect.center.dy, closeTo(end.center.dy, 0.1));

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer();
      await mouse.moveTo(connect.center);
      await tester.pumpAndSettle();
      expect(find.text('http://host:80/'), findsOneWidget);

      final copiedValues = <Object?>[];
      final messenger = tester.binding.defaultBinaryMessenger
        ..setMockMethodCallHandler(SystemChannels.platform, (final call) async {
          if (call.method == 'Clipboard.setData') {
            copiedValues.add(call.arguments);
          }
          return null;
        });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      const copyTooltip = 'Copy URL to clipboard:\nhttp://host:80/';
      final copy = find.byTooltip(copyTooltip);
      final ready = find.text('Ready');
      expect(
        tester.getCenter(copy).dy,
        closeTo(tester.getCenter(ready).dy, 0.1),
      );
      expect(
        tester.getTopLeft(copy).dx,
        greaterThan(tester.getTopLeft(ready).dx),
      );
      await mouse.moveTo(tester.getCenter(copy));
      await tester.pumpAndSettle();
      expect(find.text(copyTooltip), findsOneWidget);
      await tester.tap(copy);
      expect(copiedValues, [
        {'text': 'http://host:80/'},
      ]);
      await tester.pump();
      expect(
        find.descendant(of: copy, matching: find.byIcon(Icons.check)),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 2));
      expect(
        find.descendant(of: copy, matching: find.byIcon(Icons.content_copy)),
        findsOneWidget,
      );
      await mouse.removePointer();

      await tester.binding.setSurfaceSize(const Size(966, 600));
      await tester.pumpAndSettle();
      expect(find.byType(DataTable), findsOneWidget);
      expect(tester.widget<Icon>(find.byIcon(Icons.open_in_new)).size, isNull);
      expect(
        tester.widget<Icon>(find.byIcon(Icons.delete_outline)).size,
        isNull,
      );
    });

    testWidgets('shows End disabled when ending', (final tester) async {
      var ends = 0;
      models.RowState stateFor(final String repo, final String tag) {
        return const models.RowState(
          kind: models.RowStateKind.ending,
          launchId: 'id1',
        );
      }

      await tester.pumpWidget(
        MaterialApp(
          theme: BisonThemeData.dark(),
          darkTheme: BisonThemeData.dark(),
          home: Scaffold(
            body: SizedBox(
              width: 1000,
              child: AppsTable(
                apps: [
                  api.AppInfo(
                    repo: 'ap-python/foo',
                    tag: 'latest',
                    allTags: const [],
                  ),
                ],
                rowStateFor: stateFor,
                onLaunch: (final repo, final tag) async {},
                onEnd: (final launchId, final repo, final tag) async {
                  ends++;
                },
              ),
            ),
          ),
        ),
      );

      final endButton = tester.widget<BisonButton>(find.byType(BisonButton));
      expect(endButton.onPressed, isNull);
      await tester.tap(find.text('End'), warnIfMissed: false);
      await tester.pump();
      expect(ends, 0);
    });

    testWidgets('renders narrow layout as cards', (final tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: BisonThemeData.dark(),
          darkTheme: BisonThemeData.dark(),
          home: Scaffold(
            body: SizedBox(
              width: 400,
              height: 600,
              child: SingleChildScrollView(
                child: AppsTable(
                  apps: [
                    api.AppInfo(
                      repo: 'ap-python/foo',
                      tag: 'latest',
                      allTags: const [],
                      launchCapacity: const api.LaunchCapacity(
                        occupiedSlots: 0,
                        maxConcurrentLaunches: 1,
                      ),
                    ),
                  ],
                  rowStateFor: (final repo, final tag) =>
                      const models.RowState(kind: models.RowStateKind.idle),
                  onLaunch: (final repo, final tag) async {},
                  onEnd: (final launchId, final repo, final tag) async {},
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.byType(DataTable), findsNothing);
      expect(find.text('foo'), findsOneWidget);
      final timestamp = find.text('Updated: —');
      final tagInfo = find.byTooltip('Tag: latest');
      expect(tester.getCenter(tagInfo).dy, tester.getCenter(timestamp).dy);
      expect(find.text('Launches: 0/1'), findsOneWidget);
      expect(find.textContaining('Status:'), findsOneWidget);
      expect(find.text('Launch'), findsOneWidget);
    });
  });
}

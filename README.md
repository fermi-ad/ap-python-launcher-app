# ap_python_launcher_app

Flutter web UI for the AP Python Launcher.

## Getting Started

Fetch dependencies:

```bash
flutter pub get
```

Set up the pre-commit hook:

```bash
dart run tool/setup_git_hooks.dart
```

## Run

```bash
flutter run -d web-server --web-port 14500
```

## Preview with mock data

Run Widgetbook without a launcher backend:

```bash
flutter run -d web-server --web-port 14500 -t lib/widgetbook.dart
```

Select **LauncherPage** to preview the whole page and try Refresh, Launch,
and End with in-memory demo data. No real jobs are started or ended.

## Test

```bash
flutter test
```

## Build (web)

```bash
flutter build web
```

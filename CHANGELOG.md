# Changelog

All notable changes to AP Python Launcher app will be documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## 2.2.0 - 2026-12-30

### Added

- Show occupied launches and the concurrent launch limit for each app. Disable Launch when the reported limit is reached and explain why in a tooltip.
- Refresh launch capacity every 10 seconds while the launcher is visible and after a tracked launch finishes or an End request is confirmed.
- Show the destination URL on hover over Connect and provide a copy button next to Ready with a brief success checkmark.
- Add a full-page Widgetbook preview that simulates Refresh, Launch, and End without a backend.

### Changed

- Move Actions next to Repository, keep all columns visible before switching to compact cards, and show full repository names on hover.
- Place the image tag tooltip next to the Updated timestamp, name the app in reachability messages, and pluralize the loaded-app count.
- Update the web bootstrap cache key for version `2.2.0` so browsers request the new bootstrap script.

### Fixed

- Allow vertical scrolling from the left and right edges of the launcher page.

### Removed

- Remove the frontend Docker test harness and its `docker-build` and `docker-run` Make targets. Use Widgetbook for mock UI previews or run Flutter directly against a backend.

## 2.1.0 - 2026-10-26

### Added

- Display failure details returned by the launcher service.

### Fixed

- Handle failed launches without leaving their rows stuck in Pending.

## 2.0.0 - 2026-09-16

### Added

- Show image tags and update timestamps in the app catalog.

## 1.3.0 - 2026-08-18

### Fixed

- Remove extra bundled fonts and correct runtime configuration loading.

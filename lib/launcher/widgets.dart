/// Presentation widgets for the launcher catalog and launch status.
library;

import 'dart:async' show Timer;

import 'package:ap_python_launcher_app/api_service.dart' show AppInfo;
import 'package:ap_python_launcher_app/connect/connect.dart' show openInNewTab;
import 'package:ap_python_launcher_app/launcher/models.dart'
    show RowState, RowStateKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show Clipboard, ClipboardData, PlatformException;
import 'package:flutter_controls_core/flutter_controls_core.dart'
    show BisonButton, BisonContext, BisonIconButton;
import 'package:intl/intl.dart' show DateFormat;

/// Displays a status message, rendering any embedded URL as a tappable link.
class StatusText extends StatelessWidget {
  /// Creates a [StatusText] widget with the given [text].
  const StatusText({required this.text, super.key});

  /// The status message to display.
  final String text;

  static final RegExp _urlRegex = RegExp(r'https?://\S+');

  @override
  Widget build(final BuildContext context) {
    final match = _urlRegex.firstMatch(text);
    final url = match?.group(0);

    final baseStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
      color: Theme.of(
        context,
      ).textTheme.bodyMedium?.color?.withValues(alpha: 0.85),
    );

    if (url == null) {
      return Text(text, style: baseStyle);
    }

    final before = text.substring(0, match!.start);
    final after = text.substring(match.end);

    final linkColor = Theme.of(context).colorScheme.primary;

    return RichText(
      text: TextSpan(
        style: baseStyle,
        children: [
          if (before.isNotEmpty) TextSpan(text: before),
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: InkWell(
              onTap: () => openInNewTab(url),
              child: Text(
                url,
                style: baseStyle?.copyWith(
                  color: linkColor,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ),
          if (after.isNotEmpty) TextSpan(text: after),
        ],
      ),
    );
  }
}

/// Displays the application title and subtitle header.
class Header extends StatelessWidget {
  /// Creates a [Header] widget.
  const Header({super.key});

  @override
  Widget build(final BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'AP Python Launcher',
          style: Theme.of(context).textTheme.displayLarge,
        ),
        const SizedBox(height: 8),
        Text(
          'Select an app to launch.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(
              context,
            ).textTheme.bodyMedium?.color?.withValues(alpha: 0.8),
          ),
        ),
      ],
    );
  }
}

/// A card-style container that wraps its [child] with a border and padding.
class Panel extends StatelessWidget {
  /// Creates a [Panel] with the given [child].
  const Panel({required this.child, super.key});

  /// The widget to display inside the panel.
  final Widget child;

  @override
  Widget build(final BuildContext context) {
    final tokens = context.bison;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.corners.cornerMedium),
        side: BorderSide(color: tokens.theme.borderPlain),
      ),
      child: Padding(
        padding: EdgeInsets.all(tokens.spacing.standardSpacing),
        child: child,
      ),
    );
  }
}

/// Displays a table (or card list on narrow screens) of launchable apps.
class AppsTable extends StatelessWidget {
  /// Creates an [AppsTable].
  const AppsTable({
    required this.apps,
    required this.rowStateFor,
    required this.onLaunch,
    required this.onEnd,
    super.key,
  });

  /// The list of apps to display.
  final List<AppInfo> apps;

  /// Returns the current [RowState] for a given repo and tag.
  final RowState Function(String repo, String tag) rowStateFor;

  /// Called when the user requests a launch for a repo at a given tag.
  final Future<void> Function(String repo, String tag) onLaunch;

  /// Called when the user requests to end the job identified by a launch ID.
  final Future<void> Function(String launchId, String repo, String tag) onEnd;

  static String _formatTimestamp(final String? timestamp) {
    if (timestamp == null) return '—';

    final dateTime = DateTime.tryParse(timestamp)?.toLocal();
    return dateTime == null
        ? timestamp
        : DateFormat.yMMMd().add_jm().format(dateTime);
  }

  static Widget _repositoryLabel(final String repo, {final TextStyle? style}) =>
      Tooltip(
        message: repo,
        child: Text(
          repo.replaceFirst(RegExp('^ap-python/'), ''),
          style: style,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      );

  static Widget _updatedLabel(
    final String text,
    final String tag, {
    final TextStyle? style,
  }) => Row(
    children: [
      Flexible(
        child: Text(text, style: style, overflow: TextOverflow.ellipsis),
      ),
      const SizedBox(width: 4),
      Tooltip(
        message: 'Tag: $tag',
        child: const Icon(Icons.info_outline, size: 18),
      ),
    ],
  );

  static String _timezoneDescription() {
    final localTime = DateTime.now();
    return 'Timezone: ${localTime.timeZoneName}';
  }

  static String _formatLaunches(final AppInfo app) {
    final capacity = app.launchCapacity;
    if (capacity == null) return '—';
    return '${capacity.occupiedSlots}/${capacity.maxConcurrentLaunches}';
  }

  static String _statusText(final RowState state) {
    final override = state.statusOverride;
    if (override != null && override.isNotEmpty) return override;

    return switch (state.kind) {
      RowStateKind.idle => '—',
      RowStateKind.checking => 'Checking...',
      RowStateKind.pending => 'Pending',
      RowStateKind.running => 'Running',
      RowStateKind.ready => 'Ready',
      RowStateKind.ending => 'Ending...',
      RowStateKind.failed => 'Failed',
      RowStateKind.statusUnavailable => 'Unavailable',
    };
  }

  static Widget _statusLabel(
    final BuildContext context,
    final RowState state, {
    final bool showPrefix = false,
    final TextStyle? style,
  }) {
    final text = Text(
      '${showPrefix ? 'Status: ' : ''}${_statusText(state)}',
      style: style,
    );
    final url = state.connectUrl;
    if (state.kind != RowStateKind.ready || url == null) return text;

    return Row(
      spacing: context.bison.spacing.tinySpacing,
      children: [
        Flexible(child: text),
        _CopyUrlButton(key: ValueKey(url), url: url),
      ],
    );
  }

  Widget _buildAction(
    final BuildContext context,
    final RowState state,
    final AppInfo app,
    final String tag, {
    final double? width,
  }) {
    final repo = app.repo;
    final connectUrl = state.kind == RowStateKind.ready
        ? state.connectUrl
        : null;
    final endButton = EndButton(
      onPressed: (state.kind == RowStateKind.ending || state.launchId == null)
          ? null
          : () => onEnd(state.launchId!, repo, tag),
    );

    Widget inner;
    if (connectUrl != null) {
      final connectButton = ConnectButton(url: connectUrl);
      final spacing = context.bison.spacing;
      if (width == null) {
        inner = Wrap(
          spacing: spacing.xSmallSpacing,
          runSpacing: spacing.tinySpacing,
          children: [connectButton, endButton],
        );
      } else {
        final theme = Theme.of(context);
        inner = Theme(
          data: theme.copyWith(
            extensions: [
              ...theme.extensions.values.where(
                (final extension) => extension.type != spacing.type,
              ),
              spacing.copyWith(smallSpacing: spacing.microSpacing),
            ],
          ),
          child: Row(
            spacing: spacing.xSmallSpacing,
            children: [
              Expanded(child: connectButton),
              SizedBox(width: 80, child: endButton),
            ],
          ),
        );
      }
    } else if (state.kind == RowStateKind.checking ||
        state.kind == RowStateKind.pending ||
        state.kind == RowStateKind.running ||
        state.kind == RowStateKind.ending) {
      inner = endButton;
    } else {
      final capacity = app.launchCapacity;
      final atLimit =
          capacity != null &&
          capacity.occupiedSlots >= capacity.maxConcurrentLaunches;
      final launchButton = LaunchButton(
        onPressed: atLimit ? null : () => onLaunch(repo, tag),
      );
      inner = atLimit
          ? Tooltip(
              message: 'Maximum concurrent launches reached',
              child: launchButton,
            )
          : launchButton;
    }

    return width != null ? SizedBox(width: width, child: inner) : inner;
  }

  @override
  Widget build(final BuildContext context) {
    const double minRepositoryWidth = 144;
    const double maxRepositoryWidth = 240;
    const double minActionsWidth = 228;
    const double maxActionsWidth = 250;
    const double statusWidth = 120;
    const double launchesWidth = 120;
    const double updatedWidth = 210;
    const double columnSpacing = 24;
    const double horizontalMargin = 24;
    const fixedTableWidth =
        statusWidth +
        launchesWidth +
        updatedWidth +
        4 * columnSpacing +
        2 * horizontalMargin;

    return LayoutBuilder(
      builder: (final context, final constraints) {
        final flexibleWidth = constraints.maxWidth - fixedTableWidth;
        final isNarrow = flexibleWidth < minRepositoryWidth + minActionsWidth;

        if (isNarrow) {
          return Column(
            children: apps.map((final a) {
              final tag = a.tag ?? 'latest';
              final state = rowStateFor(a.repo, tag);

              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _repositoryLabel(
                      a.repo,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    _updatedLabel(
                      'Updated: ${_formatTimestamp(a.tagTimestamp)}',
                      tag,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Launches: ${_formatLaunches(a)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 4),
                    _statusLabel(
                      context,
                      state,
                      showPrefix: true,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: _buildAction(context, state, a, tag),
                    ),
                    const Divider(height: 24),
                  ],
                ),
              );
            }).toList(),
          );
        }

        final repositoryWidth = (flexibleWidth - maxActionsWidth).clamp(
          minRepositoryWidth,
          maxRepositoryWidth,
        );
        final actionsWidth = (flexibleWidth - repositoryWidth).clamp(
          minActionsWidth,
          maxActionsWidth,
        );
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: constraints.maxWidth),
            child: DataTable(
              columnSpacing: columnSpacing,
              horizontalMargin: horizontalMargin,
              dataRowMaxHeight: double.infinity,
              columns: [
                DataColumn(
                  label: SizedBox(
                    width: repositoryWidth,
                    child: const Text('Repository'),
                  ),
                ),
                DataColumn(
                  label: SizedBox(
                    width: actionsWidth,
                    child: const Text('Actions'),
                  ),
                ),
                const DataColumn(
                  label: SizedBox(width: statusWidth, child: Text('Status')),
                ),
                const DataColumn(
                  label: SizedBox(
                    width: launchesWidth,
                    child: Text('Launches'),
                  ),
                ),
                DataColumn(
                  label: SizedBox(
                    width: updatedWidth,
                    child: Row(
                      children: [
                        const Text('Updated'),
                        const SizedBox(width: 4),
                        Tooltip(
                          message: _timezoneDescription(),
                          child: const Icon(Icons.info_outline, size: 18),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              rows: apps.map((final a) {
                final tag = a.tag ?? 'latest';
                final state = rowStateFor(a.repo, tag);

                return DataRow(
                  cells: [
                    DataCell(
                      SizedBox(
                        width: repositoryWidth,
                        child: _repositoryLabel(a.repo),
                      ),
                    ),
                    DataCell(
                      _buildAction(context, state, a, tag, width: actionsWidth),
                    ),
                    DataCell(
                      SizedBox(
                        width: statusWidth,
                        child: _statusLabel(context, state),
                      ),
                    ),
                    DataCell(
                      SizedBox(
                        width: launchesWidth,
                        child: Text(_formatLaunches(a)),
                      ),
                    ),
                    DataCell(
                      SizedBox(
                        width: updatedWidth,
                        child: _updatedLabel(
                          _formatTimestamp(a.tagTimestamp),
                          tag,
                        ),
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ),
        );
      },
    );
  }
}

class _CopyUrlButton extends StatefulWidget {
  const _CopyUrlButton({required this.url, super.key});

  final String url;

  @override
  State<_CopyUrlButton> createState() => _CopyUrlButtonState();
}

class _CopyUrlButtonState extends State<_CopyUrlButton> {
  Timer? _resetTimer;
  bool _copied = false;

  Future<void> _copy() async {
    try {
      await Clipboard.setData(ClipboardData(text: widget.url));
    } on PlatformException {
      return;
    }
    if (!mounted) return;

    _resetTimer?.cancel();
    setState(() => _copied = true);
    _resetTimer = Timer(const Duration(seconds: 1), () {
      setState(() => _copied = false);
    });
  }

  @override
  void dispose() {
    _resetTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) => Tooltip(
    message: 'Copy URL to clipboard:\n${widget.url}',
    child: BisonIconButton.smallGhost(
      icon: Icon(_copied ? Icons.check : Icons.content_copy, size: 16),
      onPressed: _copy,
    ),
  );
}

/// A button that triggers a launch action.
class LaunchButton extends StatelessWidget {
  /// Creates a [LaunchButton] with the given [onPressed] callback.
  const LaunchButton({required this.onPressed, super.key});

  /// Called when the button is tapped, or `null` to disable the button.
  final VoidCallback? onPressed;

  @override
  Widget build(final BuildContext context) {
    return BisonButton.filled(
      buttonLabel: 'Launch',
      leftIcon: const Icon(Icons.add),
      onPressed: onPressed,
    );
  }
}

/// A destructive button that triggers an end-job action.
class EndButton extends StatelessWidget {
  /// Creates an [EndButton] with the given [onPressed] callback.
  ///
  /// Pass `null` for [onPressed] to disable the button.
  const EndButton({required this.onPressed, super.key});

  /// Called when the button is tapped, or `null` to disable the button.
  final VoidCallback? onPressed;

  @override
  Widget build(final BuildContext context) {
    return BisonButton.destructive(
      buttonLabel: 'End',
      leftIcon: const Icon(Icons.delete_outline),
      onPressed: onPressed,
    );
  }
}

/// A button that opens the app's connect [url] in a new browser tab.
class ConnectButton extends StatelessWidget {
  /// Creates a [ConnectButton] for the given [url].
  const ConnectButton({required this.url, super.key});

  /// The URL to open when the button is tapped.
  final String url;

  @override
  Widget build(final BuildContext context) {
    final success = Theme.of(context).colorScheme.tertiary;

    return Theme(
      data: Theme.of(context).copyWith(
        colorScheme: Theme.of(context).colorScheme.copyWith(primary: success),
      ),
      child: Tooltip(
        message: url,
        child: BisonButton.filled(
          buttonLabel: 'Connect',
          leftIcon: const Icon(Icons.open_in_new),
          onPressed: () => openInNewTab(url),
        ),
      ),
    );
  }
}

/// Displays a panel showing the raw JSON of the latest launch status.
class LaunchStatusPanel extends StatelessWidget {
  /// Creates a [LaunchStatusPanel] with the given [text].
  const LaunchStatusPanel({required this.text, super.key});

  /// The text to display, typically pretty-printed JSON.
  final String text;

  @override
  Widget build(final BuildContext context) {
    final tokens = context.bison;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: tokens.theme.borderPlain),
      ),
      child: SelectableText(text, style: const TextStyle(color: Colors.white)),
    );
  }
}

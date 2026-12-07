import 'dart:async';

import 'package:flutter/material.dart';

import '../app/app_state.dart';
import '../app/theme.dart';
import '../data/models.dart';
import 'format.dart';

/// Standard screen: app bar with system back, a centered column that stays
/// readable on wide screens, and an optional pinned action area.
class ScreenScaffold extends StatelessWidget {
  const ScreenScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions,
    this.bottom,
    this.leading,
  });

  final String title;
  final Widget body;
  final List<Widget>? actions;
  final Widget? bottom;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing:
            (ModalRoute.of(context)?.canPop ?? false) || leading != null
            ? 4
            : Gap.page,
        title: Text(title),
        actions: actions,
        leading: leading,
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: body,
          ),
        ),
      ),
      bottomNavigationBar: bottom == null
          ? null
          : Material(
              color: context.colors.surfaceDim,
              child: SafeArea(
                top: false,
                child: Center(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        Gap.page,
                        Gap.sm,
                        Gap.page,
                        Gap.md,
                      ),
                      child: SizedBox(width: double.infinity, child: bottom),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

/// Scrolling page body with the standard gutter.
class PageList extends StatelessWidget {
  const PageList({super.key, required this.children, this.onRefresh});
  final List<Widget> children;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final list = ListView(
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xxl),
      physics: const AlwaysScrollableScrollPhysics(),
      children: children,
    );
    return onRefresh == null
        ? list
        : RefreshIndicator(onRefresh: onRefresh!, child: list);
  }
}

/// Bold label above a form control, as in the wireframes.
class Field extends StatelessWidget {
  const Field({
    super.key,
    required this.label,
    required this.child,
    this.helper,
  });
  final String label;
  final Widget child;
  final String? helper;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(label, style: context.text.labelMedium),
          ),
          Semantics(label: label, container: true, child: child),
          if (helper != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(helper!, style: context.text.bodySmall),
            ),
        ],
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing, this.top = Gap.xl});
  final String text;
  final Widget? trailing;
  final double top;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: top, bottom: Gap.sm),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(text, style: context.text.titleMedium),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// White surface with a hairline border. Groups related rows.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.children,
    this.padding = EdgeInsets.zero,
  });
  final List<Widget> children;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final divided = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) divided.add(const Divider(indent: Gap.lg, endIndent: 0));
      divided.add(children[i]);
    }
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: divided,
        ),
      ),
    );
  }
}

/// A tappable row inside a [Panel].
class RowTile extends StatelessWidget {
  const RowTile({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.selected = false,
  });

  final String title;
  final Widget? subtitle;
  final Widget? leading, trailing;
  final VoidCallback? onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // At large text sizes the trailing tag moves under the subtitle, so the
    // title keeps the full width instead of breaking mid-word.
    final stack = MediaQuery.textScalerOf(context).scale(14) / 14 > 1.5;
    return Semantics(
      button: onTap != null,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          color: selected ? c.secondaryContainer.withValues(alpha: 0.6) : null,
          padding: const EdgeInsets.symmetric(
            horizontal: Gap.lg,
            vertical: Gap.md,
          ),
          child: Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: Gap.md)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title, style: context.text.titleSmall),
                    if (subtitle != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: DefaultTextStyle.merge(
                          style: context.text.bodySmall,
                          child: subtitle!,
                        ),
                      ),
                    if (stack && trailing != null)
                      Padding(
                        padding: const EdgeInsets.only(top: Gap.sm),
                        child: trailing!,
                      ),
                  ],
                ),
              ),
              if (!stack && trailing != null) ...[
                const SizedBox(width: Gap.sm),
                trailing!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// "Open ›" style trailing link used on list rows.
class OpenHint extends StatelessWidget {
  const OpenHint(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.colors.primary;
    return ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, style: context.text.labelMedium!.copyWith(color: c)),
          Icon(Icons.chevron_right, size: 20, color: c),
        ],
      ),
    );
  }
}

/// A value the user cannot change here, styled like a filled field.
class ReadOnlyField extends StatelessWidget {
  const ReadOnlyField(this.value, {super.key, this.icon, this.mono = false});
  final String value;
  final IconData? icon;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      constraints: const BoxConstraints(minHeight: 52),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: c.surfaceContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              value,
              style: mono
                  ? monoStyle(context, size: 16, color: c.onSurface)
                  : context.text.bodyLarge,
            ),
          ),
          if (icon != null) Icon(icon, size: 18, color: c.onSurfaceVariant),
        ],
      ),
    );
  }
}

/// Status label: icon and text in a status colour. No background shape.
class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.icon, this.fg});
  final String text;
  final IconData? icon;
  final Color? fg;

  @override
  Widget build(BuildContext context) {
    final f = fg ?? context.colors.secondary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: f),
            const SizedBox(width: 4),
          ],
          Text(text, style: context.text.labelSmall!.copyWith(color: f)),
        ],
      ),
    );
  }
}

class LevelTag extends StatelessWidget {
  const LevelTag(this.level, {super.key});
  final AccessLevel level;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return switch (level) {
      AccessLevel.admin => Tag(
        'Admin',
        icon: Icons.shield_outlined,
        fg: c.primary,
      ),
      AccessLevel.power => Tag('Power', icon: Icons.bolt_outlined),
      AccessLevel.general => Tag(
        'General',
        fg: c.onSurfaceVariant,
      ),
    };
  }
}

IconData statusIcon(ActionStatus s) => switch (s) {
  ActionStatus.pending => Icons.hourglass_top,
  ActionStatus.confirmed => Icons.check_circle_outline,
  ActionStatus.failed => Icons.error_outline,
  ActionStatus.unconfirmed => Icons.help_outline,
};

class StatusTag extends StatelessWidget {
  const StatusTag(this.status, {super.key});
  final ActionStatus status;

  @override
  Widget build(BuildContext context) {
    final s = context.status;
    final fg = switch (status) {
      ActionStatus.pending => s.pending,
      ActionStatus.confirmed => s.confirmed,
      ActionStatus.failed => s.failed,
      ActionStatus.unconfirmed => s.unconfirmed,
    };
    return Tag(status.label, icon: statusIcon(status), fg: fg);
  }
}

IconData applianceIcon(ApplianceType? t) => switch (t) {
  ApplianceType.light => Icons.lightbulb_outline,
  ApplianceType.fan => Icons.air,
  ApplianceType.socket => Icons.power_outlined,
  ApplianceType.ac => Icons.ac_unit,
  ApplianceType.other => Icons.devices_other_outlined,
  null => Icons.power_off_outlined,
};

/// Label and value on one line, for record details.
class KeyValue extends StatelessWidget {
  const KeyValue(this.label, this.value, {super.key, this.mono = false});
  final String label, value;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: context.text.labelMedium!.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: mono
                  ? monoStyle(
                      context,
                      size: 14,
                      color: context.colors.onSurface,
                    )
                  : context.text.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.action,
  });
  final IconData icon;
  final String title, body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: Gap.xxl,
        horizontal: Gap.lg,
      ),
      child: Column(
        children: [
          Icon(icon, size: 40, color: context.colors.outline),
          const SizedBox(height: Gap.md),
          Text(
            title,
            style: context.text.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: Gap.xs),
          Text(
            body,
            style: context.text.bodyMedium!.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
          if (action != null) ...[const SizedBox(height: Gap.lg), action!],
        ],
      ),
    );
  }
}

/// Grey placeholder blocks that hold the layout while data loads.
class SkeletonList extends StatefulWidget {
  const SkeletonList({super.key, this.rows = 4});
  final int rows;

  @override
  State<SkeletonList> createState() => _SkeletonListState();
}

class _SkeletonListState extends State<SkeletonList>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.of(context).disableAnimations;
    final base = context.colors.surfaceContainerHigh;
    return Semantics(
      label: 'Loading',
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (context, _) => Opacity(
          opacity: reduce ? 0.8 : 0.55 + 0.35 * _pulse.value,
          child: Column(
            children: [
              for (var i = 0; i < widget.rows; i++)
                Container(
                  height: i == 0 ? 52 : 64,
                  margin: const EdgeInsets.only(bottom: Gap.md),
                  decoration: BoxDecoration(
                    color: base,
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Loads data, shows a skeleton first, keeps old data visible while it
/// reloads, reloads when [AppState.version] changes, and polls every second
/// while [pollWhile] is true.
class Loader<T> extends StatefulWidget {
  const Loader({
    super.key,
    required this.load,
    required this.builder,
    this.pollWhile,
    this.live,
    this.skeletonRows = 4,
    this.padded = true,
    this.frame,
  });

  final Future<T> Function() load;

  /// Wraps the loading and error states, for screens whose scaffold
  /// depends on the data.
  final Widget Function(Widget child)? frame;
  final Widget Function(
    BuildContext context,
    T data,
    Future<void> Function() reload,
  )
  builder;
  final bool Function(T data)? pollWhile;

  /// Re-reads on this interval while the screen is actually visible, so changes
  /// made from another device show up without a tap. The local stack has no
  /// Realtime server, so this is short polling.
  final Duration? live;
  final int skeletonRows;
  final bool padded;

  @override
  State<Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<Loader<T>> {
  T? _data;
  Object? _error;
  bool _has = false;
  int _version = -1;
  Timer? _poll;
  bool _busy = false;

  Future<void> reload() async {
    if (_busy) return;
    _busy = true;
    try {
      final d = await widget.load();
      if (!mounted) return;
      setState(() {
        _data = d;
        _has = true;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      _busy = false;
      _schedulePoll();
    }
  }

  void _schedulePoll() {
    _poll?.cancel();
    if (!mounted || !_has) return;
    if (widget.pollWhile?.call(_data as T) ?? false) {
      _poll = Timer(const Duration(seconds: 1), reload);
    } else if (widget.live != null) {
      _poll = Timer(
        widget.live!,
        () => _visible() ? reload() : _schedulePoll(),
      );
    }
  }

  /// False on a background tab, under another page, or when the app is hidden.
  bool _visible() {
    if (!mounted || !TickerMode.valuesOf(context).enabled) return false;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return false;
    final life = WidgetsBinding.instance.lifecycleState;
    return life == null || life == AppLifecycleState.resumed;
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = AppScope.of(context).version;
    if (v != _version) {
      _version = v;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => mounted ? reload() : null,
      );
    }
    if (!_has) {
      final Widget child;
      if (_error != null) {
        child = ErrorPanel(error: _error!, onRetry: reload);
      } else {
        final s = SkeletonList(rows: widget.skeletonRows);
        child = widget.padded
            ? Padding(
                padding: const EdgeInsets.fromLTRB(
                  Gap.page,
                  Gap.sm,
                  Gap.page,
                  0,
                ),
                child: s,
              )
            : s;
      }
      return widget.frame?.call(child) ?? child;
    }
    return widget.builder(context, _data as T, reload);
  }
}

class ErrorPanel extends StatelessWidget {
  const ErrorPanel({super.key, required this.error, required this.onRetry});
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.cloud_off_outlined,
      title: 'Could not load this screen',
      body: friendlyError(error),
      action: OutlinedButton(
        onPressed: onRetry,
        child: const Text('Try again'),
      ),
    );
  }
}

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

void showError(BuildContext context, Object error) =>
    showMessage(context, friendlyError(error));

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
  bool destructive = false,
}) async {
  final c = context.colors;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: destructive
              ? TextButton.styleFrom(foregroundColor: c.error)
              : null,
          child: Text(action),
        ),
      ],
    ),
  );
  return ok ?? false;
}

enum BusyKind { filled, outlined, destructive }

/// Button that runs an async action, shows progress, and blocks double taps.
class BusyButton extends StatefulWidget {
  const BusyButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = BusyKind.filled,
    this.icon,
  });

  final String label;
  final Future<void> Function()? onPressed;
  final BusyKind kind;
  final IconData? icon;

  @override
  State<BusyButton> createState() => _BusyButtonState();
}

class _BusyButtonState extends State<BusyButton> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final onPressed = widget.onPressed == null || _busy ? null : _run;
    final fg = switch (widget.kind) {
      BusyKind.filled => c.onPrimary,
      BusyKind.outlined => c.primary,
      BusyKind.destructive => c.error,
    };
    final child = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_busy)
          SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2.2, color: fg),
          )
        else if (widget.icon != null)
          Icon(widget.icon, size: 20),
        if (_busy || widget.icon != null) const SizedBox(width: Gap.sm),
        Flexible(child: Text(widget.label, overflow: TextOverflow.ellipsis)),
      ],
    );
    return switch (widget.kind) {
      BusyKind.filled => FilledButton(onPressed: onPressed, child: child),
      BusyKind.outlined => OutlinedButton(onPressed: onPressed, child: child),
      BusyKind.destructive => OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: c.error,
          side: BorderSide(color: c.error.withValues(alpha: 0.7), width: 1.5),
        ),
        child: child,
      ),
    };
  }
}

/// Full-width dropdown that matches the text fields.
class Choice<T> extends StatelessWidget {
  const Choice({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.hint,
  });

  final T? value;
  final List<(T, String)> items;
  final ValueChanged<T?>? onChanged;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<T>(
      initialValue: value,
      key: ValueKey(value),
      isExpanded: true,
      hint: hint == null ? null : Text(hint!),
      borderRadius: BorderRadius.circular(12),
      dropdownColor: context.colors.surface,
      icon: const Icon(Icons.expand_more),
      style: context.text.bodyLarge,
      items: [
        for (final (v, label) in items)
          DropdownMenuItem<T>(
            value: v,
            child: Text(label, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: onChanged,
    );
  }
}

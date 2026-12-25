import 'package:flutter/material.dart';

import '../../core/theme/app_radius.dart';

/// Hosts [child] beside a collapsed left [rail], with a [panel] that slides in
/// from the left edge over both.
///
/// Meant to sit inside a [SafeArea]: the rail, panel and scrim extend back out
/// over the system insets so they cover the full height. Pass [extendTop]
/// false when an app bar already sits above the host.
///
/// The scrim is visual only; pointer events still reach [child], so callers
/// close the panel from their own pointer listener.
class SideDrawerHost extends StatelessWidget {
  const SideDrawerHost({
    super.key,
    required this.open,
    required this.width,
    required this.rail,
    required this.railWidth,
    required this.panel,
    required this.child,
    this.extendTop = true,
  });

  final bool open;
  final double width;
  final Widget rail;
  final double railWidth;
  final Widget panel;
  final Widget child;
  final bool extendTop;

  static const _duration = Duration(milliseconds: 220);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final view = MediaQueryData.fromView(View.of(context)).padding;
    final remaining = MediaQuery.paddingOf(context);
    // Only the insets an ancestor SafeArea consumed need extending back over.
    final insets = EdgeInsets.fromLTRB(
      view.left - remaining.left,
      view.top - remaining.top,
      view.right - remaining.right,
      view.bottom - remaining.bottom,
    );
    final top = extendTop ? insets.top : 0.0;
    final surface = isDark ? scheme.surfaceContainerHigh : scheme.surface;
    final edgePadding = EdgeInsets.only(top: top, left: insets.left);
    final panelWidth = width + insets.left;

    // The bottom inset is not padded away: it is handed down so
    // [SideDrawerFooter] can extend its solid bar to the screen edge.
    Widget edge(Widget content) => Padding(
      padding: edgePadding,
      child: MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(padding: EdgeInsets.only(bottom: view.bottom)),
        child: content,
      ),
    );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Padding(
          padding: EdgeInsets.only(left: railWidth),
          child: child,
        ),
        Positioned(
          top: -top,
          bottom: -insets.bottom,
          left: -insets.left,
          width: railWidth + insets.left,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: surface,
              border: Border(
                right: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.6),
                  width: 0.5,
                ),
              ),
            ),
            child: edge(rail),
          ),
        ),
        Positioned(
          left: -insets.left,
          top: -top,
          right: -insets.right,
          bottom: -insets.bottom,
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: open ? 1 : 0,
              duration: _duration,
              child: ColoredBox(
                color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.22),
              ),
            ),
          ),
        ),
        AnimatedPositioned(
          duration: _duration,
          curve: Curves.easeOutCubic,
          top: -top,
          bottom: -insets.bottom,
          left: open ? -insets.left : -panelWidth - insets.left - 24,
          width: panelWidth,
          child: Material(
            color: surface,
            elevation: 8,
            shadowColor: scheme.shadow.withValues(alpha: isDark ? 0.6 : 0.25),
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.horizontal(
                right: Radius.circular(AppRadius.lg),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: edge(panel),
          ),
        ),
      ],
    );
  }
}

/// Bottom section of a [SideDrawerHost] rail or panel: an optional [submit]
/// above a full-width solid toggle bar that runs to the bottom screen edge.
class SideDrawerFooter extends StatelessWidget {
  const SideDrawerFooter({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.submit,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final Widget? submit;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?submit,
        Tooltip(
          message: tooltip,
          child: Material(
            color: scheme.primary,
            child: InkWell(
              onTap: onPressed,
              child: SizedBox(
                height: 36 + bottomInset,
                child: Center(
                  child: Icon(icon, size: 24, color: scheme.onPrimary),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

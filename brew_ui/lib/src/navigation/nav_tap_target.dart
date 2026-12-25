import 'package:flutter/material.dart';

import '../tokens/brew_layout.dart';

/// The tappable area of a navigation entry: ink, a hover wash, a visible
/// focus ring, a slight press, and one labelled node for screen readers.
/// Internal to brew_ui's navigation widgets.
class NavTapTarget extends StatefulWidget {
  const NavTapTarget({
    super.key,
    required this.label,
    required this.onTap,
    required this.builder,
    required this.focusRing,
    required this.hover,
    this.onLongPress,
    this.longPressHint,
    this.selected,
    this.header = false,
    this.hint,
    this.value,
    this.borderRadius = const BorderRadius.all(Radius.circular(10)),
    this.ringInset = EdgeInsets.zero,
    this.autofocus = false,
    this.pressScale = true,
  });

  /// What a screen reader says. The visible text under [builder] is hidden
  /// from it, so nothing is read twice.
  final String label;
  final String? hint;
  final String? value;
  final bool? selected;

  /// A heading as well as a button: a page title that opens a menu.
  final bool header;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final String? longPressHint;
  final Color focusRing;
  final Color hover;
  final BorderRadius borderRadius;

  /// Pulls the focus ring in from the edges of the tappable area.
  final EdgeInsets ringInset;
  final bool autofocus;
  final bool pressScale;

  /// Builds the entry; `hovered` and `focused` are for its own emphasis.
  final Widget Function(BuildContext context, bool hovered, bool focused)
  builder;

  @override
  State<NavTapTarget> createState() => _NavTapTargetState();
}

class _NavTapTargetState extends State<NavTapTarget> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  void _set(VoidCallback change) {
    if (mounted) setState(change);
  }

  @override
  Widget build(BuildContext context) {
    final reduced = BrewMotion.reduced(context);
    final content = AnimatedScale(
      scale: _pressed && widget.pressScale && !reduced ? 0.96 : 1,
      duration: BrewMotion.of(context, const Duration(milliseconds: 110)),
      curve: BrewMotion.enter,
      child: widget.builder(context, _hovered, _focused),
    );
    return Semantics(
      container: true,
      button: true,
      enabled: widget.onTap != null,
      selected: widget.selected,
      header: widget.header,
      label: widget.label,
      hint: widget.hint,
      value: widget.value,
      onLongPressHint: widget.onLongPress == null ? null : widget.longPressHint,
      child: InkWell(
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        autofocus: widget.autofocus,
        borderRadius: widget.borderRadius,
        hoverColor: widget.hover,
        // The ring below is the focus signal; a wash on top would hide it.
        focusColor: Colors.transparent,
        onHover: (v) => _set(() => _hovered = v),
        onFocusChange: (v) => _set(() => _focused = v),
        onHighlightChanged: (v) => _set(() => _pressed = v),
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            ExcludeSemantics(child: content),
            if (_focused)
              Positioned.fill(
                child: IgnorePointer(
                  child: Padding(
                    padding: widget.ringInset,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: widget.borderRadius,
                        border: Border.all(color: widget.focusRing, width: 2),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A count on a navigation icon. Hidden at zero.
class NavBadge extends StatelessWidget {
  const NavBadge({
    super.key,
    required this.count,
    required this.child,
    this.color,
    this.textColor,
  });

  final int? count;
  final Widget child;

  /// The theme's badge colours when left out.
  final Color? color;
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    final n = count ?? 0;
    if (n <= 0) return child;
    return Badge(
      backgroundColor: color,
      textColor: textColor,
      label: Text(n > 99 ? '99+' : '$n'),
      child: child,
    );
  }
}

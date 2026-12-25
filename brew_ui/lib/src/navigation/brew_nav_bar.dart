import 'package:flutter/material.dart';

import '../theme/brew_theme.dart';
import '../tokens/brew_layout.dart';
import 'brew_nav_style.dart';
import 'brew_spring.dart';
import 'nav_tap_target.dart';

/// The bottom bar of a phone layout: up to five places, each one tap away.
///
/// One indicator slides between the entries on a spring, so a second tap
/// while it is still moving simply redirects it. Every entry is at least
/// 48 px in both directions and keeps its label, so the bar reads without
/// knowing the icons.
///
/// [selectedId] may be null, or name no entry, when the current page is not
/// on the bar; then nothing is marked.
class BrewNavBar extends StatefulWidget {
  const BrewNavBar({
    super.key,
    required this.items,
    required this.selectedId,
    required this.onSelected,
    this.onLongPress,
    this.longPressHint,
    this.style,
  }) : assert(items.length >= 2 && items.length <= 5);

  final List<BrewNavItem> items;
  final String? selectedId;

  /// Called for every tap, including one on the entry that is already
  /// selected, so the app can scroll to the top or go back to its first page.
  final ValueChanged<String> onSelected;

  /// A long press anywhere on the bar, such as to edit it.
  final VoidCallback? onLongPress;

  /// What the long press does, for screen readers ("Edit the bar").
  final String? longPressHint;

  final BrewNavStyle? style;

  /// Labels stop growing here: a bar is five narrow columns, and a larger
  /// label would be cut off. The full name stays available to screen readers.
  static const double maxLabelScale = 1.3;

  @override
  State<BrewNavBar> createState() => _BrewNavBarState();
}

class _BrewNavBarState extends State<BrewNavBar>
    with SingleTickerProviderStateMixin {
  late final BrewSpringValue _position = BrewSpringValue(
    vsync: this,
    initial: _index.toDouble().clamp(0, double.infinity),
  );

  int get _index =>
      widget.items.indexWhere((item) => item.id == widget.selectedId);

  @override
  void didUpdateWidget(BrewNavBar old) {
    super.didUpdateWidget(old);
    final index = _index;
    if (index < 0) return;
    final wasShown = old.items.any((item) => item.id == old.selectedId);
    // Nothing was marked before, so there is nowhere to slide from.
    _position.moveTo(
      index.toDouble(),
      animate: wasShown && !BrewMotion.reduced(context),
    );
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style ?? BrewNavStyle.of(context);
    final type = context.brewType;
    final scaler = MediaQuery.textScalerOf(
      context,
    ).clamp(maxScaleFactor: BrewNavBar.maxLabelScale);
    final labelStyle = type.label.copyWith(fontSize: 12, height: 1.3);
    // Text lays out to whole pixels, so the row must too.
    final labelHeight = (scaler.scale(12) * 1.3).ceilToDouble();
    final height = 8 + _pill.height + 4 + labelHeight + 8;
    final index = _index;
    final selected = index < 0 ? null : widget.items[index];

    return DecoratedBox(
      decoration:
          style.decoration ??
          BoxDecoration(
            color: style.surface,
            border: Border(top: BorderSide(color: style.divider)),
          ),
      child: Material(
        type: MaterialType.transparency,
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: height,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final slot = constraints.maxWidth / widget.items.length;
                return Stack(
                  children: [
                    AnimatedBuilder(
                      animation: _position.animation,
                      // From the start edge, as the row of entries is laid
                      // out, so it is under the right one in right-to-left.
                      builder: (context, child) => PositionedDirectional(
                        key: brewNavIndicatorKey,
                        start: (_position.value + 0.5) * slot - _pill.width / 2,
                        top: 8,
                        width: _pill.width,
                        height: _pill.height,
                        child: child!,
                      ),
                      child: AnimatedOpacity(
                        opacity: selected == null ? 0 : 1,
                        duration: BrewMotion.of(context, BrewMotion.fast),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: selected == null
                                ? style.indicator
                                : style.indicatorFor(selected),
                            borderRadius: BorderRadius.circular(
                              _pill.height / 2,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final item in widget.items)
                          Expanded(
                            child: _BarEntry(
                              item: item,
                              selected: item.id == widget.selectedId,
                              style: style,
                              labelStyle: labelStyle,
                              scaler: scaler,
                              onTap: () => widget.onSelected(item.id),
                              onLongPress: widget.onLongPress,
                              longPressHint: widget.longPressHint,
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

const _pill = Size(56, 32);

class _BarEntry extends StatelessWidget {
  const _BarEntry({
    required this.item,
    required this.selected,
    required this.style,
    required this.labelStyle,
    required this.scaler,
    required this.onTap,
    required this.onLongPress,
    required this.longPressHint,
  });

  final BrewNavItem item;
  final bool selected;
  final BrewNavStyle style;
  final TextStyle labelStyle;
  final TextScaler scaler;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final String? longPressHint;

  @override
  Widget build(BuildContext context) {
    final badge = item.badge ?? 0;
    return NavTapTarget(
      label: item.label,
      value: badge > 0 ? '$badge new' : null,
      hint: item.hint,
      selected: selected,
      onTap: onTap,
      onLongPress: onLongPress,
      longPressHint: longPressHint,
      focusRing: style.focusRing,
      hover: style.hover,
      borderRadius: BorderRadius.circular(14),
      ringInset: const EdgeInsets.all(3),
      builder: (context, hovered, focused) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
        child: Column(
          children: [
            SizedBox(
              height: _pill.height,
              child: Center(
                child: NavBadge(
                  count: item.badge,
                  color: style.badge,
                  textColor: style.onBadge,
                  child: Icon(
                    selected ? item.selectedIcon ?? item.icon : item.icon,
                    size: 24,
                    color: selected
                        ? style.selectedIconFor(item)
                        : style.foreground,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              item.label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              textScaler: scaler,
              style: labelStyle.copyWith(
                color: selected ? style.selectedForeground : style.foreground,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

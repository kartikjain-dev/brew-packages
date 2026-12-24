import 'package:flutter/material.dart';

import '../theme/brew_theme.dart';
import '../tokens/brew_layout.dart';
import 'brew_nav_style.dart';
import 'brew_spring.dart';
import 'nav_tap_target.dart';

/// Tells a rail or sidebar it sits in a [BrewNavPanel], which paints the
/// surface once for both.
class _PanelScope extends InheritedWidget {
  const _PanelScope({required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_PanelScope>() != null;

  @override
  bool updateShouldNotify(_PanelScope old) => false;
}

Widget _surface(BuildContext context, BrewNavStyle style, Widget child) {
  final body = Material(type: MaterialType.transparency, child: child);
  if (_PanelScope.of(context)) return body;
  return DecoratedBox(
    decoration: style.decoration ?? BoxDecoration(color: style.surface),
    child: body,
  );
}

/// The narrow strip of a tablet layout, and of a collapsed sidebar: an icon
/// with its name underneath for each place, so nothing depends on a hover.
///
/// The entries scroll when the window is too short for them, with the
/// scrollbar always shown, and [trailing] stays at the bottom while there is
/// room. One indicator slides between the entries on a spring.
class BrewNavRail extends StatefulWidget {
  const BrewNavRail({
    super.key,
    required this.items,
    required this.selectedId,
    required this.onSelected,
    this.leading,
    this.trailing,
    this.style,
    this.width = defaultWidth,
  });

  static const double defaultWidth = 80;

  /// Labels stop growing here, as in [BrewNavBar]: the strip is one narrow
  /// column.
  static const double maxLabelScale = 1.3;

  final List<BrewNavItem> items;
  final String? selectedId;

  /// Called for every tap, including one on the selected entry.
  final ValueChanged<String> onSelected;

  /// Above the entries and fixed: the app mark, a search button.
  final Widget? leading;

  /// Below the entries: the account, a way to expand.
  final Widget? trailing;

  final BrewNavStyle? style;
  final double width;

  @override
  State<BrewNavRail> createState() => _BrewNavRailState();
}

class _BrewNavRailState extends State<BrewNavRail>
    with SingleTickerProviderStateMixin {
  final _scroll = ScrollController();
  late final BrewSpringValue _position = BrewSpringValue(
    vsync: this,
    initial: _index.toDouble().clamp(0, double.infinity),
  );

  int get _index =>
      widget.items.indexWhere((item) => item.id == widget.selectedId);

  @override
  void didUpdateWidget(BrewNavRail old) {
    super.didUpdateWidget(old);
    final index = _index;
    if (index < 0) return;
    final wasShown = old.items.any((item) => item.id == old.selectedId);
    _position.moveTo(
      index.toDouble(),
      animate: wasShown && !BrewMotion.reduced(context),
    );
  }

  @override
  void dispose() {
    _position.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style ?? BrewNavStyle.of(context);
    final scaler = MediaQuery.textScalerOf(
      context,
    ).clamp(maxScaleFactor: BrewNavRail.maxLabelScale);
    final labelStyle = context.brewType.label.copyWith(
      fontSize: 11.5,
      height: 1.3,
    );
    // Text lays out to whole pixels, so the row must too.
    final extent =
        6 +
        _railPill.height +
        4 +
        (scaler.scale(11.5) * 1.3).ceilToDouble() +
        6;
    final index = _index;
    final selected = index < 0 ? null : widget.items[index];

    final entries = SizedBox(
      height: extent * widget.items.length,
      child: Stack(
        children: [
          AnimatedBuilder(
            animation: _position.animation,
            builder: (context, child) => Positioned(
              key: brewNavIndicatorKey,
              top: _position.value * extent + 6,
              left: (widget.width - _railPill.width) / 2,
              width: _railPill.width,
              height: _railPill.height,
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
                  borderRadius: BorderRadius.circular(_railPill.height / 2),
                ),
              ),
            ),
          ),
          Column(
            children: [
              for (final item in widget.items)
                SizedBox(
                  height: extent,
                  child: _RailEntry(
                    item: item,
                    selected: item.id == widget.selectedId,
                    style: style,
                    labelStyle: labelStyle,
                    scaler: scaler,
                    onTap: () => widget.onSelected(item.id),
                  ),
                ),
            ],
          ),
        ],
      ),
    );

    return SizedBox(
      width: widget.width,
      child: _surface(
        context,
        style,
        SafeArea(
          right: false,
          child: Column(
            children: [
              ?widget.leading,
              Expanded(
                child: Scrollbar(
                  controller: _scroll,
                  thumbVisibility: true,
                  child: CustomScrollView(
                    controller: _scroll,
                    slivers: [
                      SliverToBoxAdapter(child: entries),
                      if (widget.trailing != null)
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: widget.trailing,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const _railPill = Size(56, 32);

class _RailEntry extends StatelessWidget {
  const _RailEntry({
    required this.item,
    required this.selected,
    required this.style,
    required this.labelStyle,
    required this.scaler,
    required this.onTap,
  });

  final BrewNavItem item;
  final bool selected;
  final BrewNavStyle style;
  final TextStyle labelStyle;
  final TextScaler scaler;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final badge = item.badge ?? 0;
    return NavTapTarget(
      label: item.label,
      value: badge > 0 ? '$badge new' : null,
      hint: item.hint,
      selected: selected,
      onTap: onTap,
      focusRing: style.focusRing,
      hover: style.hover,
      borderRadius: BorderRadius.circular(14),
      ringInset: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      builder: (context, hovered, focused) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Column(
          children: [
            SizedBox(
              height: _railPill.height,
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

/// A titled run of entries in a [BrewSidebar]. Leave [label] out for entries
/// that need no heading, such as a lone Home at the top; further down, a
/// section without a heading is set off by a hairline.
@immutable
class BrewSidebarSection {
  const BrewSidebarSection({this.label, required this.items});

  final String? label;
  final List<BrewNavItem> items;
}

/// The full sidebar of a desktop layout: every place by name, under plain
/// section headings.
///
/// Rows are compact where a mouse is the pointer and 48 px tall on touch
/// platforms. The list scrolls when it is taller than the window and keeps
/// the selected row in view. One indicator slides between rows on a spring.
class BrewSidebar extends StatefulWidget {
  const BrewSidebar({
    super.key,
    required this.sections,
    required this.selectedId,
    required this.onSelected,
    this.header,
    this.footer,
    this.style,
    this.width = defaultWidth,
  });

  static const double defaultWidth = 248;

  final List<BrewSidebarSection> sections;
  final String? selectedId;

  /// Called for every tap, including one on the selected row.
  final ValueChanged<String> onSelected;

  /// Above the list and fixed: the app's name, a search field.
  final Widget? header;

  /// Below the list and fixed: the account.
  final Widget? footer;

  final BrewNavStyle? style;
  final double width;

  @override
  State<BrewSidebar> createState() => _BrewSidebarState();
}

class _BrewSidebarState extends State<BrewSidebar>
    with SingleTickerProviderStateMixin {
  final _scroll = ScrollController();
  late final BrewSpringValue _offset = BrewSpringValue(vsync: this);
  bool _placed = false;

  // Set in build, read after it to place the indicator and keep it in view.
  double _rowExtent = 0;
  double _labelExtent = 0;

  static const _topPadding = 8.0;
  static const _sectionGap = 8.0;
  static const _ruleExtent = 9.0;

  /// The top of the selected row inside the list, or null when none is.
  double? _selectedTop(List<BrewSidebarSection> sections, String? id) {
    var y = _topPadding;
    for (final section in sections) {
      y += _leadExtent(section, sections);
      for (final item in section.items) {
        if (item.id == id) return y;
        y += _rowExtent;
      }
      y += _sectionGap;
    }
    return null;
  }

  double get _contentHeight {
    var y = _topPadding;
    for (final section in widget.sections) {
      y += _leadExtent(section, widget.sections);
      y += _rowExtent * section.items.length + _sectionGap;
    }
    return y;
  }

  /// What sits above a section's rows: its heading, or a hairline when it
  /// has none and is not the first, so it does not read as part of the
  /// section before it.
  double _leadExtent(
    BrewSidebarSection section,
    List<BrewSidebarSection> sections,
  ) => section.label != null
      ? _labelExtent
      : identical(section, sections.first)
      ? 0
      : _ruleExtent;

  BrewNavItem? get _selectedItem {
    for (final section in widget.sections) {
      for (final item in section.items) {
        if (item.id == widget.selectedId) return item;
      }
    }
    return null;
  }

  void _place({required bool animate}) {
    final top = _selectedTop(widget.sections, widget.selectedId);
    if (top == null) return;
    _offset.moveTo(top, animate: animate && _placed);
    _placed = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(top, animate));
  }

  void _reveal(double top, bool animate) {
    if (!mounted || !_scroll.hasClients) return;
    final position = _scroll.position;
    final start = position.pixels;
    final end = start + position.viewportDimension;
    double? to;
    if (top < start) to = top - _topPadding;
    if (top + _rowExtent > end) {
      to = top + _rowExtent + _topPadding - position.viewportDimension;
    }
    if (to == null) return;
    to = to.clamp(0, position.maxScrollExtent);
    if (animate) {
      position.animateTo(
        to,
        duration: BrewMotion.fast,
        curve: BrewMotion.enter,
      );
    } else {
      position.jumpTo(to);
    }
  }

  @override
  void didUpdateWidget(BrewSidebar old) {
    super.didUpdateWidget(old);
    if (old.selectedId != widget.selectedId ||
        old.sections != widget.sections) {
      // Extents are from the last build; text scale rarely changes with it.
      _place(animate: !BrewMotion.reduced(context));
    }
  }

  @override
  void dispose() {
    _offset.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style ?? BrewNavStyle.of(context);
    final type = context.brewType;
    final scaler = MediaQuery.textScalerOf(context);
    final rowStyle = type.body.copyWith(fontSize: 14, height: 1.3);
    final headingStyle = type.label.copyWith(
      fontSize: 12,
      height: 1.3,
      color: style.mutedForeground,
      letterSpacing: 0,
    );
    final minRow = brewTouchFirst(context) ? 48.0 : 36.0;
    final rowExtent = (scaler.scale(14) * 1.3 + 16).clamp(minRow, 96.0);
    final labelExtent = scaler.scale(12) * 1.3 + 20;
    final metricsChanged =
        rowExtent != _rowExtent || labelExtent != _labelExtent;
    _rowExtent = rowExtent;
    _labelExtent = labelExtent;
    if (!_placed || metricsChanged) _place(animate: false);
    final selected = _selectedItem;

    final list = SizedBox(
      height: _contentHeight,
      child: Stack(
        children: [
          AnimatedBuilder(
            animation: _offset.animation,
            builder: (context, child) => Positioned(
              key: brewNavIndicatorKey,
              top: _offset.value + 2,
              left: 8,
              right: 8,
              height: rowExtent - 4,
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
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: _topPadding),
              for (final section in widget.sections) ...[
                if (section.label != null)
                  SizedBox(
                    height: labelExtent,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 16, 0),
                      child: Semantics(
                        header: true,
                        child: Text(
                          section.label!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: headingStyle,
                        ),
                      ),
                    ),
                  )
                else if (!identical(section, widget.sections.first))
                  SizedBox(
                    height: _ruleExtent,
                    child: Center(
                      child: Divider(
                        height: 1,
                        thickness: 1,
                        indent: 20,
                        endIndent: 20,
                        color: style.divider,
                      ),
                    ),
                  ),
                for (final item in section.items)
                  SizedBox(
                    height: rowExtent,
                    child: _SidebarRow(
                      item: item,
                      selected: item.id == widget.selectedId,
                      style: style,
                      textStyle: rowStyle,
                      hintStyle: headingStyle,
                      onTap: () => widget.onSelected(item.id),
                    ),
                  ),
                const SizedBox(height: _sectionGap),
              ],
            ],
          ),
        ],
      ),
    );

    return SizedBox(
      width: widget.width,
      child: _surface(
        context,
        style,
        SafeArea(
          right: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ?widget.header,
              Expanded(
                child: Scrollbar(
                  controller: _scroll,
                  thumbVisibility: true,
                  child: SingleChildScrollView(
                    controller: _scroll,
                    child: list,
                  ),
                ),
              ),
              ?widget.footer,
            ],
          ),
        ),
      ),
    );
  }
}

class _SidebarRow extends StatelessWidget {
  const _SidebarRow({
    required this.item,
    required this.selected,
    required this.style,
    required this.textStyle,
    required this.hintStyle,
    required this.onTap,
  });

  final BrewNavItem item;
  final bool selected;
  final BrewNavStyle style;
  final TextStyle textStyle;
  final TextStyle hintStyle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final badge = item.badge ?? 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: NavTapTarget(
        label: item.label,
        value: badge > 0 ? '$badge new' : null,
        hint: item.hint,
        selected: selected,
        onTap: onTap,
        focusRing: style.focusRing,
        hover: style.hover,
        borderRadius: BorderRadius.circular(8),
        ringInset: const EdgeInsets.symmetric(vertical: 2),
        pressScale: false,
        builder: (context, hovered, focused) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Icon(
                selected ? item.selectedIcon ?? item.icon : item.icon,
                size: 20,
                color: selected
                    ? style.selectedIconFor(item)
                    : style.foreground,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textStyle.copyWith(
                    color: selected
                        ? style.selectedForeground
                        : style.foreground,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
              if (badge > 0)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Text(
                    badge > 99 ? '99+' : '$badge',
                    style: hintStyle.copyWith(
                      color: selected
                          ? style.selectedForeground
                          : style.mutedForeground,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                )
              else if (item.shortcut != null && (hovered || focused))
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Text(item.shortcut!, style: hintStyle),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The side panel of a wide layout, switching between a [BrewNavRail] and a
/// [BrewSidebar] as it collapses and expands.
///
/// The width follows a spring, so toggling again mid-way turns it around
/// without a jump. Neither child reflows while the width changes: the rail
/// fades out as the sidebar fades in behind the moving edge. Under reduced
/// motion the switch is instant.
class BrewNavPanel extends StatefulWidget {
  const BrewNavPanel({
    super.key,
    required this.expanded,
    required this.rail,
    required this.sidebar,
    this.railWidth = BrewNavRail.defaultWidth,
    this.sidebarWidth = BrewSidebar.defaultWidth,
    this.style,
  });

  final bool expanded;

  /// Shown collapsed. Give it [railWidth].
  final Widget rail;

  /// Shown expanded. Give it [sidebarWidth].
  final Widget sidebar;

  final double railWidth;
  final double sidebarWidth;
  final BrewNavStyle? style;

  @override
  State<BrewNavPanel> createState() => _BrewNavPanelState();
}

class _BrewNavPanelState extends State<BrewNavPanel>
    with SingleTickerProviderStateMixin {
  late final BrewSpringValue _open = BrewSpringValue(
    vsync: this,
    initial: widget.expanded ? 1 : 0,
  );

  @override
  void didUpdateWidget(BrewNavPanel old) {
    super.didUpdateWidget(old);
    if (old.expanded != widget.expanded) {
      _open.moveTo(
        widget.expanded ? 1 : 0,
        animate: !BrewMotion.reduced(context),
      );
    }
  }

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  Widget _layer(Widget child, double width, double opacity, bool live) =>
      Positioned(
        top: 0,
        bottom: 0,
        left: 0,
        width: width,
        child: IgnorePointer(
          ignoring: !live,
          child: ExcludeFocus(
            excluding: !live,
            child: ExcludeSemantics(
              excluding: !live,
              child: Opacity(opacity: opacity, child: child),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final style = widget.style ?? BrewNavStyle.of(context);
    return AnimatedBuilder(
      animation: _open.animation,
      builder: (context, _) {
        final t = _open.value.clamp(0.0, 1.0);
        final width =
            widget.railWidth + (widget.sidebarWidth - widget.railWidth) * t;
        final moving = _open.isAnimating;
        // Both are built for the whole move, so the one coming in can take
        // keyboard focus from the control that started it.
        final showRail = moving || !widget.expanded;
        final showSidebar = moving || widget.expanded;
        return SizedBox(
          width: width,
          child: DecoratedBox(
            decoration: style.decoration ?? BoxDecoration(color: style.surface),
            child: ClipRect(
              child: _PanelScope(
                child: Stack(
                  children: [
                    if (showSidebar)
                      _layer(
                        widget.sidebar,
                        widget.sidebarWidth,
                        moving ? ((t - 0.2) / 0.8).clamp(0.0, 1.0) : 1,
                        widget.expanded,
                      ),
                    if (showRail)
                      _layer(
                        widget.rail,
                        widget.railWidth,
                        moving ? (1 - t / 0.5).clamp(0.0, 1.0) : 1,
                        !widget.expanded,
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

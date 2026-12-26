import 'package:flutter/material.dart';

import '../theme/brew_theme.dart';
import 'brew_nav_style.dart';
import 'nav_tap_target.dart';

/// A page that a breadcrumb can switch to: a sibling of the crumb.
@immutable
class BrewCrumbOption {
  const BrewCrumbOption({
    required this.id,
    required this.label,
    this.icon,
    this.selected = false,
  });

  final String id;
  final String label;
  final IconData? icon;

  /// The option the crumb currently shows.
  final bool selected;
}

/// One step of a breadcrumb trail.
@immutable
class BrewCrumb {
  const BrewCrumb({
    required this.label,
    this.onTap,
    this.options = const [],
    this.onOption,
  });

  final String label;

  /// Goes to this step. Leave null on the current page, and on a step that is
  /// only a heading, such as a group with no page of its own.
  final VoidCallback? onTap;

  /// The pages this step could be instead. With more than one, the crumb
  /// opens a menu of them, so siblings are one click away.
  final List<BrewCrumbOption> options;
  final ValueChanged<String>? onOption;

  bool get _hasMenu => options.length > 1 && onOption != null;

  /// The menu of sibling pages, on the trail and inside the fold alike.
  List<Widget> _optionItems() => [
    for (final option in options)
      MenuItemButton(
        leadingIcon: option.icon == null ? null : Icon(option.icon, size: 18),
        trailingIcon: option.selected
            ? const Icon(Icons.check_rounded, size: 18)
            : null,
        onPressed: () => onOption!(option.id),
        child: Text(option.label),
      ),
  ];
}

/// Where the current page sits, from its group down to the page itself.
///
/// The last crumb is the current page: it is drawn as the title and is the
/// only one announced as a heading. Earlier crumbs are quiet links. A trail
/// longer than [maxVisible] folds its middle into a "…" menu. So does a
/// shorter trail in a narrow space, parents and all, when that leaves the
/// current page's name more room: the name is the last thing to be cut
/// short. A folded step keeps what it did on the trail, its menu of sibling
/// pages included. In a very narrow space only the current page is shown.
class BrewBreadcrumbs extends StatelessWidget {
  const BrewBreadcrumbs({
    super.key,
    required this.crumbs,
    this.maxVisible = 4,
    this.titleStyle,
    this.style,
  }) : assert(maxVisible >= 2);

  final List<BrewCrumb> crumbs;
  final int maxVisible;

  /// The current page's text style. Defaults to the theme's small title.
  final TextStyle? titleStyle;
  final BrewNavStyle? style;

  @override
  Widget build(BuildContext context) {
    if (crumbs.isEmpty) return const SizedBox.shrink();
    final style = this.style ?? BrewNavStyle.of(context);
    final type = context.brewType;
    final current = (titleStyle ?? type.titleSmall).copyWith(
      color: style.selectedForeground,
    );
    final parent = type.body.copyWith(
      fontSize: current.fontSize,
      height: current.height,
      color: style.foreground,
    );

    // The first step and the current page always show; the fold takes one of
    // the places between them.
    final tail = maxVisible > 2 ? maxVisible - 2 : 1;
    final folded = crumbs.length > maxVisible
        ? crumbs.sublist(1, crumbs.length - tail)
        : const <BrewCrumb>[];
    final shown = folded.isEmpty
        ? crumbs
        : [crumbs.first, ...crumbs.sublist(crumbs.length - tail)];
    final minTarget = brewTouchFirst(context) ? 48.0 : 32.0;

    // Narrower forms of the same trail, tried in turn when the one above
    // would cut the current page's name short: every step between the first
    // and the current folded, then every parent folded. The page's own name
    // is what a person reads the header for; while the fold fits, its
    // parents stay one tap away in the fold's menu.
    final plans = <({List<BrewCrumb> shown, List<BrewCrumb> folded, int at})>[
      (shown: shown, folded: folded, at: 1),
      if (shown.length > 2)
        (
          shown: [crumbs.first, crumbs.last],
          folded: crumbs.sublist(1, crumbs.length - 1),
          at: 1,
        ),
      if (crumbs.length > 1)
        (
          shown: [crumbs.last],
          folded: crumbs.sublist(0, crumbs.length - 1),
          at: 0,
        ),
    ];

    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Breadcrumb',
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Measured as Text will paint them: with what the style inherits
          // and with the system's bold text.
          final paintedCurrent = _painted(context, current);
          final paintedParent = _painted(context, parent);
          final whole = _natural(
            crumbs.last,
            paintedCurrent,
            MediaQuery.textScalerOf(context),
            Directionality.of(context),
          );
          List<double>? fit(
            ({List<BrewCrumb> shown, List<BrewCrumb> folded, int at}) plan,
          ) => _fit(
            context,
            plan.shown,
            current: paintedCurrent,
            parent: paintedParent,
            available: constraints.maxWidth,
            folded: plan.folded.isEmpty ? 0 : minTarget + _separator,
          );
          var plan = plans.first;
          var widths = fit(plan);
          for (final next in plans.skip(1)) {
            if (widths != null && widths.last >= whole - 0.5) break;
            final fitted = fit(next);
            // A narrower form is worth it only when it fits and gives the
            // page's name more room. Folding a parent that is shorter than
            // the fold's own button would hide it and cost room as well.
            if (fitted == null) continue;
            if (widths != null && fitted.last <= widths.last) continue;
            plan = next;
            widths = fitted;
          }
          final shown = plan.shown;
          final folded = plan.folded;
          // Too narrow for any parent: the page's own name is what matters.
          final from = widths == null ? shown.length - 1 : 0;
          final children = <Widget>[];
          for (var i = from; i < shown.length; i++) {
            final last = i == shown.length - 1;
            if (i > from) children.add(_Separator(style: style));
            if (i == plan.at && folded.isNotEmpty && widths != null) {
              children
                ..add(
                  _FoldedCrumbs(
                    crumbs: folded,
                    style: style,
                    textStyle: parent,
                  ),
                )
                ..add(_Separator(style: style));
            }
            final crumb = _Crumb(
              crumb: shown[i],
              current: last,
              style: style,
              textStyle: last ? current : parent,
            );
            children.add(
              widths == null
                  ? Flexible(child: crumb)
                  : ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: widths[i]),
                      child: crumb,
                    ),
            );
          }
          return Row(mainAxisSize: MainAxisSize.min, children: children);
        },
      ),
    );
  }

  static const _separator = 22.0;
  static const _smallest = 56.0;

  /// [style] as a [Text] below [context] paints it.
  static TextStyle _painted(BuildContext context, TextStyle style) {
    var painted = style.inherit
        ? DefaultTextStyle.of(context).style.merge(style)
        : style;
    if (MediaQuery.boldTextOf(context)) {
      painted = painted.merge(const TextStyle(fontWeight: FontWeight.bold));
    }
    return painted;
  }

  /// The width each crumb gets. When they do not all fit, parents are cut
  /// short first, from the left, and the current page last. Null when even
  /// the shortest forms do not fit.
  List<double>? _fit(
    BuildContext context,
    List<BrewCrumb> shown, {
    required TextStyle current,
    required TextStyle parent,
    required double available,
    required double folded,
  }) {
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final widths = <double>[
      for (var i = 0; i < shown.length; i++)
        _natural(
          shown[i],
          i == shown.length - 1 ? current : parent,
          scaler,
          direction,
        ),
    ];
    if (!available.isFinite) return widths;
    final room = available - folded - _separator * (shown.length - 1);
    var over = widths.fold<double>(0, (sum, w) => sum + w) - room;
    for (var i = 0; i < widths.length && over > 0; i++) {
      final floor = widths[i] < _smallest ? widths[i] : _smallest;
      final cut = (widths[i] - floor).clamp(0.0, over);
      widths[i] -= cut;
      over -= cut;
    }
    return over > 0.5 ? null : widths;
  }

  double _natural(
    BrewCrumb crumb,
    TextStyle style,
    TextScaler scaler,
    TextDirection direction,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: crumb.label, style: style),
      textDirection: direction,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final text = painter.width.ceilToDouble();
    painter.dispose();
    // Padding either side, plus the menu mark where there is one.
    return text + 12 + (crumb._hasMenu ? 18 : 0) + 1;
  }
}

class _Separator extends StatelessWidget {
  const _Separator({required this.style});

  final BrewNavStyle style;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 2),
    child: Icon(
      Icons.chevron_right_rounded,
      size: 18,
      color: style.mutedForeground,
    ),
  );
}

class _Crumb extends StatelessWidget {
  const _Crumb({
    required this.crumb,
    required this.current,
    required this.style,
    required this.textStyle,
  });

  final BrewCrumb crumb;
  final bool current;
  final BrewNavStyle style;
  final TextStyle textStyle;

  Widget _label({bool chevron = false}) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 6),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            crumb.label,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: textStyle,
          ),
        ),
        if (chevron)
          Padding(
            padding: const EdgeInsets.only(left: 2),
            child: Icon(
              Icons.unfold_more_rounded,
              size: 16,
              color: style.mutedForeground,
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final minHeight = brewTouchFirst(context) ? 48.0 : 32.0;
    final radius = BorderRadius.circular(8);

    if (crumb._hasMenu) {
      return MenuAnchor(
        menuChildren: crumb._optionItems(),
        builder: (context, controller, _) => ConstrainedBox(
          constraints: BoxConstraints(minHeight: minHeight),
          child: NavTapTarget(
            label: crumb.label,
            // Still the page's heading when it opens a menu.
            header: current,
            hint: current ? 'Current page. Shows related pages' : null,
            value: current ? null : 'Shows related pages',
            onTap: () =>
                controller.isOpen ? controller.close() : controller.open(),
            focusRing: style.focusRing,
            hover: style.hover,
            borderRadius: radius,
            pressScale: false,
            builder: (context, hovered, focused) =>
                Center(widthFactor: 1, child: _label(chevron: true)),
          ),
        ),
      );
    }

    if (crumb.onTap == null) {
      return ConstrainedBox(
        constraints: BoxConstraints(minHeight: minHeight),
        child: Center(
          widthFactor: 1,
          child: Semantics(
            header: current,
            label: crumb.label,
            child: ExcludeSemantics(child: _label()),
          ),
        ),
      );
    }

    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: NavTapTarget(
        label: crumb.label,
        onTap: crumb.onTap,
        focusRing: style.focusRing,
        hover: style.hover,
        borderRadius: radius,
        pressScale: false,
        builder: (context, hovered, focused) =>
            Center(widthFactor: 1, child: _label()),
      ),
    );
  }
}

class _FoldedCrumbs extends StatelessWidget {
  const _FoldedCrumbs({
    required this.crumbs,
    required this.style,
    required this.textStyle,
  });

  final List<BrewCrumb> crumbs;
  final BrewNavStyle style;
  final TextStyle textStyle;

  @override
  Widget build(BuildContext context) {
    final minHeight = brewTouchFirst(context) ? 48.0 : 32.0;
    return MenuAnchor(
      menuChildren: [
        for (final crumb in crumbs)
          // As on the trail: a step with sibling pages opens them, any other
          // goes to itself, and a plain heading is only named.
          if (crumb._hasMenu)
            SubmenuButton(
              menuChildren: crumb._optionItems(),
              child: Text(crumb.label),
            )
          else
            MenuItemButton(onPressed: crumb.onTap, child: Text(crumb.label)),
      ],
      builder: (context, controller, _) => ConstrainedBox(
        constraints: BoxConstraints.tightFor(
          width: minHeight,
          height: minHeight,
        ),
        child: NavTapTarget(
          label: crumbs.length == 1
              ? 'Show 1 hidden level'
              : 'Show ${crumbs.length} hidden levels',
          onTap: () =>
              controller.isOpen ? controller.close() : controller.open(),
          focusRing: style.focusRing,
          hover: style.hover,
          borderRadius: BorderRadius.circular(8),
          pressScale: false,
          builder: (context, hovered, focused) => Center(
            widthFactor: 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text('…', style: textStyle),
            ),
          ),
        ),
      ),
    );
  }
}

/// The bar at the top of a page: where you are, and what you can do here.
///
/// One row: an optional [leading] control (back, or a menu button), the
/// breadcrumb trail whose last step is the page's title, then [actions].
/// Use the same header on every page so titles and margins line up.
class BrewPageHeader extends StatelessWidget {
  const BrewPageHeader({
    super.key,
    required this.crumbs,
    this.leading,
    this.actions = const [],
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
    this.maxVisibleCrumbs = 4,
    this.titleStyle,
    this.showDivider = false,
    this.style,
  });

  /// From the group or destination down to this page. See [BrewBreadcrumbs].
  final List<BrewCrumb> crumbs;
  final Widget? leading;
  final List<Widget> actions;
  final EdgeInsetsGeometry padding;
  final int maxVisibleCrumbs;
  final TextStyle? titleStyle;
  final bool showDivider;
  final BrewNavStyle? style;

  @override
  Widget build(BuildContext context) {
    final style = this.style ?? BrewNavStyle.of(context);
    final minHeight = brewTouchFirst(context) ? 56.0 : 48.0;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: showDivider
            ? Border(bottom: BorderSide(color: style.divider))
            : null,
      ),
      child: Padding(
        padding: padding,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: minHeight),
          child: Row(
            children: [
              ?leading,
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: BrewBreadcrumbs(
                    crumbs: crumbs,
                    maxVisible: maxVisibleCrumbs,
                    titleStyle: titleStyle,
                    style: style,
                  ),
                ),
              ),
              ...actions,
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../navigation/brew_nav_bar.dart';
import '../navigation/brew_nav_style.dart';
import '../navigation/brew_side_nav.dart';
import '../tokens/brew_layout.dart';

/// One top-level destination.
class BrewNavDestination {
  const BrewNavDestination({
    required this.icon,
    required this.label,
    this.selectedIcon,
    this.badge,
  });

  final IconData icon;
  final IconData? selectedIcon;
  final String label;

  /// A count shown on the icon. Null or zero shows nothing.
  final int? badge;
}

/// Top-level navigation that adapts to width: a [BrewNavBar] on phones, a
/// labelled [BrewNavRail] from [compactBreakpoint], and a [BrewSidebar] from
/// [expandedBreakpoint].
///
/// For an app with a flat list of two to five places. An app with groups,
/// pinned pages or a collapsible sidebar composes [BrewNavBar],
/// [BrewNavRail], [BrewSidebar] and [BrewNavPanel] itself.
///
/// Router-agnostic. With go_router's `StatefulShellRoute`, pass the
/// navigation shell as [body], `shell.currentIndex` as [selectedIndex], and
/// `shell.goBranch` as [onSelected]. [onSelected] is also called for a tap on
/// the current destination, so the app can return it to its first page.
class BrewAdaptiveShell extends StatelessWidget {
  const BrewAdaptiveShell({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    required this.body,
    this.railLeading,
    this.railTrailing,
    this.compactBreakpoint = BrewBreakpoints.compact,
    this.expandedBreakpoint = BrewBreakpoints.medium,
    this.style,
  }) : assert(destinations.length >= 2 && destinations.length <= 5);

  final List<BrewNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final Widget body;

  /// Above the destinations of the rail and sidebar: the app mark, a compose
  /// button.
  final Widget? railLeading;

  /// Below them: settings, account.
  final Widget? railTrailing;

  /// Below this width the bottom bar is used.
  final double compactBreakpoint;

  /// From this width the rail becomes a sidebar.
  final double expandedBreakpoint;

  /// The navigation's colours. Defaults to the theme's.
  final BrewNavStyle? style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final style = this.style ?? BrewNavStyle.of(context);
      final items = [
        for (var i = 0; i < destinations.length; i++)
          BrewNavItem(
            id: '$i',
            label: destinations[i].label,
            icon: destinations[i].icon,
            selectedIcon: destinations[i].selectedIcon,
            badge: destinations[i].badge,
          ),
      ];
      void select(String id) => onSelected(int.parse(id));

      if (width < compactBreakpoint) {
        return Scaffold(
          body: body,
          bottomNavigationBar: BrewNavBar(
            items: items,
            selectedId: '$selectedIndex',
            onSelected: select,
            style: style,
          ),
        );
      }
      final side = width >= expandedBreakpoint
          ? BrewSidebar(
              sections: [BrewSidebarSection(items: items)],
              selectedId: '$selectedIndex',
              onSelected: select,
              // Centred at their own size, as on the rail, not stretched
              // across the sidebar.
              header: railLeading == null
                  ? null
                  : Center(heightFactor: 1, child: railLeading),
              footer: railTrailing == null
                  ? null
                  : Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Center(heightFactor: 1, child: railTrailing),
                    ),
              style: style,
            )
          : BrewNavRail(
              items: items,
              selectedId: '$selectedIndex',
              onSelected: select,
              leading: railLeading,
              trailing: railTrailing,
              style: style,
            );
      return Scaffold(
        body: Row(
          children: [
            side,
            VerticalDivider(width: 1, thickness: 1, color: style.divider),
            Expanded(child: body),
          ],
        ),
      );
    },
  );
}

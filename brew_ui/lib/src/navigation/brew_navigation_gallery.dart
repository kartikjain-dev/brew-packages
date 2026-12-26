import 'package:flutter/material.dart';

import '../theme/brew_theme.dart';
import '../tokens/brew_layout.dart';
import 'brew_breadcrumbs.dart';
import 'brew_nav_bar.dart';
import 'brew_nav_model.dart';
import 'brew_nav_style.dart';
import 'brew_page_directory.dart';
import 'brew_side_nav.dart';

/// The navigation components on one page, with sample pages: a living
/// reference, and what the accessibility tests check. Tapping an entry
/// selects it, so the moving indicator can be tried.
class BrewNavigationGallery extends StatefulWidget {
  const BrewNavigationGallery({super.key});

  /// The sample pages, also a worked example of a [BrewNavIndex].
  static final index = BrewNavIndex(
    groups: const [
      BrewNavGroup(id: 'today', label: 'Today'),
      BrewNavGroup(id: 'work', label: 'Work'),
      BrewNavGroup(id: 'you', label: 'You'),
    ],
    pages: const [
      BrewNavPage(
        id: 'home',
        label: 'Home',
        location: '/',
        groupId: 'today',
        icon: Icons.home_outlined,
        selectedIcon: Icons.home_rounded,
      ),
      BrewNavPage(
        id: 'mail',
        label: 'Mail',
        location: '/mail',
        groupId: 'work',
        icon: Icons.mail_outline_rounded,
        selectedIcon: Icons.mail_rounded,
        aliases: ['inbox', 'email'],
      ),
      BrewNavPage(
        id: 'board',
        label: 'Board',
        location: '/board',
        groupId: 'work',
        icon: Icons.view_kanban_outlined,
        selectedIcon: Icons.view_kanban_rounded,
      ),
      BrewNavPage(
        id: 'board.charts',
        label: 'Charts',
        location: '/board?view=charts',
        kind: BrewNavKind.view,
        parentId: 'board',
        icon: Icons.insights_rounded,
      ),
      BrewNavPage(
        id: 'trips',
        label: 'Trips',
        location: '/trips',
        groupId: 'you',
        icon: Icons.flight_takeoff_outlined,
        selectedIcon: Icons.flight_takeoff_rounded,
      ),
      BrewNavPage(
        id: 'settings',
        label: 'Settings',
        location: '/settings',
        groupId: 'you',
        icon: Icons.settings_outlined,
        selectedIcon: Icons.settings_rounded,
      ),
    ],
  );

  @override
  State<BrewNavigationGallery> createState() => _BrewNavigationGalleryState();
}

class _BrewNavigationGalleryState extends State<BrewNavigationGallery> {
  String _current = 'mail';
  bool _expanded = true;

  BrewNavIndex get _index => BrewNavigationGallery.index;

  List<BrewNavItem> get _items => [
    for (final p in _index.pages)
      if (p.kind == BrewNavKind.destination)
        BrewNavItem(
          id: p.id,
          label: p.label,
          icon: p.icon!,
          selectedIcon: p.selectedIcon,
          badge: p.id == 'mail' ? 3 : null,
        ),
  ];

  void _select(String id) => setState(() => _current = id);

  Widget _caption(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(
      BrewSpacing.lg,
      BrewSpacing.xl,
      BrewSpacing.lg,
      BrewSpacing.sm,
    ),
    child: Semantics(
      header: true,
      child: Text(text, style: context.brewType.titleSmall),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.brewColors;
    final page = _index.page(_current)!;
    final destination = _index.destinationOf(page);
    final trail = <BrewNavPage>[
      for (BrewNavPage? p = page; p != null; p = _index.parentOf(p)) p,
    ].reversed.toList();
    final items = _items;

    final sidebar = BrewSidebar(
      selectedId: destination.id,
      onSelected: _select,
      sections: [
        for (final group in _index.groups)
          BrewSidebarSection(
            label: group.id == 'today' ? null : group.label,
            items: [
              for (final item in items)
                if (_index.page(item.id)!.groupId == group.id) item,
            ],
          ),
      ],
      footer: Padding(
        padding: const EdgeInsets.all(BrewSpacing.sm),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: IconButton(
            tooltip: 'Collapse sidebar',
            onPressed: () => setState(() => _expanded = false),
            icon: const Icon(Icons.keyboard_double_arrow_left_rounded),
          ),
        ),
      ),
    );
    final rail = BrewNavRail(
      items: items,
      selectedId: destination.id,
      onSelected: _select,
      trailing: Padding(
        padding: const EdgeInsets.only(bottom: BrewSpacing.sm),
        child: IconButton(
          tooltip: 'Expand sidebar',
          onPressed: () => setState(() => _expanded = true),
          icon: const Icon(Icons.keyboard_double_arrow_right_rounded),
        ),
      ),
    );

    return ListView(
      children: [
        _caption(context, 'Page header'),
        BrewPageHeader(
          crumbs: [
            BrewCrumb(label: _index.groupOf(page)!.label),
            for (final p in trail)
              BrewCrumb(
                label: p.label,
                onTap: p.id == _current ? null : () => _select(p.id),
                options: p.kind == BrewNavKind.destination
                    ? [
                        for (final s in _index.siblingsOf(p))
                          BrewCrumbOption(
                            id: s.id,
                            label: s.label,
                            icon: s.icon,
                            selected: s.id == p.id,
                          ),
                      ]
                    : const [],
                onOption: _select,
              ),
          ],
          actions: [
            IconButton(
              tooltip: 'Open charts',
              onPressed: () => _select('board.charts'),
              icon: const Icon(Icons.insights_rounded),
            ),
          ],
        ),
        _caption(context, 'Bottom bar'),
        BrewNavBar(
          items: items.take(5).toList(),
          selectedId: destination.id,
          onSelected: _select,
        ),
        _caption(context, 'Sidebar and rail'),
        Container(
          height: 420,
          margin: const EdgeInsets.symmetric(horizontal: BrewSpacing.lg),
          decoration: BoxDecoration(
            border: Border.all(color: c.divider),
            borderRadius: context.brewShape.cardRadius,
          ),
          clipBehavior: Clip.antiAlias,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: BrewNavPanel(
              expanded: _expanded,
              rail: rail,
              sidebar: sidebar,
            ),
          ),
        ),
        _caption(context, 'Page directory'),
        SizedBox(
          height: 420,
          child: BrewPageDirectory(
            currentId: destination.id,
            onSelected: _select,
            search: (query) => [
              for (final hit in _index.search(query))
                BrewDirectoryEntry(
                  id: hit.page.id,
                  label: hit.page.label,
                  icon: hit.page.icon ?? Icons.article_outlined,
                  detail: hit.context,
                ),
            ],
            sections: [
              for (final group in _index.groups)
                BrewDirectorySection(
                  label: group.label,
                  entries: [
                    for (final p in _index.destinationsIn(group.id))
                      BrewDirectoryEntry(
                        id: p.id,
                        label: p.label,
                        icon: p.icon!,
                        selectedIcon: p.selectedIcon,
                      ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}

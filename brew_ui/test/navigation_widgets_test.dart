import 'dart:ui' show Tristate;

import 'package:brew_ui/brew_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

const _items = [
  BrewNavItem(id: 'home', label: 'Home', icon: Icons.home_outlined),
  BrewNavItem(id: 'tasks', label: 'Tasks', icon: Icons.check_circle_outline),
  BrewNavItem(id: 'board', label: 'Board', icon: Icons.view_kanban_outlined),
  BrewNavItem(id: 'agents', label: 'Agents', icon: Icons.smart_toy_outlined),
  BrewNavItem(id: 'spaces', label: 'Spaces', icon: Icons.apps_rounded),
];

/// Rebuilds with a new selection, the way an app does after a tap.
class _Host extends StatefulWidget {
  const _Host({required this.initial, required this.builder});

  final String? initial;
  final Widget Function(String? selected, ValueChanged<String?> select) builder;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late String? _selected = widget.initial;

  @override
  Widget build(BuildContext context) =>
      widget.builder(_selected, (id) => setState(() => _selected = id));
}

Widget _reduced(Widget child) => Builder(
  builder: (context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: true),
    child: child,
  ),
);

Widget _scaled(double scale, Widget child) => Builder(
  builder: (context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: child,
  ),
);

double _indicatorLeft(WidgetTester tester) =>
    tester.getTopLeft(find.byKey(brewNavIndicatorKey)).dx;

double _indicatorTop(WidgetTester tester) =>
    tester.getTopLeft(find.byKey(brewNavIndicatorKey)).dy;

void main() {
  group('BrewNavBar', () {
    Widget bar({
      String? selected = 'home',
      ValueChanged<String>? onSelected,
      VoidCallback? onLongPress,
    }) => Align(
      alignment: Alignment.bottomCenter,
      child: BrewNavBar(
        items: _items,
        selectedId: selected,
        onSelected: onSelected ?? (_) {},
        onLongPress: onLongPress,
        longPressHint: 'Edit the bar',
      ),
    );

    testWidgets('names every entry and reports taps, the current one too', (
      tester,
    ) async {
      final taps = <String>[];
      await pumpBrew(tester, bar(onSelected: taps.add));
      for (final item in _items) {
        expect(find.text(item.label), findsOneWidget);
      }
      await tester.tap(find.text('Board'));
      await tester.tap(find.text('Home'));
      expect(taps, ['board', 'home']);
    });

    testWidgets('marks only the selected entry for screen readers', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpBrew(tester, bar(selected: 'tasks'));
      expect(
        tester.getSemantics(find.bySemanticsLabel('Tasks')),
        isSemantics(
          label: 'Tasks',
          isButton: true,
          isSelected: true,
          hasSelectedState: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasFocusAction: true,
          hasTapAction: true,
        ),
      );
      expect(
        tester
            .getSemantics(find.bySemanticsLabel('Home'))
            .flagsCollection
            .isSelected,
        isNot(Tristate.isTrue),
      );
      handle.dispose();
    });

    testWidgets('marks nothing when the page is not on the bar', (
      tester,
    ) async {
      await pumpBrew(tester, bar(selected: 'somewhere-else'));
      final opacity = tester.widget<AnimatedOpacity>(
        find.descendant(
          of: find.byKey(brewNavIndicatorKey),
          matching: find.byType(AnimatedOpacity),
        ),
      );
      expect(opacity.opacity, 0);
    });

    testWidgets('the indicator slides, and a second tap redirects it', (
      tester,
    ) async {
      await pumpBrew(
        tester,
        _Host(
          initial: 'home',
          builder: (selected, select) =>
              bar(selected: selected, onSelected: select),
        ),
      );
      final start = _indicatorLeft(tester);
      await tester.tap(find.text('Spaces'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      final midway = _indicatorLeft(tester);
      expect(midway, greaterThan(start));

      // Redirect while it is still moving: it carries on from where it is.
      await tester.tap(find.text('Tasks'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(
        (_indicatorLeft(tester) - midway).abs(),
        lessThan(40),
        reason: 'no jump back to an end',
      );
      await tester.pumpAndSettle();
      final slot = 400 / _items.length;
      expect(_indicatorLeft(tester), closeTo(start + slot, 0.5));
    });

    testWidgets('reduced motion moves the indicator at once', (tester) async {
      await pumpBrew(
        tester,
        _reduced(
          _Host(
            initial: 'home',
            builder: (selected, select) =>
                bar(selected: selected, onSelected: select),
          ),
        ),
      );
      final start = _indicatorLeft(tester);
      await tester.tap(find.text('Spaces'));
      await tester.pump();
      expect(_indicatorLeft(tester), closeTo(start + 320, 0.5));
    });

    testWidgets('a long press on any entry edits the bar', (tester) async {
      var edits = 0;
      await pumpBrew(tester, bar(onLongPress: () => edits++));
      await tester.longPress(find.text('Board'));
      expect(edits, 1);
    });

    testWidgets('in right-to-left the marker is under the selected entry', (
      tester,
    ) async {
      await pumpBrew(
        tester,
        Directionality(
          textDirection: TextDirection.rtl,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: BrewNavBar(
              items: _items,
              selectedId: 'home',
              onSelected: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final marker = tester.getRect(find.byKey(brewNavIndicatorKey));
      final entry = tester.getRect(find.text('Home'));
      // The first entry is on the right, and the marker is with it.
      expect(entry.center.dx, greaterThan(300));
      expect((marker.center.dx - entry.center.dx).abs(), lessThan(1));
    });

    testWidgets('fits a 360 px phone at large text, with 48 px targets', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpBrew(tester, _scaled(2, bar()), size: const Size(360, 640));
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      // The label is capped, so the bar does not grow past a third of 2x.
      expect(tester.getSize(find.byType(BrewNavBar)).height, lessThan(80));
      handle.dispose();
    });
  });

  group('BrewNavRail', () {
    Widget rail({
      String? selected = 'home',
      ValueChanged<String>? onSelected,
    }) => Align(
      alignment: Alignment.centerLeft,
      child: BrewNavRail(
        items: _items,
        selectedId: selected,
        onSelected: onSelected ?? (_) {},
        trailing: const Padding(
          padding: EdgeInsets.all(8),
          child: Text('Account'),
        ),
      ),
    );

    testWidgets('shows a name under every icon', (tester) async {
      final taps = <String>[];
      await pumpBrew(
        tester,
        rail(onSelected: taps.add),
        size: const Size(800, 900),
      );
      for (final item in _items) {
        expect(find.text(item.label), findsOneWidget);
      }
      await tester.tap(find.text('Agents'));
      expect(taps, ['agents']);
      // With room to spare the trailing slot sits at the bottom.
      expect(tester.getBottomLeft(find.text('Account')).dy, closeTo(892, 1));
    });

    testWidgets('a tap on the selected entry reports where that entry is', (
      tester,
    ) async {
      final taps = <String>[];
      final again = <(String, Rect)>[];
      await pumpBrew(
        tester,
        Align(
          alignment: Alignment.centerLeft,
          child: BrewNavRail(
            items: _items,
            selectedId: 'agents',
            onSelected: taps.add,
            onReselected: (id, bounds) => again.add((id, bounds)),
          ),
        ),
        size: const Size(800, 900),
      );
      await tester.tap(find.text('Agents'));
      expect(taps, isEmpty);
      expect(again.single.$1, 'agents');
      // The bounds are the entry's own row, on screen.
      final label = tester.getRect(find.text('Agents'));
      expect(again.single.$2.contains(label.center), isTrue);
      expect(again.single.$2.width, BrewNavRail.defaultWidth);
      // One row, not the rest of the rail below it.
      expect(again.single.$2.height, lessThan(100));
      expect(
        again.single.$2.contains(tester.getCenter(find.text('Home'))),
        isFalse,
      );
      // Another entry is an ordinary pick.
      await tester.tap(find.text('Home'));
      expect(taps, ['home']);
      expect(again, hasLength(1));
    });

    testWidgets('without onReselected the selected entry is an ordinary tap', (
      tester,
    ) async {
      final taps = <String>[];
      await pumpBrew(
        tester,
        rail(selected: 'agents', onSelected: taps.add),
        size: const Size(800, 900),
      );
      await tester.tap(find.text('Agents'));
      expect(taps, ['agents']);
    });

    testWidgets('scrolls in a short window instead of clipping', (
      tester,
    ) async {
      await pumpBrew(tester, rail(), size: const Size(720, 200));
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Spaces'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spaces'));
      expect(tester.takeException(), isNull);
      expect(find.byType(Scrollbar), findsOneWidget);
    });

    testWidgets('grows by the screen inset beside it, so entries keep their '
        'width', (tester) async {
      await pumpBrew(
        tester,
        MediaQuery(
          data: const MediaQueryData(
            size: Size(900, 400),
            padding: EdgeInsets.only(left: 50),
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            child: BrewNavRail(
              items: _items,
              selectedId: 'home',
              onSelected: (_) {},
            ),
          ),
        ),
        size: const Size(900, 400),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byType(BrewNavRail)).width,
        BrewNavRail.defaultWidth + 50,
      );
      // Centred in the part that is clear of the inset.
      expect(
        tester.getRect(find.byKey(brewNavIndicatorKey)).center.dx,
        50 + BrewNavRail.defaultWidth / 2,
      );
      expect(tester.getRect(find.text('Home')).left, greaterThanOrEqualTo(50));
    });

    testWidgets('the indicator slides down to the new entry', (tester) async {
      await pumpBrew(
        tester,
        _Host(
          initial: 'home',
          builder: (selected, select) =>
              rail(selected: selected, onSelected: select),
        ),
        size: const Size(800, 900),
      );
      final start = _indicatorTop(tester);
      await tester.tap(find.text('Board'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(_indicatorTop(tester), greaterThan(start));
      await tester.pumpAndSettle();
      expect(
        _indicatorTop(tester),
        closeTo(tester.getTopLeft(find.text('Board')).dy - 36, 2),
      );
    });
  });

  group('BrewSidebar', () {
    const sections = [
      BrewSidebarSection(
        items: [BrewNavItem(id: 'home', label: 'Home', icon: Icons.home)],
      ),
      BrewSidebarSection(
        label: 'Personal',
        items: [
          BrewNavItem(id: 'mail', label: 'Mail', icon: Icons.mail, badge: 4),
          BrewNavItem(id: 'tasks', label: 'Tasks', icon: Icons.check),
          BrewNavItem(id: 'trips', label: 'Trips', icon: Icons.flight),
        ],
      ),
      BrewSidebarSection(
        label: 'Build',
        items: [
          BrewNavItem(id: 'board', label: 'Master Board', icon: Icons.apps),
          BrewNavItem(id: 'projects', label: 'Projects', icon: Icons.folder),
        ],
      ),
    ];

    Widget sidebar({String? selected = 'home', ValueChanged<String>? onTap}) =>
        Align(
          alignment: Alignment.centerLeft,
          child: BrewSidebar(
            sections: sections,
            selectedId: selected,
            onSelected: onTap ?? (_) {},
            header: const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Nook'),
            ),
          ),
        );

    testWidgets('lists every page under plain headings', (tester) async {
      final taps = <String>[];
      final handle = tester.ensureSemantics();
      await pumpBrew(
        tester,
        sidebar(onTap: taps.add),
        size: const Size(1200, 800),
      );
      expect(find.text('Personal'), findsOneWidget);
      expect(find.text('Build'), findsOneWidget);
      expect(find.text('PERSONAL'), findsNothing);
      await tester.tap(find.text('Master Board'));
      expect(taps, ['board']);
      expect(tester.getSemantics(find.bySemanticsLabel('Mail')).value, '4 new');
      expect(
        tester
            .getSemantics(find.bySemanticsLabel('Personal'))
            .flagsCollection
            .isHeader,
        isTrue,
      );
      handle.dispose();
    });

    testWidgets('the indicator sits on the selected row and follows it', (
      tester,
    ) async {
      await pumpBrew(
        tester,
        _Host(
          initial: 'home',
          builder: (selected, select) =>
              sidebar(selected: selected, onTap: select),
        ),
        size: const Size(1200, 800),
      );
      double rowTop(String label) => tester
          .getTopLeft(
            find.ancestor(of: find.text(label), matching: find.byType(InkWell)),
          )
          .dy;
      expect(_indicatorTop(tester), closeTo(rowTop('Home') + 2, 0.5));
      await tester.tap(find.text('Projects'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(_indicatorTop(tester), greaterThan(rowTop('Home') + 2));
      expect(_indicatorTop(tester), lessThan(rowTop('Projects') + 2));
      await tester.pumpAndSettle();
      expect(_indicatorTop(tester), closeTo(rowTop('Projects') + 2, 0.5));
    });

    testWidgets('a short window scrolls, and the selected row is in view', (
      tester,
    ) async {
      await pumpBrew(
        tester,
        sidebar(selected: 'projects'),
        size: const Size(1200, 220),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // In view and not under the header: it can be tapped where it is.
      expect(find.text('Projects').hitTestable(), findsOneWidget);
      final row = tester.getRect(find.text('Projects'));
      expect(row.top, greaterThan(tester.getRect(find.text('Nook')).bottom));
      expect(row.bottom, lessThanOrEqualTo(220));
      // The header stays put above the scrolling list.
      expect(tester.getTopLeft(find.text('Nook')).dy, 16);
    });

    testWidgets('a rebuild with the same rows leaves the scroll where it was', (
      tester,
    ) async {
      late StateSetter rebuild;
      var badge = 4;
      await pumpBrew(
        tester,
        StatefulBuilder(
          builder: (context, setState) {
            rebuild = setState;
            return Align(
              alignment: Alignment.centerLeft,
              child: BrewSidebar(
                // A new list each time, as an app building it inline does.
                sections: [
                  for (final section in sections)
                    BrewSidebarSection(
                      label: section.label,
                      items: [
                        for (final item in section.items)
                          BrewNavItem(
                            id: item.id,
                            label: item.label,
                            icon: item.icon,
                            badge: item.id == 'mail' ? badge : null,
                          ),
                      ],
                    ),
                ],
                selectedId: 'projects',
                onSelected: (_) {},
              ),
            );
          },
        ),
        size: const Size(1200, 220),
      );
      await tester.pumpAndSettle();
      final position = tester
          .state<ScrollableState>(
            find.descendant(
              of: find.byType(BrewSidebar),
              matching: find.byType(Scrollable),
            ),
          )
          .position;
      // It opened on the selected row, further down.
      expect(position.pixels, greaterThan(0));
      position.jumpTo(0);
      await tester.pump();
      rebuild(() => badge = 5);
      await tester.pumpAndSettle();
      expect(find.text('5'), findsOneWidget);
      expect(position.pixels, 0);
    });

    testWidgets('rows are 48 px tall on touch and compact with a mouse', (
      tester,
    ) async {
      Future<double> rowHeight(TargetPlatform platform) async {
        debugDefaultTargetPlatformOverride = platform;
        await pumpBrew(tester, sidebar(), size: const Size(1200, 800));
        await tester.pumpAndSettle();
        final height = tester
            .getSize(
              find.ancestor(
                of: find.text('Tasks'),
                matching: find.byType(InkWell),
              ),
            )
            .height;
        debugDefaultTargetPlatformOverride = null;
        return height;
      }

      expect(await rowHeight(TargetPlatform.android), 48);
      expect(await rowHeight(TargetPlatform.macOS), 36);
    });

    testWidgets('sets off a section that has no heading with a rule', (
      tester,
    ) async {
      await pumpBrew(
        tester,
        Align(
          alignment: Alignment.centerLeft,
          child: BrewSidebar(
            sections: [
              BrewSidebarSection(items: [_items.first]),
              BrewSidebarSection(label: 'Personal', items: [_items[1]]),
              BrewSidebarSection(items: [_items[2]]),
            ],
            selectedId: _items[2].id,
            onSelected: (_) {},
          ),
        ),
        size: const Size(1200, 800),
      );
      await tester.pumpAndSettle();
      // One rule: before the third section, not before the first.
      final rule = find.descendant(
        of: find.byType(BrewSidebar),
        matching: find.byType(Divider),
      );
      expect(rule, findsOneWidget);
      final above = tester.getRect(find.text(_items[1].label));
      final below = tester.getRect(find.text(_items[2].label));
      final at = tester.getCenter(rule).dy;
      expect(at, greaterThan(above.bottom));
      expect(at, lessThan(below.top));
      // The marker still lands on the selected row, below the rule.
      final marker = tester.getRect(
        find.descendant(
          of: find.byType(BrewSidebar),
          matching: find.byKey(brewNavIndicatorKey),
        ),
      );
      expect(marker.contains(below.center), isTrue);
    });
  });

  group('BrewNavPanel', () {
    Widget panel(bool expanded) => Align(
      alignment: Alignment.centerLeft,
      child: BrewNavPanel(
        expanded: expanded,
        rail: BrewNavRail(
          items: _items,
          selectedId: 'home',
          onSelected: (_) {},
        ),
        sidebar: BrewSidebar(
          sections: const [BrewSidebarSection(items: _items)],
          selectedId: 'home',
          onSelected: (_) {},
        ),
      ),
    );

    testWidgets('springs between the rail and the sidebar', (tester) async {
      await pumpBrew(
        tester,
        _Host(
          initial: 'open',
          builder: (state, set) => Row(
            children: [
              panel(state == 'open'),
              TextButton(
                onPressed: () => set(state == 'open' ? 'closed' : 'open'),
                child: const Text('toggle'),
              ),
            ],
          ),
        ),
        size: const Size(1200, 800),
      );
      double width() => tester.getSize(find.byType(BrewNavPanel)).width;
      expect(width(), BrewSidebar.defaultWidth);
      expect(find.byType(BrewNavRail), findsNothing);

      await tester.tap(find.text('toggle'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final closing = width();
      expect(closing, lessThan(BrewSidebar.defaultWidth));
      expect(closing, greaterThan(BrewNavRail.defaultWidth));

      // Toggle back mid-way: it turns around from where it is.
      await tester.tap(find.text('toggle'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect((width() - closing).abs(), lessThan(30));
      await tester.pumpAndSettle();
      expect(width(), BrewSidebar.defaultWidth);

      await tester.tap(find.text('toggle'));
      await tester.pumpAndSettle();
      expect(width(), BrewNavRail.defaultWidth);
      expect(find.byType(BrewSidebar), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('each layer keeps its state through a collapse and back', (
      tester,
    ) async {
      const size = Size(1200, 700);
      await pumpBrew(tester, panel(true), size: size);
      await tester.pumpAndSettle();
      final sidebar = tester.state(find.byType(BrewSidebar));
      await pumpBrew(tester, panel(false), size: size);
      await tester.pump();
      final rail = tester.state(find.byType(BrewNavRail));
      expect(tester.state(find.byType(BrewSidebar)), same(sidebar));
      await tester.pumpAndSettle();
      // The rail that came in is the one that stays: what took focus in it
      // while it moved still has it.
      expect(tester.state(find.byType(BrewNavRail)), same(rail));
      await pumpBrew(tester, panel(true), size: size);
      await tester.pump();
      expect(tester.state(find.byType(BrewNavRail)), same(rail));
      await tester.pumpAndSettle();
      expect(find.byType(BrewNavRail), findsNothing);
    });

    testWidgets('reduced motion switches at once', (tester) async {
      await pumpBrew(
        tester,
        _reduced(
          _Host(
            initial: 'open',
            builder: (state, set) => Row(
              children: [
                panel(state == 'open'),
                TextButton(
                  onPressed: () => set('closed'),
                  child: const Text('toggle'),
                ),
              ],
            ),
          ),
        ),
        size: const Size(1200, 800),
      );
      await tester.tap(find.text('toggle'));
      await tester.pump();
      expect(
        tester.getSize(find.byType(BrewNavPanel)).width,
        BrewNavRail.defaultWidth,
      );
    });

    testWidgets('builds the layer coming in as soon as it starts to move', (
      tester,
    ) async {
      await pumpBrew(
        tester,
        _Host(
          initial: 'open',
          builder: (state, set) => Row(
            children: [
              panel(state == 'open'),
              TextButton(
                onPressed: () => set(state == 'open' ? 'closed' : 'open'),
                child: const Text('toggle'),
              ),
            ],
          ),
        ),
        size: const Size(1200, 800),
      );
      await tester.tap(find.text('toggle'));
      await tester.pump();
      // An app can hand keyboard focus to a control in the rail at once.
      expect(find.byType(BrewNavRail), findsOneWidget);
      expect(find.byType(BrewSidebar), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(BrewSidebar), findsNothing);
    });
  });

  group('BrewBreadcrumbs', () {
    testWidgets('only the last crumb is the heading; parents are links', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      var wentToBoard = 0;
      await pumpBrew(
        tester,
        BrewPageHeader(
          crumbs: [
            const BrewCrumb(label: 'Build'),
            BrewCrumb(label: 'Master Board', onTap: () => wentToBoard++),
            const BrewCrumb(label: 'Board charts'),
          ],
        ),
        size: const Size(900, 200),
      );
      expect(
        tester
            .getSemantics(find.bySemanticsLabel('Board charts'))
            .flagsCollection
            .isHeader,
        isTrue,
      );
      expect(
        tester
            .getSemantics(find.bySemanticsLabel('Build'))
            .flagsCollection
            .isHeader,
        isFalse,
      );
      await tester.tap(find.text('Master Board'));
      expect(wentToBoard, 1);
      handle.dispose();
    });

    testWidgets('a crumb with siblings opens a menu of them', (tester) async {
      String? picked;
      await pumpBrew(
        tester,
        BrewPageHeader(
          crumbs: [
            const BrewCrumb(label: 'Personal'),
            BrewCrumb(
              label: 'Mail',
              options: const [
                BrewCrumbOption(id: 'mail', label: 'Mail', selected: true),
                BrewCrumbOption(id: 'tasks', label: 'Tasks'),
                BrewCrumbOption(id: 'trips', label: 'Trips'),
              ],
              onOption: (id) => picked = id,
            ),
          ],
        ),
        size: const Size(900, 400),
      );
      expect(find.text('Tasks'), findsNothing);
      await tester.tap(find.text('Mail'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      await tester.tap(find.text('Trips'));
      await tester.pumpAndSettle();
      expect(picked, 'trips');
      expect(find.text('Tasks'), findsNothing);
    });

    testWidgets('the current page is the heading even when it opens a menu', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpBrew(
        tester,
        BrewPageHeader(
          crumbs: [
            BrewCrumb(label: 'Settings', onTap: () {}),
            BrewCrumb(
              label: 'Mail',
              options: const [
                BrewCrumbOption(id: 'look', label: 'Appearance'),
                BrewCrumbOption(id: 'mail', label: 'Mail', selected: true),
              ],
              onOption: (_) {},
            ),
          ],
        ),
        size: const Size(900, 200),
      );
      final node = tester.getSemantics(find.bySemanticsLabel('Mail'));
      expect(node.flagsCollection.isHeader, isTrue);
      expect(node.flagsCollection.isButton, isTrue);
      handle.dispose();
    });

    testWidgets(
      'Escape closes a crumb\'s menu and focus returns to the crumb',
      (tester) async {
        await pumpBrew(
          tester,
          BrewPageHeader(
            crumbs: [
              BrewCrumb(label: 'Settings', onTap: () {}),
              BrewCrumb(
                label: 'Mail',
                options: const [
                  BrewCrumbOption(id: 'look', label: 'Appearance'),
                  BrewCrumbOption(id: 'mail', label: 'Mail', selected: true),
                ],
                onOption: (_) {},
              ),
            ],
          ),
          size: const Size(900, 200),
        );
        // Tab to the second crumb, open its menu from the keyboard.
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final crumb = FocusManager.instance.primaryFocus;
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(find.text('Appearance'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.text('Appearance'), findsNothing);
        expect(FocusManager.instance.primaryFocus, same(crumb));
      },
    );

    testWidgets('at its tightest it still shows the first step and the page', (
      tester,
    ) async {
      await pumpBrew(
        tester,
        Align(
          alignment: Alignment.topLeft,
          child: BrewBreadcrumbs(
            maxVisible: 2,
            crumbs: [
              BrewCrumb(label: 'Trips', onTap: () {}),
              BrewCrumb(label: 'Lisbon', onTap: () {}),
              const BrewCrumb(label: 'Import'),
            ],
          ),
        ),
        size: const Size(900, 200),
      );
      expect(find.text('Trips'), findsOneWidget);
      expect(find.text('Import'), findsOneWidget);
      expect(find.text('Lisbon'), findsNothing);
      // The step between them is in the fold.
      await tester.tap(find.text('…'));
      await tester.pumpAndSettle();
      expect(find.text('Lisbon'), findsOneWidget);
    });

    testWidgets('a long trail folds its middle, and a narrow one fits', (
      tester,
    ) async {
      String? went;
      await pumpBrew(
        tester,
        BrewPageHeader(
          maxVisibleCrumbs: 3,
          crumbs: [
            const BrewCrumb(label: 'Personal'),
            BrewCrumb(label: 'Trips', onTap: () => went = 'trips'),
            BrewCrumb(label: 'Lisbon in May', onTap: () => went = 'trip'),
            const BrewCrumb(label: 'Import a booking confirmation'),
          ],
        ),
        size: const Size(320, 300),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Trips'), findsNothing);
      expect(find.text('Import a booking confirmation'), findsOneWidget);
      await tester.tap(find.text('…'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trips'));
      await tester.pumpAndSettle();
      expect(went, 'trips');
    });
    testWidgets('a narrow header folds parents before it cuts the page\'s '
        'name', (tester) async {
      String? went;
      Widget header(double width) => Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: width,
          child: BrewBreadcrumbs(
            crumbs: [
              BrewCrumb(label: 'Trips', onTap: () => went = 'trips'),
              BrewCrumb(label: 'Trip details', onTap: () => went = 'trip'),
              const BrewCrumb(label: 'Import itinerary'),
            ],
          ),
        ),
      );
      bool cut(String label) {
        final text = tester.renderObject<RenderParagraph>(find.text(label));
        return text.didExceedMaxLines ||
            text.getMaxIntrinsicWidth(double.infinity) > text.size.width + 0.5;
      }

      // From a wide header to a very narrow one, the trail goes through
      // these forms in this order, and never back.
      const whole = 0, middleFolded = 1, parentsFolded = 2, alone = 3;
      final seen = <int>{};
      var last = whole;
      for (var width = 900.0; width >= 60; width -= 10) {
        await pumpBrew(tester, header(width), size: const Size(1000, 200));
        expect(tester.takeException(), isNull, reason: 'at $width');
        final form = find.text('Trip details').evaluate().isNotEmpty
            ? whole
            : find.text('Trips').evaluate().isNotEmpty
            ? middleFolded
            : find.text('…').evaluate().isNotEmpty
            ? parentsFolded
            : alone;
        expect(form, greaterThanOrEqualTo(last), reason: 'at $width');
        // While a parent is still on show, the page's name is whole: a
        // parent gives way first.
        if (form < parentsFolded) {
          expect(cut('Import itinerary'), isFalse, reason: 'at $width');
        }
        seen.add(form);
        last = form;
      }
      expect(seen, {whole, middleFolded, parentsFolded, alone});

      // A folded step is one tap away, the first one included.
      final narrowest = <int, double>{};
      for (var width = 900.0; width >= 60; width -= 10) {
        await pumpBrew(tester, header(width), size: const Size(1000, 200));
        if (find.text('Trip details').evaluate().isEmpty &&
            find.text('Trips').evaluate().isNotEmpty) {
          narrowest.putIfAbsent(middleFolded, () => width);
        } else if (find.text('Trips').evaluate().isEmpty &&
            find.text('…').evaluate().isNotEmpty) {
          narrowest.putIfAbsent(parentsFolded, () => width);
        }
      }
      await pumpBrew(
        tester,
        header(narrowest[middleFolded]!),
        size: const Size(1000, 200),
      );
      await tester.tap(find.text('…'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trip details'));
      await tester.pumpAndSettle();
      expect(went, 'trip');
      await pumpBrew(
        tester,
        header(narrowest[parentsFolded]!),
        size: const Size(1000, 200),
      );
      await tester.tap(find.text('…'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trips'));
      await tester.pumpAndSettle();
      expect(went, 'trips');
      expect(tester.takeException(), isNull);
    });

    testWidgets('a folded step still offers its sibling pages', (tester) async {
      String? picked;
      Widget header(double width) => Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: width,
          child: BrewBreadcrumbs(
            crumbs: [
              BrewCrumb(
                label: 'Personal',
                options: const [
                  BrewCrumbOption(id: 'mail', label: 'Mail', selected: true),
                  BrewCrumbOption(id: 'tasks', label: 'Tasks'),
                  BrewCrumbOption(id: 'trips', label: 'Trips'),
                ],
                onOption: (id) => picked = id,
              ),
              const BrewCrumb(label: 'Import a booking confirmation'),
            ],
          ),
        ),
      );
      double? folded;
      for (var width = 700.0; width >= 120 && folded == null; width -= 10) {
        await pumpBrew(tester, header(width), size: const Size(1000, 400));
        if (find.text('Personal').evaluate().isEmpty &&
            find.text('…').evaluate().isNotEmpty) {
          folded = width;
        }
      }
      expect(folded, isNotNull, reason: 'the parent folds at some width');
      await tester.tap(find.text('…'));
      await tester.pumpAndSettle();
      // The step is there, and it opens the same pages it did on the trail.
      await tester.tap(find.text('Personal'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      await tester.tap(find.text('Trips'));
      await tester.pumpAndSettle();
      expect(picked, 'trips');
      expect(find.text('Tasks'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a parent shorter than the fold is not folded: it would cost '
        'the name room', (tester) async {
      Widget header(double width) => Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: width,
          child: BrewBreadcrumbs(
            crumbs: [
              BrewCrumb(label: 'CI', onTap: () {}),
              const BrewCrumb(label: 'Import a booking confirmation'),
            ],
          ),
        ),
      );
      for (var width = 700.0; width >= 60; width -= 5) {
        await pumpBrew(tester, header(width), size: const Size(1000, 200));
        expect(tester.takeException(), isNull, reason: 'at $width');
        expect(find.text('…'), findsNothing, reason: 'at $width');
      }
      await pumpBrew(tester, header(260), size: const Size(1000, 200));
      expect(find.text('CI'), findsOneWidget);
    });

    testWidgets('one folded step is named in the singular', (tester) async {
      final handle = tester.ensureSemantics();
      Widget header(List<BrewCrumb> crumbs) => Align(
        alignment: Alignment.topLeft,
        child: SizedBox(width: 230, child: BrewBreadcrumbs(crumbs: crumbs)),
      );
      await pumpBrew(
        tester,
        header([
          BrewCrumb(label: 'Personal', onTap: () {}),
          const BrewCrumb(label: 'Import a booking confirmation'),
        ]),
        size: const Size(1000, 200),
      );
      expect(find.bySemanticsLabel('Show 1 hidden level'), findsOneWidget);
      await pumpBrew(
        tester,
        header([
          BrewCrumb(label: 'Personal', onTap: () {}),
          BrewCrumb(label: 'Trips', onTap: () {}),
          const BrewCrumb(label: 'Import a booking confirmation'),
        ]),
        size: const Size(1000, 200),
      );
      expect(find.bySemanticsLabel('Show 2 hidden levels'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('names are measured in the style they are painted in', (
      tester,
    ) async {
      // What the text inherits counts: word spacing here, a font family or
      // the system's bold text elsewhere.
      await pumpBrew(
        tester,
        DefaultTextStyle.merge(
          style: const TextStyle(wordSpacing: 40),
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 900,
              child: BrewBreadcrumbs(
                crumbs: [
                  BrewCrumb(label: 'Trips', onTap: () {}),
                  const BrewCrumb(label: 'Import itinerary'),
                ],
              ),
            ),
          ),
        ),
        size: const Size(1000, 200),
      );
      for (final label in ['Trips', 'Import itinerary']) {
        final text = tester.renderObject<RenderParagraph>(find.text(label));
        expect(text.didExceedMaxLines, isFalse, reason: label);
        expect(
          text.getMaxIntrinsicWidth(double.infinity),
          lessThanOrEqualTo(text.size.width + 0.5),
          reason: label,
        );
      }
    });
  });

  group('BrewCommandPalette', () {
    final ran = <String>[];
    List<BrewCommand> commands() => [
      BrewCommand(
        id: 'mail',
        label: 'Mail',
        group: 'Go to',
        icon: Icons.mail_outline,
        detail: 'Personal',
        keywords: const ['gmail', 'inbox'],
        shortcut: 'Ctrl+I',
        onRun: () => ran.add('mail'),
      ),
      BrewCommand(
        id: 'board',
        label: 'Master Board',
        group: 'Go to',
        icon: Icons.apps,
        detail: 'Build',
        current: true,
        onRun: () => ran.add('board'),
      ),
      BrewCommand(
        id: 'charts',
        label: 'Board charts',
        group: 'Views',
        icon: Icons.insights,
        detail: 'Build · Master Board',
        onRun: () => ran.add('charts'),
      ),
      BrewCommand(
        id: 'sync',
        label: 'Sync now',
        group: 'Actions',
        icon: Icons.sync,
        onRun: () => ran.add('sync'),
      ),
    ];

    Future<void> open(
      WidgetTester tester, {
      List<String> recent = const [],
      BrewCommand? Function(String)? fallback,
      void Function(String?)? onClosed,
    }) async {
      ran.clear();
      await pumpBrew(
        tester,
        Builder(
          builder: (context) => Center(
            child: TextButton(
              autofocus: true,
              onPressed: () async {
                final id = await BrewCommandPalette.show(
                  context,
                  commands: commands(),
                  recentIds: recent,
                  fallback: fallback,
                );
                onClosed?.call(id);
              },
              child: const Text('open'),
            ),
          ),
        ),
        size: const Size(900, 700),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('lists groups, with recent commands first', (tester) async {
      await open(tester, recent: ['sync', 'gone']);
      expect(find.text('Recent'), findsOneWidget);
      expect(find.text('Go to'), findsOneWidget);
      expect(find.text('Views'), findsOneWidget);
      expect(
        find.text('Actions'),
        findsNothing,
        reason: 'its only command is recent',
      );
      final sync = tester.getTopLeft(find.text('Sync now')).dy;
      expect(sync, lessThan(tester.getTopLeft(find.text('Mail')).dy));
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    });

    testWidgets('another word for a page finds it, and Enter opens it', (
      tester,
    ) async {
      String? closedWith;
      await open(tester, onClosed: (id) => closedWith = id);
      await tester.enterText(find.byType(TextField), 'gmail');
      await tester.pump();
      expect(find.text('Mail'), findsOneWidget);
      expect(find.text('Master Board'), findsNothing);
      expect(find.text('Personal'), findsOneWidget, reason: 'says where it is');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(closedWith, 'mail');
      expect(ran, ['mail']);
      expect(find.byType(BrewCommandPalette), findsNothing);
    });

    testWidgets('arrows move the selection and it stays in range', (
      tester,
    ) async {
      String? closedWith;
      await open(tester, onClosed: (id) => closedWith = id);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(closedWith, 'sync');
      expect(ran, ['sync']);
    });

    testWidgets('Escape closes it, runs nothing and returns focus', (
      tester,
    ) async {
      String? closedWith = 'unset';
      await open(tester, onClosed: (id) => closedWith = id);
      await tester.enterText(find.byType(TextField), 'board');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(BrewCommandPalette), findsNothing);
      expect(closedWith, isNull);
      expect(ran, isEmpty);
      final button = tester.widget<TextButton>(find.byType(TextButton));
      expect(
        Focus.of(tester.element(find.text('open'))).hasPrimaryFocus,
        isTrue,
        reason: '${button.runtimeType} should have focus again',
      );
    });

    testWidgets('no match offers the fallback, or says so plainly', (
      tester,
    ) async {
      await open(
        tester,
        fallback: (query) => BrewCommand(
          id: 'search',
          label: 'Search everything for “$query”',
          group: 'Search',
          icon: Icons.search,
          onRun: () => ran.add('search:$query'),
        ),
      );
      await tester.enterText(find.byType(TextField), 'zebra');
      await tester.pump();
      expect(find.text('Search everything for “zebra”'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(ran, ['search:zebra']);

      await open(tester);
      await tester.enterText(find.byType(TextField), 'zebra');
      await tester.pump();
      expect(find.text('Nothing matches “zebra”.'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(find.byType(BrewCommandPalette), findsOneWidget);
    });

    testWidgets('a tap runs the command once, after the palette has closed', (
      tester,
    ) async {
      await open(tester, onClosed: (id) => ran.add('closed $id'));
      await tester.tap(find.text('Board charts'));
      await tester.pumpAndSettle();
      expect(ran, ['closed charts', 'charts']);
    });

    testWidgets('Enter on a button reached with Tab presses that button', (
      tester,
    ) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), 'mail');
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      // Clear was pressed: nothing ran and the palette is still open.
      expect(ran, isEmpty);
      expect(find.byType(BrewCommandPalette), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
    });

    testWidgets('with no commands it says so', (tester) async {
      await pumpBrew(
        tester,
        const BrewCommandPalette(commands: []),
        size: const Size(900, 700),
      );
      expect(find.text('No commands.'), findsOneWidget);
    });

    test('ranking keeps a page ahead of pages that only mention it', () {
      final found = rankBrewCommands(commands(), 'board');
      expect([for (final c in found) c.id], ['board', 'charts']);
      expect(rankBrewCommands(commands(), 'ctrl+i').single.id, 'mail');
      expect(rankBrewCommands(commands(), 'board mail'), isEmpty);
    });

    test('ranking puts a command named like the query before a keyword', () {
      const inbox = BrewCommand(
        id: 'inbox',
        label: 'Inbox',
        group: 'Personal',
        icon: Icons.inbox,
        keywords: ['mail', 'email'],
      );
      const mail = BrewCommand(
        id: 'settings.mail',
        label: 'Mail',
        group: 'Settings',
        icon: Icons.mail,
      );
      const rules = BrewCommand(
        id: 'rules',
        label: 'Mailbox rules',
        group: 'Settings',
        icon: Icons.rule,
      );
      List<String> ids(String q) => [
        for (final c in rankBrewCommands(const [rules, inbox, mail], q)) c.id,
      ];
      expect(ids('mail'), ['settings.mail', 'inbox', 'rules']);
      expect(ids('email'), ['inbox']);
    });
  });

  group('BrewPageDirectory', () {
    List<BrewDirectorySection> sections() => [
      const BrewDirectorySection(
        entries: [
          BrewDirectoryEntry(id: 'home', label: 'Home', icon: Icons.home),
        ],
      ),
      BrewDirectorySection(
        label: 'Personal',
        entries: [
          for (final (id, label) in [
            ('mail', 'Mail'),
            ('tasks', 'Tasks'),
            ('deliveries', 'Deliveries'),
            ('health', 'Health'),
            ('trips', 'Trips'),
            ('deals', 'Deals'),
          ])
            BrewDirectoryEntry(
              id: id,
              label: label,
              icon: Icons.circle_outlined,
              pinnable: true,
            ),
        ],
      ),
      BrewDirectorySection(
        label: 'Tools',
        entries: [
          for (final (id, label) in [
            ('toolbox', 'Toolbox'),
            ('helpers', 'Helpers'),
            ('ecosystem', 'Ecosystem'),
            ('settings', 'Settings'),
          ])
            BrewDirectoryEntry(
              id: id,
              label: label,
              icon: Icons.circle_outlined,
            ),
        ],
      ),
    ];

    testWidgets('opens on the current page and opens what is tapped', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      String? opened;
      await pumpBrew(
        tester,
        BrewPageDirectory(
          sections: sections(),
          currentId: 'settings',
          onSelected: (id) => opened = id,
        ),
        size: const Size(390, 420),
      );
      await tester.pumpAndSettle();
      final row = tester.getRect(find.text('Settings'));
      expect(row.top, greaterThan(0));
      expect(row.bottom, lessThan(420));
      expect(
        tester
            .getSemantics(find.bySemanticsLabel('Settings'))
            .flagsCollection
            .isSelected,
        Tristate.isTrue,
      );
      await tester.tap(find.text('Ecosystem'));
      expect(opened, 'ecosystem');
      handle.dispose();
    });

    testWidgets('typing searches with the app\'s own lookup', (tester) async {
      String? opened;
      String? everywhere;
      await pumpBrew(
        tester,
        BrewPageDirectory(
          sections: sections(),
          onSelected: (id) => opened = id,
          onSearchEverywhere: (q) => everywhere = q,
          search: (query) => query == 'gmail'
              ? const [
                  BrewDirectoryEntry(
                    id: 'mail',
                    label: 'Mail',
                    icon: Icons.mail,
                    detail: 'Personal',
                  ),
                ]
              : const [],
        ),
        size: const Size(390, 700),
      );
      await tester.enterText(find.byType(TextField), 'gmail');
      await tester.pump();
      expect(find.text('Mail'), findsOneWidget);
      expect(find.text('Personal'), findsOneWidget);
      expect(find.text('Toolbox'), findsNothing);
      await tester.tap(find.text('Mail'));
      expect(opened, 'mail');

      await tester.enterText(find.byType(TextField), 'zebra');
      await tester.pump();
      expect(find.text('No page matches “zebra”.'), findsOneWidget);
      await tester.tap(find.text('Search everything for “zebra”'));
      expect(everywhere, 'zebra');
    });

    testWidgets('editing the bar pins and unpins, up to the limit', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final opened = <String>[];
      await pumpBrew(
        tester,
        _Host(
          initial: 'tasks,trips',
          builder: (state, set) {
            final pins = state!.split(',').where((s) => s.isNotEmpty).toSet();
            return BrewPageDirectory(
              sections: sections(),
              onSelected: opened.add,
              editing: true,
              pinnedIds: pins,
              maxPins: 3,
              onTogglePin: (id) {
                final next = {...pins};
                next.contains(id) ? next.remove(id) : next.add(id);
                set(next.join(','));
              },
            );
          },
        ),
        size: const Size(390, 900),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Tasks')).value,
        'On the bar',
      );
      await tester.tap(find.text('Mail'));
      await tester.pump();
      expect(opened, isEmpty, reason: 'a tap edits the bar while editing');
      expect(
        tester.getSemantics(find.bySemanticsLabel('Mail')).value,
        'On the bar',
      );
      // Three pins: the bar is full, so another page cannot be added...
      await tester.tap(find.text('Deals'));
      await tester.pump();
      expect(
        tester.getSemantics(find.bySemanticsLabel('Deals')).value,
        'Not on the bar',
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Deals')).hint,
        'The bar is full',
      );
      // ...until one is taken off.
      await tester.tap(find.text('Trips'));
      await tester.pump();
      await tester.tap(find.text('Deals'));
      await tester.pump();
      expect(
        tester.getSemantics(find.bySemanticsLabel('Deals')).value,
        'On the bar',
      );
      // A page that cannot be pinned does nothing.
      await tester.tap(find.text('Settings'));
      expect(opened, isEmpty);
      handle.dispose();
    });

    testWidgets(
      'shows its header above the field and its actions after the pages',
      (tester) async {
        String? acted;
        await pumpBrew(
          tester,
          BrewPageDirectory(
            sections: sections(),
            onSelected: (_) {},
            header: const Text('Spaces'),
            actions: const [
              BrewDirectoryEntry(
                id: 'signout',
                label: 'Sign out',
                icon: Icons.logout,
              ),
            ],
            onAction: (id) => acted = id,
          ),
          size: const Size(390, 900),
        );
        await tester.pumpAndSettle();
        final field = tester.getRect(find.byType(TextField));
        expect(
          tester.getRect(find.text('Spaces')).bottom,
          lessThanOrEqualTo(field.top),
        );
        expect(
          tester.getRect(find.text('Sign out')).top,
          greaterThan(tester.getRect(find.text('Settings')).bottom),
        );
        await tester.ensureVisible(find.text('Sign out'));
        await tester.tap(find.text('Sign out'));
        expect(acted, 'signout');
        // Typing shows what was found, and nothing else.
        await tester.enterText(find.byType(TextField), 'tool');
        await tester.pumpAndSettle();
        expect(find.text('Sign out'), findsNothing);
        expect(find.text('Spaces'), findsOneWidget);
      },
    );

    testWidgets('leaves the actions out while the bar is edited', (
      tester,
    ) async {
      await pumpBrew(
        tester,
        BrewPageDirectory(
          sections: sections(),
          onSelected: (_) {},
          editing: true,
          pinnedIds: const {'mail'},
          maxPins: 3,
          onTogglePin: (_) {},
          actions: const [
            BrewDirectoryEntry(
              id: 'signout',
              label: 'Sign out',
              icon: Icons.logout,
            ),
          ],
        ),
        size: const Size(390, 900),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sign out'), findsNothing);
    });

    testWidgets('the field keeps its focus when the keyboard makes the window '
        'short', (tester) async {
      await pumpBrew(
        tester,
        BrewPageDirectory(
          sections: sections(),
          onSelected: (_) {},
          header: const Text('Spaces'),
        ),
        size: const Size(390, 700),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextField));
      await tester.pump();
      final field = tester.state<EditableTextState>(find.byType(EditableText));
      expect(field.widget.focusNode.hasFocus, isTrue);
      // The keyboard takes most of the height.
      tester.view.physicalSize = const Size(390, 260);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester.state<EditableTextState>(find.byType(EditableText)),
        same(field),
      );
      expect(field.widget.focusNode.hasFocus, isTrue);
      await tester.enterText(find.byType(TextField), 'tool');
      await tester.pumpAndSettle();
      expect(find.text('Toolbox'), findsOneWidget);
      expect(find.text('Mail'), findsNothing);
    });

    testWidgets('what was typed survives the window changing shape', (
      tester,
    ) async {
      await pumpBrew(
        tester,
        BrewPageDirectory(sections: sections(), onSelected: (_) {}),
        size: const Size(390, 700),
      );
      await tester.enterText(find.byType(TextField), 'tool');
      await tester.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      // Short enough to scroll as one, with nobody typing.
      tester.view.physicalSize = const Size(390, 200);
      await tester.pumpAndSettle();
      expect(find.byType(SingleChildScrollView), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'tool',
      );
      expect(find.text('Toolbox'), findsOneWidget);
    });

    testWidgets('a page listed in two sections is fine as the current one', (
      tester,
    ) async {
      await pumpBrew(
        tester,
        BrewPageDirectory(
          sections: [
            const BrewDirectorySection(
              label: 'On the bar',
              entries: [
                BrewDirectoryEntry(id: 'mail', label: 'Mail', icon: Icons.mail),
              ],
            ),
            ...sections(),
          ],
          currentId: 'mail',
          onSelected: (_) {},
        ),
        size: const Size(390, 900),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Mail'), findsNWidgets(2));
    });

    testWidgets('a pin stored for a page that is not listed takes no place', (
      tester,
    ) async {
      final toggled = <String>[];
      await pumpBrew(
        tester,
        BrewPageDirectory(
          sections: sections(),
          onSelected: (_) {},
          editing: true,
          // Two of the three are for pages that have been switched off.
          pinnedIds: const {'mail', 'retired', 'also-retired'},
          maxPins: 3,
          onTogglePin: toggled.add,
        ),
        size: const Size(390, 900),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tasks'));
      expect(toggled, ['tasks']);
    });

    testWidgets('pages inside a page show under it when asked, and for the '
        'one the person is on', (tester) async {
      final opened = <String>[];
      Widget directory(String current) => BrewPageDirectory(
        key: ValueKey(current),
        sections: const [
          BrewDirectorySection(
            label: 'Build',
            entries: [
              BrewDirectoryEntry(
                id: 'board',
                label: 'Master Board',
                icon: Icons.apps,
                pinnable: true,
                children: [
                  BrewDirectoryEntry(
                    id: 'board.charts',
                    label: 'Charts',
                    icon: Icons.insights,
                  ),
                ],
              ),
              BrewDirectoryEntry(
                id: 'projects',
                label: 'Projects',
                icon: Icons.folder,
              ),
            ],
          ),
        ],
        currentId: current,
        onSelected: opened.add,
      );
      await pumpBrew(tester, directory('projects'), size: const Size(390, 700));
      await tester.pumpAndSettle();
      expect(find.text('Charts'), findsNothing);
      // Only a page with pages inside has the control.
      expect(find.byTooltip('Show the pages in Projects'), findsNothing);
      await tester.tap(find.byTooltip('Show the pages in Master Board'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Charts'));
      expect(opened, ['board.charts']);
      await tester.tap(find.byTooltip('Hide the pages in Master Board'));
      await tester.pumpAndSettle();
      expect(find.text('Charts'), findsNothing);
      // Typing finds an inner page without opening anything.
      await tester.enterText(find.byType(TextField), 'chart');
      await tester.pumpAndSettle();
      expect(find.text('Charts'), findsOneWidget);

      // On an inner page, its parent starts open.
      await pumpBrew(
        tester,
        directory('board.charts'),
        size: const Size(390, 700),
      );
      await tester.pumpAndSettle();
      expect(find.text('Charts'), findsOneWidget);
      expect(find.byTooltip('Hide the pages in Master Board'), findsOneWidget);
    });

    testWidgets('editing the bar hides inner pages and their control', (
      tester,
    ) async {
      await pumpBrew(
        tester,
        BrewPageDirectory(
          sections: const [
            BrewDirectorySection(
              entries: [
                BrewDirectoryEntry(
                  id: 'board',
                  label: 'Master Board',
                  icon: Icons.apps,
                  pinnable: true,
                  children: [
                    BrewDirectoryEntry(
                      id: 'board.charts',
                      label: 'Charts',
                      icon: Icons.insights,
                    ),
                  ],
                ),
              ],
            ),
          ],
          currentId: 'board.charts',
          onSelected: (_) {},
          editing: true,
          maxPins: 3,
          onTogglePin: (_) {},
        ),
        size: const Size(390, 700),
      );
      await tester.pumpAndSettle();
      expect(find.text('Charts'), findsNothing);
      expect(find.byTooltip('Hide the pages in Master Board'), findsNothing);
    });

    testWidgets('in a short window the header, field and rows scroll as one', (
      tester,
    ) async {
      String? opened;
      await pumpBrew(
        tester,
        BrewPageDirectory(
          sections: sections(),
          currentId: 'settings',
          onSelected: (id) => opened = id,
          header: const SizedBox(height: 60, child: Text('Spaces')),
        ),
        size: const Size(390, 200),
      );
      await tester.pumpAndSettle();
      // The field is in view on opening, not scrolled past for the current
      // page, and one scroll view holds everything.
      expect(find.byType(SingleChildScrollView), findsOneWidget);
      expect(
        tester.getRect(find.byType(TextField)).top,
        greaterThanOrEqualTo(0),
      );
      expect(find.text('Spaces').hitTestable(), findsOneWidget);
      await tester.dragUntilVisible(
        find.text('Ecosystem').hitTestable(),
        find.byType(SingleChildScrollView),
        const Offset(0, -80),
      );
      expect(find.text('Spaces').hitTestable(), findsNothing);
      await tester.tap(find.text('Ecosystem'));
      expect(opened, 'ecosystem');
      expect(tester.takeException(), isNull);
    });

    testWidgets('large text counts as a short window sooner', (tester) async {
      await pumpBrew(
        tester,
        MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 500),
            textScaler: TextScaler.linear(2),
          ),
          child: BrewPageDirectory(
            sections: sections(),
            onSelected: (_) {},
            header: const Text('Spaces'),
          ),
        ),
        size: const Size(390, 500),
      );
      await tester.pumpAndSettle();
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      // The field went with the rows: 500 px is roomy at 1x, not at 2x.
      expect(find.byType(TextField).hitTestable(), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}

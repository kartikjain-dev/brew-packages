import 'package:brew_ui/brew_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

BrewNavIndex _index({bool withLab = true}) => BrewNavIndex(
  groups: const [
    BrewNavGroup(id: 'today', label: 'Today'),
    BrewNavGroup(id: 'personal', label: 'Personal'),
    BrewNavGroup(id: 'build', label: 'Build'),
    BrewNavGroup(id: 'studio', label: 'Studio'),
  ],
  pages: [
    const BrewNavPage(
      id: 'home',
      label: 'Home',
      location: '/',
      groupId: 'today',
    ),
    const BrewNavPage(
      id: 'mail',
      label: 'Mail',
      location: '/inbox',
      groupId: 'personal',
      aliases: ['gmail', 'inbox', 'email'],
    ),
    const BrewNavPage(
      id: 'trips',
      label: 'Trips',
      location: '/trips',
      groupId: 'personal',
    ),
    const BrewNavPage(
      id: 'trips.plan',
      label: 'Vacation planner',
      location: '/trips/plan',
      kind: BrewNavKind.view,
      parentId: 'trips',
    ),
    const BrewNavPage(
      id: 'trips.detail',
      label: 'Trip details',
      location: '/trips/:id',
      kind: BrewNavKind.detail,
      parentId: 'trips',
    ),
    const BrewNavPage(
      id: 'trips.import',
      label: 'Import',
      location: '/trips/:id/import',
      kind: BrewNavKind.detail,
      parentId: 'trips.detail',
    ),
    const BrewNavPage(
      id: 'board',
      label: 'Master Board',
      location: '/board',
      groupId: 'build',
    ),
    const BrewNavPage(
      id: 'board.charts',
      label: 'Board charts',
      location: '/board?view=charts',
      kind: BrewNavKind.view,
      parentId: 'board',
      aliases: ['burndown'],
    ),
    const BrewNavPage(
      id: 'studio',
      label: 'Studio',
      location: '/blogging',
      groupId: 'studio',
      alsoMatches: ['/studio'],
    ),
    const BrewNavPage(
      id: 'settings',
      label: 'Settings',
      location: '/settings/connections',
      groupId: 'today',
    ),
    const BrewNavPage(
      id: 'settings.theme',
      label: 'Appearance',
      location: '/settings/connections?tab=appearance',
      kind: BrewNavKind.setting,
      parentId: 'settings',
      aliases: ['theme', 'dark mode'],
    ),
    if (withLab)
      const BrewNavPage(
        id: 'lab',
        label: 'Lab',
        location: '/lab',
        groupId: 'build',
      ),
  ],
);

void main() {
  group('active page', () {
    final index = _index();
    String? active(String location) => index.activeFor(Uri.parse(location))?.id;

    test('a filtered view is still that view', () {
      expect(active('/board?view=charts'), 'board.charts');
      expect(active('/board?view=charts&repo=brew'), 'board.charts');
      expect(
        active('/board?repo=brew&status=open&view=charts'),
        'board.charts',
      );
    });

    test('filters alone leave the destination itself active', () {
      expect(active('/board'), 'board');
      expect(active('/board?repo=brew'), 'board');
      expect(active('/board?view=unknown'), 'board');
    });

    test('a named page beats a :param page on the same path', () {
      expect(active('/trips/plan'), 'trips.plan');
      expect(active('/trips/42'), 'trips.detail');
      expect(active('/trips/42/import'), 'trips.import');
      expect(active('/trips'), 'trips');
    });

    test('a page below a known one falls back to its nearest ancestor', () {
      expect(active('/board/US-12'), 'board');
      expect(active('/inbox/thread/9'), 'mail');
    });

    test('the root is only the root', () {
      expect(active('/'), 'home');
      expect(active('/nowhere'), isNull);
    });

    test('older links open the same page', () {
      expect(active('/studio'), 'studio');
      expect(active('/blogging'), 'studio');
    });
  });

  group('trail', () {
    final index = _index();
    List<String> trail(String location) => [
      for (final p in index.trailFor(Uri.parse(location))) p.label,
    ];

    test('runs from the destination to the page, with the page last', () {
      expect(trail('/trips/plan'), ['Trips', 'Vacation planner']);
      expect(trail('/board?view=charts&repo=brew'), [
        'Master Board',
        'Board charts',
      ]);
      expect(trail('/trips/7/import'), ['Trips', 'Trip details', 'Import']);
      expect(trail('/inbox'), ['Mail']);
      expect(trail('/nowhere'), isEmpty);
    });

    test('knows the group and what a page is within', () {
      final plan = index.page('trips.plan')!;
      expect(index.groupOf(plan)!.label, 'Personal');
      expect(index.destinationOf(plan).id, 'trips');
      expect(
        index.isWithin(index.page('trips')!, Uri.parse('/trips/plan')),
        isTrue,
      );
      expect(
        index.isWithin(index.page('mail')!, Uri.parse('/trips/plan')),
        isFalse,
      );
    });

    test('an ancestor link takes its ids from the current page', () {
      final here = Uri.parse('/trips/42/import?step=2');
      expect(index.resolve(index.page('trips.detail')!, here), '/trips/42');
      expect(index.resolve(index.page('trips')!, here), '/trips');
      expect(
        index.resolve(index.page('board.charts')!, Uri.parse('/inbox')),
        '/board?view=charts',
      );
    });

    test('a link whose id the current page cannot supply has no address', () {
      final detail = index.page('trips.detail')!;
      // Nothing in the place of the id.
      expect(index.resolve(detail, Uri.parse('/trips')), isNull);
      // Something there, but it is not a trip.
      expect(index.resolve(detail, Uri.parse('/board/US-12')), isNull);
      expect(index.resolve(detail, Uri.parse('/trips/42')), '/trips/42');
    });

    test('a page cannot be its own ancestor', () {
      expect(
        () => BrewNavIndex(
          groups: const [],
          pages: const [
            BrewNavPage(id: 'a', label: 'A', location: '/a', parentId: 'b'),
            BrewNavPage(id: 'b', label: 'B', location: '/b', parentId: 'a'),
          ],
        ),
        throwsAssertionError,
      );
    });

    test('siblings are the group for a destination, the parent for a view', () {
      expect(
        [for (final p in index.siblingsOf(index.page('mail')!)) p.id],
        ['mail', 'trips'],
      );
      expect(
        [for (final p in index.siblingsOf(index.page('trips.plan')!)) p.id],
        ['trips.plan'],
        reason: 'detail pages are not offered as siblings',
      );
    });

    test('context names the group, then the parents', () {
      expect(index.contextOf(index.page('mail')!), 'Personal');
      expect(
        index.contextOf(index.page('board.charts')!),
        'Build · Master Board',
      );
      expect(
        index.contextOf(index.page('studio')!),
        '',
        reason: 'a group named like its only page would read twice',
      );
    });
  });

  group('search', () {
    final index = _index();
    List<String> find(String query) => [
      for (final hit in index.search(query)) hit.page.id,
    ];

    test('finds a page by its name or by another word for it', () {
      expect(find('mail'), ['mail']);
      expect(find('gmail'), ['mail']);
      expect(find('inbox'), ['mail']);
      expect(find('  MAIL '), ['mail']);
      expect(find('dark mode'), ['settings.theme']);
      expect(find('burndown'), ['board.charts']);
      const why = 'another word for a page finds it like its name does';
      expect(find('theme'), ['settings.theme'], reason: why);
    });

    test('a name that starts with the query comes first', () {
      expect(find('board'), ['board', 'board.charts']);
      expect(find('set').first, 'settings');
    });

    test('a page named like the query comes before one it is an alias of', () {
      final pages = BrewNavIndex(
        groups: const [],
        pages: const [
          BrewNavPage(id: 'mailbox', label: 'Mailbox rules', location: '/r'),
          BrewNavPage(
            id: 'inbox',
            label: 'Inbox',
            location: '/inbox',
            aliases: ['mail', 'email'],
          ),
          BrewNavPage(
            id: 'settings.mail',
            label: 'Mail',
            location: '/settings/mail',
          ),
        ],
      );
      List<String> ids(String q) => [
        for (final hit in pages.search(q)) hit.page.id,
      ];
      // The name, then the alias, then a name that only starts with it.
      expect(ids('mail'), ['settings.mail', 'inbox', 'mailbox']);
      expect(ids('email'), ['inbox']);
    });

    test('the start of a name counts across its words', () {
      final pages = BrewNavIndex(
        groups: const [],
        pages: const [
          BrewNavPage(
            id: 'plans',
            label: 'Plans',
            location: '/plans',
            aliases: ['master builder'],
          ),
          BrewNavPage(id: 'board', label: 'Master Board', location: '/board'),
        ],
      );
      // "master b" starts the second page's name; for the first it only
      // starts another word for it.
      expect(
        [for (final hit in pages.search('master b')) hit.page.id],
        ['board', 'plans'],
      );
    });

    test('views and settings are found, detail pages are not', () {
      expect(find('vacation'), ['trips.plan']);
      expect(find('appearance'), ['settings.theme']);
      expect(find('trip details'), isEmpty);
      expect(find('import'), isEmpty);
    });

    test('every word has to match', () {
      expect(find('board charts'), ['board.charts']);
      expect(find('board mail'), isEmpty);
    });

    test('the group finds its pages, after pages named like the query', () {
      expect(find('build'), containsAll(['board', 'lab']));
      expect(find('personal'), containsAll(['mail', 'trips']));
    });

    test('an empty query finds nothing, and a limit is honoured', () {
      expect(find(''), isEmpty);
      expect(find('   '), isEmpty);
      expect(index.search('a', limit: 2), hasLength(2));
    });

    test('a hit says where the page sits', () {
      expect(index.search('charts').single.context, 'Build · Master Board');
    });

    test('a page that is left out is not offered anywhere', () {
      final without = _index(withLab: false);
      expect(without.search('lab'), isEmpty);
      expect(without.activeFor(Uri.parse('/lab')), isNull);
      expect(without.page('lab'), isNull);
    });
  });

  test('icons and tint are carried for the app to draw', () {
    const group = BrewNavGroup(
      id: 'g',
      label: 'G',
      icon: Icons.star_outline,
      tint: Color(0xFF123456),
    );
    expect(group.tint, const Color(0xFF123456));
    expect(group.icon, Icons.star_outline);
  });
}

import 'package:flutter/widgets.dart';

/// What a page is. It decides where the page is listed: a [destination] is a
/// top-level place, a [view] is a saved way of looking at one, a [setting] is
/// a settings page, and a [detail] is reached from a list and never listed.
enum BrewNavKind { destination, view, setting, detail }

/// A named set of destinations: a workspace, a section of the sidebar.
@immutable
class BrewNavGroup {
  const BrewNavGroup({
    required this.id,
    required this.label,
    this.icon,
    this.selectedIcon,
    this.tint,
  });

  final String id;
  final String label;

  /// Shown where the group stands for its pages, such as a rail.
  final IconData? icon;
  final IconData? selectedIcon;

  /// The group's own hue, for an app that colours its sections. Null uses the
  /// theme's accent.
  final Color? tint;
}

/// One place a person can be in the app, and how to recognise it in a URL.
///
/// [location] is the canonical link: a path, optionally with the query
/// parameters that make this page this page (`/board?view=charts`). A path
/// segment that starts with `:` matches anything (`/trips/:id`).
@immutable
class BrewNavPage {
  const BrewNavPage({
    required this.id,
    required this.label,
    required this.location,
    this.kind = BrewNavKind.destination,
    this.groupId,
    this.parentId,
    this.shortLabel,
    this.icon,
    this.selectedIcon,
    this.aliases = const [],
    this.alsoMatches = const [],
    this.shortcut,
  }) : assert(
         kind == BrewNavKind.destination || parentId != null,
         'A view, setting or detail page belongs to a destination.',
       );

  /// Stable across releases: saved pins and recent commands refer to it.
  final String id;

  /// The page's name, the same wherever it is shown.
  final String label;

  /// For tight spots, such as under a bar icon. Defaults to [label].
  final String? shortLabel;

  final String location;
  final BrewNavKind kind;

  /// The group of a destination. Other kinds take their parent's.
  final String? groupId;

  /// The destination, or the view, this page sits under.
  final String? parentId;

  final IconData? icon;
  final IconData? selectedIcon;

  /// Other words people type to find this page ("gmail" for Mail).
  final List<String> aliases;

  /// Older or alternative links that open this same page.
  final List<String> alsoMatches;

  /// A keyboard shortcut to show next to the page, such as `Ctrl+B`.
  final String? shortcut;

  /// True when a person can be sent here by name. A [BrewNavKind.detail] page
  /// needs an id from a list, so it is not offered in search.
  bool get listed => kind != BrewNavKind.detail;
}

/// A page found by [BrewNavIndex.search], with where it belongs.
@immutable
class BrewNavHit {
  const BrewNavHit({required this.page, required this.context});

  final BrewNavPage page;

  /// "Build", or "Build · Master Board" for a view.
  final String context;
}

/// Every page of an app in one place, so its sidebar, breadcrumbs, search and
/// command palette agree on names, links and what is current.
///
/// Build it once from the app's own destinations. Leave a page out when its
/// feature is switched off, and nothing here will offer it.
class BrewNavIndex {
  BrewNavIndex({required this.groups, required List<BrewNavPage> pages})
    : pages = List.unmodifiable(pages),
      _byId = {for (final p in pages) p.id: p} {
    assert(_byId.length == pages.length, 'Two pages share an id.');
    for (final p in pages) {
      assert(
        p.parentId == null || _byId.containsKey(p.parentId),
        '${p.id} names a parent that is not in the index.',
      );
      _patterns[p.id] = [
        _Pattern.parse(p.location),
        for (final l in p.alsoMatches) _Pattern.parse(l),
      ];
    }
    assert(() {
      // A page that is its own ancestor would never reach a destination.
      for (final p in pages) {
        final seen = <String>{p.id};
        for (var id = p.parentId; id != null; id = _byId[id]?.parentId) {
          if (!seen.add(id)) return false;
        }
      }
      return true;
    }(), 'A page is its own ancestor.');
  }

  final List<BrewNavGroup> groups;
  final List<BrewNavPage> pages;
  final Map<String, BrewNavPage> _byId;
  final Map<String, List<_Pattern>> _patterns = {};

  BrewNavPage? page(String id) => _byId[id];

  BrewNavPage? parentOf(BrewNavPage page) =>
      page.parentId == null ? null : _byId[page.parentId];

  /// The destination [page] sits under; a destination is its own.
  BrewNavPage destinationOf(BrewNavPage page) {
    var current = page;
    while (current.parentId != null) {
      current = _byId[current.parentId]!;
    }
    return current;
  }

  BrewNavGroup? groupOf(BrewNavPage page) {
    final id = destinationOf(page).groupId;
    if (id == null) return null;
    for (final g in groups) {
      if (g.id == id) return g;
    }
    return null;
  }

  /// The destinations of [groupId], in index order.
  List<BrewNavPage> destinationsIn(String groupId) => [
    for (final p in pages)
      if (p.kind == BrewNavKind.destination && p.groupId == groupId) p,
  ];

  /// The listed pages directly under [pageId], in index order.
  List<BrewNavPage> childrenOf(String pageId) => [
    for (final p in pages)
      if (p.parentId == pageId && p.listed) p,
  ];

  /// The pages [page] can be swapped for: the destinations of its group, or
  /// the listed pages under the same parent. Includes [page] itself when it
  /// is listed, so not for a detail page.
  List<BrewNavPage> siblingsOf(BrewNavPage page) {
    if (page.parentId != null) return childrenOf(page.parentId!);
    final group = page.groupId;
    return group == null ? [page] : destinationsIn(group);
  }

  /// The page [uri] shows: the most specific one whose path matches and whose
  /// own query parameters are all present. Parameter order and any extra
  /// parameters (filters, selection) do not matter. Null when nothing matches.
  BrewNavPage? activeFor(Uri uri) {
    final segments = _segments(uri.path);
    final query = uri.queryParameters;
    BrewNavPage? best;
    var bestScore = -1;
    for (final p in pages) {
      for (final pattern in _patterns[p.id]!) {
        final score = pattern.score(segments, query);
        if (score > bestScore) {
          best = p;
          bestScore = score;
        }
      }
    }
    return best;
  }

  /// From the destination down to the page [uri] shows. The last entry is the
  /// current page. Empty when nothing matches.
  List<BrewNavPage> trailFor(Uri uri) {
    final active = activeFor(uri);
    if (active == null) return const [];
    final trail = <BrewNavPage>[];
    for (BrewNavPage? p = active; p != null; p = parentOf(p)) {
      trail.insert(0, p);
    }
    return trail;
  }

  /// The link to [page] from where [current] is: a `:param` segment takes the
  /// value [current] has in that place, so an ancestor of `/trips/42/import`
  /// declared as `/trips/:id` becomes `/trips/42`.
  ///
  /// Null when [current] has no value for one: `/board/US-12` does not say
  /// which trip `/trips/:id` means, and `/trips` names none.
  String? resolve(BrewNavPage page, Uri current) {
    final pattern = _patterns[page.id]!.first;
    final here = _segments(current.path);
    final path = <String>[];
    // Whether the address agrees with the pattern on every fixed part so far.
    var agrees = true;
    for (var i = 0; i < pattern.segments.length; i++) {
      final segment = pattern.segments[i];
      if (!segment.startsWith(':')) {
        agrees = agrees && i < here.length && here[i] == segment;
        path.add(segment);
        continue;
      }
      if (!agrees || i >= here.length) return null;
      path.add(here[i]);
    }
    return Uri(
      path: '/${path.join('/')}',
      queryParameters: pattern.query.isEmpty ? null : pattern.query,
    ).toString();
  }

  /// True when [uri] shows [page] or a page under it.
  bool isWithin(BrewNavPage page, Uri uri) =>
      trailFor(uri).any((p) => p.id == page.id);

  /// Where [page] sits: "Build", or "Build · Master Board" for a page under
  /// a destination. Empty when that would only repeat the page's own name.
  String contextOf(BrewNavPage page) {
    final parts = <String>[?groupOf(page)?.label];
    final ancestors = <String>[];
    for (BrewNavPage? p = parentOf(page); p != null; p = parentOf(p)) {
      ancestors.insert(0, p.label);
    }
    for (final label in ancestors) {
      // A group with one destination of the same name would read twice.
      if (parts.isEmpty || parts.last != label) parts.add(label);
    }
    if (parts.length == 1 && parts.single == page.label) return '';
    return parts.join(' · ');
  }

  /// Listed pages that match every word of [query], best first: a name that
  /// is the query, then an alias that is the query, then a name with a word
  /// that starts with it, then an alias, then the group or parent. An empty
  /// query finds nothing.
  List<BrewNavHit> search(String query, {int? limit}) {
    final words = query.toLowerCase().trim().split(RegExp(r'\s+'))
      ..removeWhere((w) => w.isEmpty);
    if (words.isEmpty) return const [];
    final whole = words.join(' ');
    final scored = <(int, int, BrewNavPage)>[];
    for (var i = 0; i < pages.length; i++) {
      final p = pages[i];
      if (!p.listed) continue;
      final score = _matchScore(p, whole, words);
      if (score > 0) scored.add((score, i, p));
    }
    scored.sort((a, b) {
      final byScore = b.$1.compareTo(a.$1);
      if (byScore != 0) return byScore;
      final byKind = a.$3.kind.index.compareTo(b.$3.kind.index);
      return byKind != 0 ? byKind : a.$2.compareTo(b.$2);
    });
    final hits = [
      for (final (_, _, p) in scored)
        BrewNavHit(page: p, context: contextOf(p)),
    ];
    return limit == null || hits.length <= limit
        ? hits
        : hits.sublist(0, limit);
  }

  int _matchScore(BrewNavPage p, String whole, List<String> words) {
    final label = p.label.toLowerCase();
    final aliases = [for (final a in p.aliases) a.toLowerCase()];
    final context = contextOf(p).toLowerCase();
    // Every word has to land somewhere, or "board mail" would find both.
    for (final w in words) {
      if (!label.contains(w) &&
          !aliases.any((a) => a.contains(w)) &&
          !context.contains(w)) {
        return 0;
      }
    }
    // A page's own name comes first, so typing "mail" reaches the page
    // called Mail. Another word for a page comes right after it, ahead of
    // every partial match: "mail" still lists the inbox second.
    if (label == whole) return 100;
    if (aliases.contains(whole)) return 90;
    // A word of the name counts like its start, so "board" finds Master
    // Board ahead of its own Board charts view (a destination sorts first).
    if (label.startsWith(whole) ||
        label.split(RegExp(r'[\s&/-]+')).any((w) => w.startsWith(whole))) {
      return 80;
    }
    if (aliases.any((a) => a.startsWith(whole))) return 60;
    if (aliases.any(
      (a) => a.split(RegExp(r'\s+')).any((w) => w.startsWith(whole)),
    )) {
      return 55;
    }
    if (label.contains(whole)) return 50;
    if (aliases.any((a) => a.contains(whole))) return 40;
    if (words.every(
      (w) => label.contains(w) || aliases.any((a) => a.contains(w)),
    )) {
      return 30;
    }
    return 10;
  }
}

List<String> _segments(String path) => [
  for (final s in path.split('/'))
    if (s.isNotEmpty) s,
];

/// A parsed location: literal and `:param` path segments, plus the query
/// parameters a URL must carry to be this page.
class _Pattern {
  _Pattern(this.segments, this.query);

  factory _Pattern.parse(String location) {
    final uri = Uri.parse(location);
    return _Pattern(_segments(uri.path), uri.queryParameters);
  }

  final List<String> segments;
  final Map<String, String> query;

  /// -1 when [path] and [urlQuery] are not this page. Otherwise higher is
  /// more specific: a full path beats a prefix, a literal segment beats a
  /// `:param`, and each required query parameter adds to it.
  int score(List<String> path, Map<String, String> urlQuery) {
    if (segments.length > path.length) return -1;
    // The root is a page of its own, never the parent of every other path.
    if (segments.isEmpty && path.isNotEmpty) return -1;
    var literals = 0;
    for (var i = 0; i < segments.length; i++) {
      final s = segments[i];
      if (s.startsWith(':')) continue;
      if (s != path[i]) return -1;
      literals++;
    }
    for (final MapEntry(:key, :value) in query.entries) {
      if (urlQuery[key] != value) return -1;
    }
    final exact = segments.length == path.length;
    // A prefix only stands in for its own detail pages when nothing closer
    // matches, so it must lose to any exact match of the same depth.
    return (exact ? 1000 : 0) +
        segments.length * 100 +
        literals * 10 +
        query.length;
  }
}

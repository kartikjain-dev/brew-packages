# Changelog

## 0.5.0 (repo tag v0.9.0)

- Search ranking: a name that is the typed text now comes before another
  page's alias or keyword that is the typed text, in `BrewNavIndex.search`
  and `rankBrewCommands`. Typing "mail" lists the page called Mail first and
  the inbox (alias "mail") second; before, the two tied, and the tie went to
  a destination over a setting in `search` and to the earlier command in
  `rankBrewCommands`.
- `BrewNavRail.onReselected`: when set, a tap on the selected entry calls it
  with the entry's bounds in global coordinates instead of `onSelected`, so an
  app can open a menu beside that entry without looking for the marker.
  `brewNavIndicatorKey` stays for tests.

Tests: the navigation gallery's pixel
baselines now exist for Linux as well (`test/goldens/baselines/`, next to the
component gallery's), so the hosted CI job compares them; the macOS set in
`test/goldens/macos/` stays for runs on a Mac. The CI and goldens workflows
use Flutter 3.47.9, the version the apps are built with.

## 0.4.0 (repo tag v0.8.0)

Navigation, shared. An app describes its pages once and composes these; none
of them knows about a router, so each takes ids and callbacks.

- `BrewNavIndex` (`BrewNavGroup`, `BrewNavPage`, `BrewNavKind`, `BrewNavHit`):
  one list of an app's pages. From it: the page a URL names (`activeFor`,
  most specific match, filters and their order ignored), the trail to it
  (`trailFor`), a link with ids taken from where the person is (`resolve`),
  and a search over names and other words for a page (`search`).
- `BrewNavBar`: a phone's bottom bar, 2 to 5 entries, one marker that slides
  on a spring. Labels stop growing at 1.3x text.
- `BrewNavRail` and `BrewSidebar` (`BrewSidebarSection`), and `BrewNavPanel`,
  which springs between the two and keeps both built while it moves so
  keyboard focus can follow.
- `BrewBreadcrumbs` (`BrewCrumb`, `BrewCrumbOption`) and `BrewPageHeader`:
  the last step is the title and the only heading; a step can be a link or a
  menu of the pages beside it; a long trail folds its middle, and a narrow
  header folds parents before it shortens the page's own name. A folded step
  keeps its menu of sibling pages, and a parent is folded only when that
  gives the name more room.
- `BrewCommandPalette` (`BrewCommand`, `rankBrewCommands`): arrows, Enter and
  Escape, recent commands first, and a fallback row when nothing matches.
- `BrewPageDirectory` (`BrewDirectorySection`, `BrewDirectoryEntry`): every
  page by section with one search field, a header, and action rows after the
  pages. An entry can hold the pages inside it, shown under it on request and
  for the one in use. A mode edits which pages are on the bar. In a short
  window it scrolls as one, and it keeps its shape while someone is typing.
- `BrewNavStyle` and `BrewNavItem`: the colours and entries all of the above
  take. `BrewSpringValue`: a value that moves on `BrewMotion.spring` and
  carries its velocity when retargeted.
- `BrewNavigationGallery`: the components together, for a debug route.
- All of them snap under reduced motion, keep 48 px touch targets and take
  no hover-only action. The bar's marker and the panel follow text
  direction, and the rail, sidebar and panel grow by the screen inset beside
  them (a camera cut-out in landscape).

Changed:

- `BrewAdaptiveShell` is built from `BrewNavBar`, `BrewNavRail` and
  `BrewSidebar` in place of Material's `NavigationBar` and `NavigationRail`.
  Its constructor is unchanged; `compactBreakpoint`, `expandedBreakpoint` and
  `style` are new and optional, and `BrewNavDestination` gains `badge`. Two
  things an app can notice: the medium width shows a rail with a name under
  every icon, and it now asserts 2 to 5 destinations.

Tests: behaviour, accessibility against Flutter's guidelines, and pixel
baselines of `BrewNavigationGallery` at a phone and a wide width, light and
dark. Those baselines are made on macOS (`test/goldens/macos/`) and skip on
Linux, so the hosted CI job runs the behaviour and accessibility tests but
does not compare these images; the component gallery's Linux baselines are
unchanged. Run `flutter test` on a Mac before a release.

## 0.3.0 (repo tag v0.7.0)

- `BrewSignInButton` for `BrewSignInKind.google` shows Google's official
  multi-colour "G" (`BrewGoogleMark`, a vector `CustomPaint`, no asset or
  network) instead of the monochrome glyph. On a primary (filled) button the
  mark sits on a white disc so it stays legible on the app's accent. Passing
  `leading` still replaces it.
- New public widget: `BrewGoogleMark({size = 18, onBadge = false})`.

Earlier releases are described by their git tags (v0.1.0 to v0.6.0).

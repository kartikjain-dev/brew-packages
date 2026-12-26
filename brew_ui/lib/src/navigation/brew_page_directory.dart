import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../theme/brew_theme.dart';
import '../tokens/brew_layout.dart';
import 'brew_nav_style.dart';
import 'nav_tap_target.dart';

/// A page listed in a [BrewPageDirectory].
@immutable
class BrewDirectoryEntry {
  const BrewDirectoryEntry({
    required this.id,
    required this.label,
    required this.icon,
    this.selectedIcon,
    this.detail,
    this.badge,
    this.tint,
    this.pinnable = false,
    this.children = const [],
  });

  final String id;
  final String label;
  final IconData icon;
  final IconData? selectedIcon;

  /// Where the page sits, shown in search results ("Build · Master Board").
  final String? detail;
  final int? badge;
  final Color? tint;

  /// True when this page may be put on the app's bar.
  final bool pinnable;

  /// The pages inside this one: the views of a board, the tabs of a screen.
  /// Its row gets a control that shows them under it. They start shown for
  /// the page the person is on.
  final List<BrewDirectoryEntry> children;
}

/// A titled run of pages in a [BrewPageDirectory].
@immutable
class BrewDirectorySection {
  const BrewDirectorySection({this.label, required this.entries});

  final String? label;
  final List<BrewDirectoryEntry> entries;
}

/// Every page of the app, by group, with one search field: what a phone's
/// "all pages" tab opens.
///
/// The current page is marked and scrolled into view when the directory
/// opens. Typing searches with [search], which should be the same lookup the
/// app's command palette uses, so a page has one name everywhere.
///
/// With [editing] on, each pinnable row shows whether it is on the bar and a
/// tap changes that through [onTogglePin] instead of opening the page.
class BrewPageDirectory extends StatefulWidget {
  const BrewPageDirectory({
    super.key,
    required this.sections,
    required this.onSelected,
    this.currentId,
    this.search,
    this.searchHint = 'Find a page',
    this.onSearchEverywhere,
    this.editing = false,
    this.pinnedIds = const {},
    this.maxPins,
    this.onTogglePin,
    this.header,
    this.actions = const [],
    this.onAction,
    this.scrollController,
    this.style,
  });

  final List<BrewDirectorySection> sections;
  final ValueChanged<String> onSelected;
  final String? currentId;

  /// Finds pages for what was typed. Without it, labels are matched.
  final List<BrewDirectoryEntry> Function(String query)? search;
  final String searchHint;

  /// Offered when no page matches: search the app's content instead.
  final ValueChanged<String>? onSearchEverywhere;

  final bool editing;
  final Set<String> pinnedIds;

  /// How many pages the bar holds. At the limit, unpinned rows are disabled.
  final int? maxPins;
  final ValueChanged<String>? onTogglePin;

  /// Shown above the search field: a title, and what goes with it. In a
  /// short window it scrolls away with the field and the rows.
  final Widget? header;

  /// Listed after the pages, under a rule, while nothing is typed and the
  /// bar is not being edited: what belongs to the whole app, such as Sign
  /// out. A tap calls [onAction] with the entry's id.
  final List<BrewDirectoryEntry> actions;
  final ValueChanged<String>? onAction;

  /// Pass the controller of a draggable sheet so the list drags it.
  final ScrollController? scrollController;
  final BrewNavStyle? style;

  @override
  State<BrewPageDirectory> createState() => _BrewPageDirectoryState();
}

class _BrewPageDirectoryState extends State<BrewPageDirectory> {
  final _field = TextEditingController();
  final _fieldFocus = FocusNode();
  final _fieldKey = GlobalKey();
  final _currentKey = GlobalKey();
  final _ownScroll = ScrollController();
  String _query = '';

  /// The entries whose inner pages are shown.
  final _open = <String>{};

  /// Set while a build has already given [_currentKey] to a row.
  bool _currentKeyed = false;

  ScrollController get _scroll => widget.scrollController ?? _ownScroll;

  /// Whether the field stays put above the list. Set by the first layout.
  bool? _fieldPinned;

  /// The least height in which a fixed header and field still leave a
  /// useful list under them, at normal text size.
  static const _roomyHeight = 320.0;

  @override
  void initState() {
    super.initState();
    // Open on the page the person is on, not at the top of a long list.
    // Not in a short window, where that would scroll the field out of view.
    for (final section in widget.sections) {
      for (final entry in section.entries) {
        if (entry.children.any((child) => child.id == widget.currentId)) {
          _open.add(entry.id);
        }
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final row = _currentKey.currentContext?.findRenderObject();
      if (row == null || !(_fieldPinned ?? true) || !_scroll.hasClients) {
        return;
      }
      // Only this list moves: a page around the directory stays where it is.
      final position = _scroll.position;
      final to = RenderAbstractViewport.of(
        row,
      ).getOffsetToReveal(row, 0.35).offset;
      position.jumpTo(to.clamp(0.0, position.maxScrollExtent));
    });
  }

  @override
  void dispose() {
    _field.dispose();
    _fieldFocus.dispose();
    _ownScroll.dispose();
    super.dispose();
  }

  void _setQuery(String value) {
    setState(() => _query = value);
    // The best match is the first row; it must not be left scrolled away.
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  List<BrewDirectoryEntry> _find(String query) {
    final search = widget.search;
    if (search != null) return search(query);
    final q = query.toLowerCase();
    return [
      for (final section in widget.sections)
        for (final entry in section.entries)
          for (final page in [entry, ...entry.children])
            if (page.label.toLowerCase().contains(q)) page,
    ];
  }

  /// Counts only pins that have a row here. One stored for a page that is
  /// switched off takes no place: it could not be seen or removed.
  bool get _full {
    final max = widget.maxPins;
    if (max == null) return false;
    final shown = <String>{
      for (final section in widget.sections)
        for (final entry in section.entries)
          if (entry.pinnable && widget.pinnedIds.contains(entry.id)) entry.id,
    };
    return shown.length >= max;
  }

  Widget _row(
    BrewDirectoryEntry entry,
    BrewNavStyle style, {
    bool found = false,
    bool inner = false,
  }) {
    final current = entry.id == widget.currentId;
    final editing = widget.editing && widget.onTogglePin != null;
    final pinned = widget.pinnedIds.contains(entry.id);
    // A page listed twice (pinned, and under its group) is keyed once.
    final keyed = current && !found && !_currentKeyed;
    if (keyed) _currentKeyed = true;
    final expands = !found && !editing && entry.children.isNotEmpty;
    final open = _open.contains(entry.id);
    return _DirectoryRow(
      key: keyed ? _currentKey : null,
      entry: entry,
      current: current,
      showDetail: found,
      inner: inner,
      expand: !expands
          ? null
          : (
              open: open,
              onToggle: () => setState(
                () => open ? _open.remove(entry.id) : _open.add(entry.id),
              ),
            ),
      style: style,
      pin: !editing || !entry.pinnable
          ? null
          : (pinned: pinned, enabled: pinned || !_full),
      dimmed: editing && !entry.pinnable,
      onTap: editing
          ? (entry.pinnable && (pinned || !_full)
                ? () => widget.onTogglePin!(entry.id)
                : null)
          : () => widget.onSelected(entry.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style ?? BrewNavStyle.of(context);
    final c = context.brewColors;
    final type = context.brewType;
    final query = _query.trim();
    final found = query.isEmpty ? null : _find(query);
    _currentKeyed = false;
    final showInner = !(widget.editing && widget.onTogglePin != null);

    final List<Widget> rows;
    if (found == null) {
      rows = [
        for (final section in widget.sections) ...[
          if (section.label != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 4),
              child: Semantics(
                header: true,
                child: Text(
                  section.label!,
                  style: type.label.copyWith(
                    fontSize: 12,
                    letterSpacing: 0,
                    color: style.mutedForeground,
                  ),
                ),
              ),
            )
          else
            const SizedBox(height: 8),
          for (final entry in section.entries) ...[
            _row(entry, style),
            if (showInner && entry.children.isNotEmpty)
              AnimatedSize(
                duration: BrewMotion.of(context, BrewMotion.fast),
                curve: BrewMotion.enter,
                alignment: Alignment.topCenter,
                child: _open.contains(entry.id)
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final child in entry.children)
                            _row(child, style, inner: true),
                        ],
                      )
                    : const SizedBox(width: double.infinity),
              ),
          ],
        ],
        if (!widget.editing && widget.actions.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 4),
            child: Divider(height: 1, thickness: 1, color: style.divider),
          ),
          for (final action in widget.actions)
            _DirectoryRow(
              entry: action,
              current: false,
              showDetail: false,
              inner: false,
              expand: null,
              style: style,
              pin: null,
              dimmed: false,
              onTap: () => widget.onAction?.call(action.id),
            ),
        ],
      ];
    } else if (found.isEmpty) {
      rows = [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
          child: Semantics(
            liveRegion: true,
            child: Text('No page matches “$query”.', style: type.bodySmall),
          ),
        ),
        if (widget.onSearchEverywhere != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => widget.onSearchEverywhere!(query),
                icon: const Icon(Icons.search_rounded, size: 18),
                label: Text('Search everything for “$query”'),
              ),
            ),
          ),
      ];
    } else {
      rows = [
        const SizedBox(height: 8),
        for (final entry in found) _row(entry, style, found: true),
      ];
    }

    final field = Padding(
      // Keyed, so the field keeps its text and focus when the layout around
      // it changes shape.
      key: _fieldKey,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: TextField(
        controller: _field,
        focusNode: _fieldFocus,
        onChanged: _setQuery,
        textInputAction: TextInputAction.search,
        style: type.body,
        decoration: InputDecoration(
          hintText: widget.searchHint,
          hintStyle: type.body.copyWith(color: c.textSecondary),
          prefixIcon: Icon(
            Icons.search_rounded,
            size: 20,
            color: c.textSecondary,
          ),
          suffixIcon: _query.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear',
                  icon: const Icon(Icons.close_rounded, size: 18),
                  color: c.textSecondary,
                  onPressed: () {
                    _field.clear();
                    _setQuery('');
                  },
                ),
          filled: true,
          fillColor: c.surfaceMuted,
          border: OutlineInputBorder(
            borderRadius: context.brewShape.controlRadius,
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: context.brewShape.controlRadius,
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: context.brewShape.controlRadius,
            borderSide: BorderSide(color: c.focusRing, width: 2),
          ),
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
        ),
      ),
    );
    final header = widget.header;
    return Material(
      type: MaterialType.transparency,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // A split screen, a phone on its side, very large text: there a
          // fixed header and field would leave a sliver of list under them,
          // so the whole directory scrolls as one.
          final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1, 2);
          // While someone is typing the shape stays as it is: the keyboard
          // opening makes the window short, and changing shape under the
          // field would close it again.
          final pinned = _fieldPinned != null && _fieldFocus.hasFocus
              ? _fieldPinned!
              : constraints.hasBoundedHeight &&
                    constraints.maxHeight >= _roomyHeight * scale;
          _fieldPinned = pinned;
          return pinned
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ?header,
                    field,
                    Expanded(
                      child: SingleChildScrollView(
                        controller: _scroll,
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: rows,
                        ),
                      ),
                    ),
                  ],
                )
              : SingleChildScrollView(
                  controller: _scroll,
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [?header, field, ...rows],
                  ),
                );
        },
      ),
    );
  }
}

class _DirectoryRow extends StatelessWidget {
  const _DirectoryRow({
    super.key,
    required this.entry,
    required this.current,
    required this.showDetail,
    required this.inner,
    required this.expand,
    required this.style,
    required this.pin,
    required this.dimmed,
    required this.onTap,
  });

  final BrewDirectoryEntry entry;
  final bool current;
  final bool showDetail;

  /// A page inside another: set in under its parent, with a smaller icon.
  final bool inner;

  /// Non-null when the entry has pages inside it to show or hide.
  final ({bool open, VoidCallback onToggle})? expand;
  final BrewNavStyle style;

  /// Non-null while the bar is being edited and this page can go on it.
  final ({bool pinned, bool enabled})? pin;
  final bool dimmed;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final type = context.brewType;
    final badge = entry.badge ?? 0;
    final detail = showDetail ? entry.detail : null;
    final pin = this.pin;
    final ink = dimmed || (pin != null && !pin.enabled)
        ? style.foreground.withValues(alpha: 0.5)
        : current
        ? style.selectedForeground
        : style.foreground;
    final expand = this.expand;
    final target = NavTapTarget(
      label: entry.label,
      value: [
        ?detail,
        if (badge > 0) '$badge new',
        if (pin != null) pin.pinned ? 'On the bar' : 'Not on the bar',
      ].join(', '),
      hint: pin == null
          ? null
          : !pin.enabled
          ? 'The bar is full'
          : pin.pinned
          ? 'Removes it from the bar'
          : 'Adds it to the bar',
      selected: pin == null ? current : null,
      onTap: onTap,
      focusRing: style.focusRing,
      hover: style.hover,
      borderRadius: BorderRadius.circular(10),
      pressScale: false,
      builder: (context, hovered, focused) => AnimatedContainer(
        duration: BrewMotion.of(context, BrewMotion.fast),
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: current && pin == null
              ? style.indicator
              : style.indicator.withValues(alpha: 0),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            if (inner) const SizedBox(width: 30),
            Icon(
              current ? entry.selectedIcon ?? entry.icon : entry.icon,
              size: inner ? 18 : 22,
              color: current && !dimmed ? entry.tint ?? ink : ink,
            ),
            SizedBox(width: inner ? 12 : 16),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: type.body.copyWith(
                      color: ink,
                      fontWeight: current ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                  if (detail != null && detail.isNotEmpty)
                    Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type.bodySmall.copyWith(
                        color: style.mutedForeground,
                      ),
                    ),
                ],
              ),
            ),
            if (pin != null)
              Icon(
                pin.pinned
                    ? Icons.check_circle_rounded
                    : Icons.add_circle_outline_rounded,
                size: 22,
                color: pin.pinned ? style.selectedForeground : ink,
              )
            else if (badge > 0)
              Text(
                badge > 99 ? '99+' : '$badge',
                style: type.label.copyWith(color: style.mutedForeground),
              ),
          ],
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: expand == null
          ? target
          : Row(
              children: [
                Expanded(child: target),
                IconButton(
                  tooltip: expand.open
                      ? 'Hide the pages in ${entry.label}'
                      : 'Show the pages in ${entry.label}',
                  onPressed: expand.onToggle,
                  color: style.foreground,
                  icon: AnimatedRotation(
                    turns: expand.open ? 0.25 : 0,
                    duration: BrewMotion.of(context, BrewMotion.fast),
                    curve: BrewMotion.enter,
                    child: const Icon(Icons.chevron_right_rounded, size: 22),
                  ),
                ),
              ],
            ),
    );
  }
}

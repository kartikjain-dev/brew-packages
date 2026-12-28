import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/brew_theme.dart';
import '../tokens/brew_layout.dart';
import 'brew_nav_style.dart';

/// Something the command palette can do: open a page, switch a theme, sync.
@immutable
class BrewCommand {
  const BrewCommand({
    required this.id,
    required this.label,
    required this.group,
    required this.icon,
    this.detail,
    this.keywords = const [],
    this.shortcut,
    this.current = false,
    this.tint,
    this.onRun,
  });

  /// Stable across releases: the list of recent commands refers to it.
  final String id;
  final String label;

  /// The heading it is listed under while nothing is typed.
  final String group;
  final IconData icon;

  /// Where it leads, shown under the label in results ("Build · Master Board").
  final String? detail;

  /// Other words that find it ("gmail" for Mail).
  final List<String> keywords;

  /// A keyboard shortcut to show, such as `Ctrl+B`.
  final String? shortcut;

  /// True for the page or setting that is on now. It gets a tick.
  final bool current;

  /// The command's own hue for its icon. It must read on the surface.
  final Color? tint;

  /// Called after the palette has closed, so it may navigate or open a dialog.
  final VoidCallback? onRun;
}

/// Ranks [commands] against [query]: every word has to match somewhere. A
/// name that is the query comes first, then a keyword that is the query, then
/// a name with a word that starts with it, then a keyword, then the group or
/// detail. Order is otherwise kept.
List<BrewCommand> rankBrewCommands(List<BrewCommand> commands, String query) {
  final words = query.toLowerCase().trim().split(RegExp(r'\s+'))
    ..removeWhere((w) => w.isEmpty);
  if (words.isEmpty) return commands;
  final whole = words.join(' ');
  final scored = <(int, int, BrewCommand)>[];
  for (var i = 0; i < commands.length; i++) {
    final c = commands[i];
    final label = c.label.toLowerCase();
    final keywords = [for (final k in c.keywords) k.toLowerCase()];
    final rest = '${c.group} ${c.detail ?? ''} ${c.shortcut ?? ''}'
        .toLowerCase();
    final everyWord = words.every(
      (w) =>
          label.contains(w) ||
          keywords.any((k) => k.contains(w)) ||
          rest.contains(w),
    );
    if (!everyWord) continue;
    final int score;
    if (label == whole) {
      score = 100;
    } else if (keywords.contains(whole)) {
      // Typing a command's own name has to reach it, even when the same word
      // is another command's keyword ("mail" for the inbox).
      score = 90;
    } else if (label.startsWith(whole) ||
        label.split(RegExp(r'[\s&/-]+')).any((w) => w.startsWith(whole))) {
      score = 80;
    } else if (keywords.any((k) => k.startsWith(whole))) {
      score = 60;
    } else if (label.contains(whole)) {
      score = 50;
    } else if (keywords.any((k) => k.contains(whole))) {
      score = 40;
    } else if (words.every(
      (w) => label.contains(w) || keywords.any((k) => k.contains(w)),
    )) {
      score = 30;
    } else {
      score = 10;
    }
    scored.add((score, i, c));
  }
  scored.sort((a, b) {
    final byScore = b.$1.compareTo(a.$1);
    return byScore != 0 ? byScore : a.$2.compareTo(b.$2);
  });
  return [for (final (_, _, c) in scored) c];
}

/// A search box over everything the app can open or do, driven from the
/// keyboard: type to filter, arrows to move, Enter to run, Escape to leave.
///
/// Open it with [show]. With nothing typed it lists recent commands first,
/// then the rest under their groups.
class BrewCommandPalette extends StatefulWidget {
  const BrewCommandPalette({
    super.key,
    required this.commands,
    this.recentIds = const [],
    this.hintText = 'Search pages and commands',
    this.fallback,
  });

  final List<BrewCommand> commands;

  /// Ids of commands used lately, newest first.
  final List<String> recentIds;
  final String hintText;

  /// Offered when nothing matches what was typed, such as "Search everything
  /// for …". Return null to show a plain "no match" line.
  final BrewCommand? Function(String query)? fallback;

  /// Opens the palette over [context] and completes with the id of the
  /// command that was run, or null. The command's [BrewCommand.onRun] is
  /// called once the palette has closed. Focus returns to where it was.
  static Future<String?> show(
    BuildContext context, {
    required List<BrewCommand> commands,
    List<String> recentIds = const [],
    String hintText = 'Search pages and commands',
    BrewCommand? Function(String query)? fallback,
  }) async {
    final picked = await showDialog<BrewCommand>(
      context: context,
      barrierLabel: 'Close',
      barrierColor: context.brewColors.scrim,
      builder: (_) => BrewCommandPalette(
        commands: commands,
        recentIds: recentIds,
        hintText: hintText,
        fallback: fallback,
      ),
    );
    if (picked == null) return null;
    // After the pop, so a command may itself navigate.
    WidgetsBinding.instance.addPostFrameCallback((_) => picked.onRun?.call());
    WidgetsBinding.instance.scheduleFrame();
    return picked.id;
  }

  @override
  State<BrewCommandPalette> createState() => _BrewCommandPaletteState();
}

class _BrewCommandPaletteState extends State<BrewCommandPalette> {
  final _field = TextEditingController();
  final _fieldFocus = FocusNode();
  final _scroll = ScrollController();
  final _selectedKey = GlobalKey();
  String _query = '';
  int _selected = 0;
  bool _closed = false;

  /// The rows in display order, with a heading where a new group starts.
  List<(String? heading, BrewCommand command)> get _rows {
    if (_query.trim().isEmpty) {
      final byId = {for (final c in widget.commands) c.id: c};
      final recent = [
        for (final id in widget.recentIds)
          if (byId[id] != null) byId[id]!,
      ];
      final recentIds = {for (final c in recent) c.id};
      final rows = <(String?, BrewCommand)>[];
      for (var i = 0; i < recent.length; i++) {
        rows.add((i == 0 ? 'Recent' : null, recent[i]));
      }
      String? group;
      for (final c in widget.commands) {
        if (recentIds.contains(c.id)) continue;
        rows.add((c.group == group ? null : c.group, c));
        group = c.group;
      }
      return rows;
    }
    final found = rankBrewCommands(widget.commands, _query);
    if (found.isNotEmpty) return [for (final c in found) (null, c)];
    final fallback = widget.fallback?.call(_query.trim());
    return [if (fallback != null) (null, fallback)];
  }

  @override
  void dispose() {
    _field.dispose();
    _fieldFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _setQuery(String value) => setState(() {
    _query = value;
    _selected = 0;
    if (_scroll.hasClients) _scroll.jumpTo(0);
  });

  void _move(int delta) {
    final count = _rows.length;
    if (count == 0) return;
    setState(() => _selected = (_selected + delta).clamp(0, count - 1));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final row = _selectedKey.currentContext;
      if (row == null) return;
      Scrollable.ensureVisible(
        row,
        alignmentPolicy: delta > 0
            ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd
            : ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      );
    });
  }

  void _run(BrewCommand command) {
    if (_closed) return;
    _closed = true;
    Navigator.of(context).pop(command);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown) {
      _move(1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _move(-1);
      return KeyEventResult.handled;
    }
    // Enter runs the selected command only from the field. On a button
    // reached with Tab it presses that button.
    final enter =
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter;
    if (enter && _fieldFocus.hasFocus) {
      if (event is KeyDownEvent) _runSelected();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _runSelected() {
    final rows = _rows;
    if (rows.isEmpty) return;
    _run(rows[_selected.clamp(0, rows.length - 1)].$2);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.brewColors;
    final type = context.brewType;
    final shape = context.brewShape;
    final rows = _rows;
    final searching = _query.trim().isNotEmpty;
    final touch = brewTouchFirst(context);

    final results = rows.isEmpty
        ? Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: Semantics(
              liveRegion: true,
              child: Text(
                searching
                    ? 'Nothing matches “${_query.trim()}”.'
                    : 'No commands.',
                style: type.bodySmall,
              ),
            ),
          )
        : SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (rows[i].$1 != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                      child: Semantics(
                        header: true,
                        child: Text(
                          rows[i].$1!,
                          style: type.label.copyWith(
                            fontSize: 12,
                            color: c.textSecondary,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                    ),
                  _CommandRow(
                    key: i == _selected ? _selectedKey : null,
                    command: rows[i].$2,
                    selected: i == _selected,
                    showDetail: searching,
                    minHeight: touch ? 48 : 40,
                    onTap: () => _run(rows[i].$2),
                    onHover: () {
                      if (_selected != i) setState(() => _selected = i);
                    },
                  ),
                ],
              ],
            ),
          );

    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      child: Dialog(
        alignment: Alignment.topCenter,
        insetPadding: const EdgeInsets.fromLTRB(16, 72, 16, 24),
        backgroundColor: c.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: shape.cardRadius,
          side: BorderSide(color: c.divider),
        ),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600, maxHeight: 520),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                child: TextField(
                  controller: _field,
                  focusNode: _fieldFocus,
                  autofocus: true,
                  onChanged: _setQuery,
                  onSubmitted: (_) => _runSelected(),
                  textInputAction: TextInputAction.go,
                  style: type.body,
                  decoration: InputDecoration(
                    hintText: widget.hintText,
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
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
              Divider(height: 1, thickness: 1, color: c.divider),
              Flexible(child: results),
            ],
          ),
        ),
      ),
    );
  }
}

class _CommandRow extends StatelessWidget {
  const _CommandRow({
    super.key,
    required this.command,
    required this.selected,
    required this.showDetail,
    required this.minHeight,
    required this.onTap,
    required this.onHover,
  });

  final BrewCommand command;
  final bool selected;
  final bool showDetail;
  final double minHeight;
  final VoidCallback onTap;
  final VoidCallback onHover;

  @override
  Widget build(BuildContext context) {
    final c = context.brewColors;
    final type = context.brewType;
    final detail = showDetail ? command.detail ?? command.group : null;
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: [
        command.label,
        ?detail,
        if (command.current) 'current',
      ].join(', '),
      child: MouseRegion(
        onHover: (_) => onHover(),
        child: InkWell(
          onTap: onTap,
          canRequestFocus: false,
          child: ExcludeSemantics(
            child: AnimatedContainer(
              duration: BrewMotion.of(
                context,
                const Duration(milliseconds: 90),
              ),
              margin: const EdgeInsets.symmetric(horizontal: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              constraints: BoxConstraints(minHeight: minHeight),
              decoration: BoxDecoration(
                color: selected
                    ? c.accentSubtle
                    : c.accentSubtle.withValues(alpha: 0),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(
                    command.icon,
                    size: 18,
                    color: command.tint ?? c.textSecondary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          command.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: type.body.copyWith(
                            fontSize: 14,
                            height: 1.3,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                        if (detail != null && detail.isNotEmpty)
                          Text(
                            detail,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: type.bodySmall.copyWith(
                              fontSize: 12,
                              height: 1.3,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (command.current)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Icon(Icons.check_rounded, size: 16, color: c.text),
                    ),
                  if (command.shortcut != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Text(
                        command.shortcut!,
                        style: type.bodySmall.copyWith(
                          fontSize: 12,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

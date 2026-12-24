import 'package:flutter/material.dart';

import '../theme/brew_theme.dart';

/// One entry of a bar, rail or sidebar.
@immutable
class BrewNavItem {
  const BrewNavItem({
    required this.id,
    required this.label,
    required this.icon,
    this.selectedIcon,
    this.badge,
    this.tint,
    this.shortcut,
    this.hint,
  });

  final String id;
  final String label;
  final IconData icon;
  final IconData? selectedIcon;

  /// A count shown on the icon. Null or zero shows nothing.
  final int? badge;

  /// The entry's own hue while it is selected, for an app that colours its
  /// sections. It must read on the navigation surface. Null uses the style's.
  final Color? tint;

  /// A keyboard shortcut to show where there is room, such as `Ctrl+B`.
  final String? shortcut;

  /// Read by screen readers after the label ("Shows its pages").
  final String? hint;
}

/// The colours a bar, rail or sidebar is drawn with. The default follows the
/// app's theme; an app with its own navigation look (a dark sidebar on a
/// light page, a glass panel) passes its own.
@immutable
class BrewNavStyle {
  const BrewNavStyle({
    required this.surface,
    required this.foreground,
    required this.mutedForeground,
    required this.selectedForeground,
    required this.indicator,
    required this.hover,
    required this.divider,
    required this.focusRing,
    this.decoration,
    this.badge,
    this.onBadge,
  });

  /// From the ambient theme: the page's surface, with the accent for what is
  /// selected.
  factory BrewNavStyle.of(BuildContext context) {
    final c = context.brewColors;
    return BrewNavStyle(
      surface: c.surface,
      foreground: c.textSecondary,
      mutedForeground: c.textSecondary,
      selectedForeground: c.text,
      indicator: c.accentSubtle,
      hover: c.text.withValues(alpha: 0.06),
      divider: c.divider,
      focusRing: c.focusRing,
    );
  }

  /// The panel behind the entries.
  final Color surface;

  /// Unselected icons and labels.
  final Color foreground;

  /// Section labels and shortcut hints.
  final Color mutedForeground;

  /// The selected entry's icon and label.
  final Color selectedForeground;

  /// The shape that sits behind the selected entry.
  final Color indicator;

  /// Laid over an entry under the pointer.
  final Color hover;

  final Color divider;
  final Color focusRing;

  /// Replaces the plain [surface] fill: a gradient, a border, a blur's tint.
  final Decoration? decoration;

  /// The count over an icon on the bar and the rail, and the number in it.
  /// Left out, they follow the theme's badge colours. Pass a pair that keeps
  /// 4.5:1 between them when the navigation has its own look.
  final Color? badge;
  final Color? onBadge;

  BrewNavStyle copyWith({
    Color? surface,
    Color? foreground,
    Color? mutedForeground,
    Color? selectedForeground,
    Color? indicator,
    Color? hover,
    Color? divider,
    Color? focusRing,
    Decoration? decoration,
    Color? badge,
    Color? onBadge,
  }) => BrewNavStyle(
    surface: surface ?? this.surface,
    foreground: foreground ?? this.foreground,
    mutedForeground: mutedForeground ?? this.mutedForeground,
    selectedForeground: selectedForeground ?? this.selectedForeground,
    indicator: indicator ?? this.indicator,
    hover: hover ?? this.hover,
    divider: divider ?? this.divider,
    focusRing: focusRing ?? this.focusRing,
    decoration: decoration ?? this.decoration,
    badge: badge ?? this.badge,
    onBadge: onBadge ?? this.onBadge,
  );

  /// The fill behind [item] while it is selected.
  Color indicatorFor(BrewNavItem item) =>
      item.tint == null ? indicator : item.tint!.withValues(alpha: 0.2);

  /// The icon colour of [item] while it is selected.
  Color selectedIconFor(BrewNavItem item) => item.tint ?? selectedForeground;
}

/// On the shape that marks the selected entry of a bar, rail or sidebar, so a
/// test can read where it is.
const brewNavIndicatorKey = ValueKey<String>('brew-nav-indicator');

/// True where a finger is the main pointer, so targets must be 48 px.
bool brewTouchFirst(BuildContext context) =>
    switch (Theme.of(context).platform) {
      TargetPlatform.android ||
      TargetPlatform.iOS ||
      TargetPlatform.fuchsia => true,
      TargetPlatform.linux ||
      TargetPlatform.macOS ||
      TargetPlatform.windows => false,
    };

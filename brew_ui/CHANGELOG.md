# Changelog

## 0.3.0 (repo tag v0.7.0)

- `BrewSignInButton` for `BrewSignInKind.google` shows Google's official
  multi-colour "G" (`BrewGoogleMark`, a vector `CustomPaint`, no asset or
  network) instead of the monochrome glyph. On a primary (filled) button the
  mark sits on a white disc so it stays legible on the app's accent. Passing
  `leading` still replaces it.
- New public widget: `BrewGoogleMark({size = 18, onBadge = false})`.

Earlier releases are described by their git tags (v0.1.0 to v0.6.0).

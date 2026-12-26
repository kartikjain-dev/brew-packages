# brew_ui

The shared design *system* for Brew apps: tokens, a theme builder, and
unopinionated primitives. Not a shared *look*. Each app passes its own palette,
font and radii, so BREW, BrewWire and WealthBrew read as one family without
looking borrowed from each other.

No Brew dependencies. Widgets take callbacks; the app wires them to
`brew_auth` and `brew_core`.

## Theming an app

```dart
const seed = Color(0xFF1E88E5);

MaterialApp(
  theme: buildBrewTheme(colors: BrewColors.fromSeed(seed)),
  darkTheme: buildBrewTheme(
    colors: BrewColors.fromSeed(seed, brightness: Brightness.dark),
  ),
  themeMode: ref.watch(brewThemeModeProvider).value ?? ThemeMode.system,
)
```

A hand-tuned palette uses the `BrewColors(...)` constructor instead of
`fromSeed`. Pass `fontFamily`, `shape: BrewShape(control: 8, card: 10)` and the
app's own ThemeExtensions (`extensions: [...]`) to keep its identity.

Widgets read tokens with `context.brewColors`, `context.brewType` and
`context.brewShape`. Those fall back to the ambient Material theme, so brew_ui
widgets work in an app whose theme hasn't been migrated yet.

## What's here

| | |
|---|---|
| **Tokens** | `BrewColors` (surface tiers, accent/secondary, 3 text levels, status + readable `…Text` shades, `BrewTone`), `BrewTypography`, `BrewShape`, `BrewSpacing`, `BrewBreakpoints`, `BrewMotion` (with reduced-motion checks, `pulse`, a `spring`, and `pageTransitions` for the theme). `BrewReducedMotionTransitionsBuilder` and `BrewFadeThrough` (tab switch) build on it |
| **Theme** | `buildBrewTheme`, `ThemeModeStore` + `brewThemeModeProvider` |
| **Primitives** | `BrewButton`, `BrewCard`, `BrewPressable`, `BrewTextField`, `BrewApiKeyField`, `BrewSectionHeader`, `BrewStatusPill`, `BrewShimmer`, `BrewEmptyState`, `BrewErrorState` + `classifyError`, `showBrewConfirmDialog`, `showBrewTextInputDialog`, `BrewContentWidth` |
| **Auth parts** | `BrewAuthCard`, `BrewSignInButton` (Google gets `BrewGoogleMark`, the official multi-colour "G"), `BrewEmailPasswordForm`, `BrewDividerLabel`, `BrewBackendSetupForm` (first run of a prebuilt release) |
| **Settings parts** | `BrewSettingsSection`, `BrewSettingsTile`, `BrewThemeModeTile`, `BrewAccountSection`, `BrewCredentialTile` (the collapsed-card key form brew_core's README describes) |
| **Identity** | `BrewAppIdentity` (name, accent, glyph) + `BrewIdentityScope`, `BrewAppMark`, `BrewAboutTile` / `showBrewAboutDialog`, `BrewFooter` ("Synapse · a Brew app"), `BrewAppSwitcher` / `showBrewAppSwitcher` + `brewIconByName` for `core.apps` rows |
| **Navigation** | `BrewNavIndex` (one list of pages: active page, trail, search), `BrewNavBar`, `BrewNavRail`, `BrewSidebar`, `BrewNavPanel`, `BrewBreadcrumbs` / `BrewPageHeader`, `BrewCommandPalette`, `BrewPageDirectory`, `BrewNavStyle`, `BrewSpringValue`. No router inside: they take ids and callbacks |
| **Shell** | `BrewAdaptiveShell`: bottom bar → rail → sidebar by width, built from the navigation parts |
| **Gallery** | `BrewComponentGallery`: everything on one page, for a debug route |

Every app presents itself the same way. Install its identity once, in
`MaterialApp.builder` so dialogs see it too, and put `BrewAboutTile` in
settings:

```dart
const identity = BrewAppIdentity(
  key: 'synapse', // its core.apps key
  name: 'Synapse',
  accent: Color(0xFFA78BFA),
  glyph: AssetImage('assets/branding/app_icon_rounded.png'),
);

MaterialApp(
  builder: (context, child) =>
      BrewIdentityScope(identity: identity, child: child!),
  …
);
```

The switcher takes plain `BrewSwitcherApp` values, since brew_ui doesn't
depend on brew_core. Map brew_core's `brewAppsProvider` rows onto them and
open the chosen app however suits the platform (`url_launcher`, say). The
launcher icon comes from the template in [`../branding`](../branding).

A login screen, for example, is the app's own composition:

```dart
BrewAuthCard(
  title: 'BrewWire',
  subtitle: 'Your news, summarised',
  logo: const AppLogo(),
  children: [
    BrewSignInButton(
      kind: BrewSignInKind.google,
      onPressed: () => auth.signInWithOAuth(OAuthProvider.google),
    ),
    const BrewDividerLabel('or'),
    BrewEmailPasswordForm(onSubmit: (email, password, signUp) async {
      if (!signUp) return auth.signInWithEmail(email, password).then((_) => null);
      final res = await auth.signUpWithEmail(email, password);
      return res.session == null ? 'Check your inbox to confirm.' : null;
    }),
  ],
)
```

## Tests

- **Behaviour:** every primitive, the forms' validation, the dialogs, the
  shell's breakpoints.
- **Accessibility:** the whole gallery, light and dark, for four app-like
  seeds, against Flutter's tap-target, labelled-target and text-contrast
  guidelines. A deliberately unreadable palette has to fail the contrast check,
  so a pass means something.
- **Navigation:** the page index (matching, trails, search ranking), each
  component's behaviour, and `BrewNavigationGallery` against the same
  accessibility guidelines, light and dark.
- **Goldens:** the gallery, light and dark. Linux only (fonts rasterise
  differently per OS), generated by the manual **Regenerate golden baselines**
  workflow. Download its artifact, look at it, and commit it to
  `test/goldens/baselines/`. Never regenerate on macOS.
- **Navigation goldens:** `BrewNavigationGallery` at a phone and a wide
  width, light and dark, once per platform: `test/goldens/macos/`, made on
  the Mac this package is developed on, and `test/goldens/baselines/`, made
  on Linux by the same workflow as the gallery's, which the hosted CI job
  compares. Regenerate the macOS set on a Mac with
  `flutter test --update-goldens test/goldens/navigation_gallery_golden_test.dart`,
  look at the images, and commit them.

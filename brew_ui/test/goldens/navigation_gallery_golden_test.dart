import 'dart:io';

import 'package:brew_ui/brew_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../harness.dart';

/// Pixel baselines for the navigation components: bar, rail, sidebar,
/// breadcrumbs and directory, as [BrewNavigationGallery] lays them out.
///
/// These are made on macOS, the machine this package's tests are run on now
/// that hosted CI is off, and are kept apart in `macos/`. The local CI script
/// only analyzes this repository, so run `flutter test` here before a
/// release. The component gallery's baselines are Linux ones and stay as
/// they are. Regenerate with
/// `flutter test --update-goldens test/goldens/navigation_gallery_golden_test.dart`
/// on a Mac, look at the images, and commit them. Off macOS this skips.
void main() {
  final skip = Platform.isMacOS
      ? null
      : 'navigation baselines are made on macOS; skipped on '
            '${Platform.operatingSystem}';

  for (final (name, size) in const [
    ('phone', Size(390, 1700)),
    ('wide', Size(1100, 1200)),
  ]) {
    for (final brightness in Brightness.values) {
      testWidgets('navigation $name ${brightness.name}', skip: skip != null, (
        tester,
      ) async {
        await pumpBrew(
          tester,
          const BrewNavigationGallery(),
          brightness: brightness,
          size: size,
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(BrewNavigationGallery),
          matchesGoldenFile('macos/navigation_${name}_${brightness.name}.png'),
        );
      });
    }
  }
}

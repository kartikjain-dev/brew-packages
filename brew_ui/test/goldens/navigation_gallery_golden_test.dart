import 'dart:io';

import 'package:brew_ui/brew_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../harness.dart';

/// Pixel baselines for the navigation components: bar, rail, sidebar,
/// breadcrumbs and directory, as [BrewNavigationGallery] lays them out.
///
/// Fonts rasterise differently per platform, so there is one set for each
/// platform that runs these tests: `macos/`, made on the Mac this package is
/// developed on, and `baselines/`, made on linux/amd64 by the manual
/// "Regenerate golden baselines" workflow to match the hosted CI job. Each
/// platform compares against its own set and never writes the other's.
/// Regenerate the macOS set with
/// `flutter test --update-goldens test/goldens/navigation_gallery_golden_test.dart`
/// on a Mac, and the Linux set with the workflow; look at the images, and
/// commit them. On any other platform this skips. On Linux it also skips
/// until its baselines exist, so the workflow can make them without CI
/// turning red first.
void main() {
  final dir = Platform.isMacOS
      ? 'macos'
      : Platform.isLinux
      ? 'baselines'
      : null;
  final skip = dir == null
      ? 'navigation baselines exist for macOS and Linux; skipped on '
            '${Platform.operatingSystem}'
      : !autoUpdateGoldenFiles &&
            !File('test/goldens/$dir/navigation_phone_light.png').existsSync()
      ? 'no $dir navigation baselines yet; run the goldens workflow'
      : null;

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
          matchesGoldenFile('$dir/navigation_${name}_${brightness.name}.png'),
        );
      });
    }
  }
}

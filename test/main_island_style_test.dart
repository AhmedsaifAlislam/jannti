import 'package:flutter_test/flutter_test.dart';
import 'package:jannti/three/main_island_style.dart';
import 'package:jannti/three/meadow_asset_strategy.dart';

void main() {
  group('Main island sculpted silhouette', () {
    test('cliff profile descends continuously and gains two broad shelves', () {
      final profile = MainIslandStyle.cliffProfile;
      expect(profile.length, greaterThanOrEqualTo(22));
      for (var i = 1; i < profile.length; i++) {
        expect(profile[i][0], lessThan(profile[i - 1][0]));
        expect(profile[i][1], lessThanOrEqualTo(1.06));
        expect(profile[i][1], greaterThan(0));
      }
      expect(profile[2][1], greaterThan(profile[1][1]));
      expect(profile[5][1], greaterThan(profile[4][1]));
      expect(profile.last[1], closeTo(0.14, 1e-9));
      expect(profile.last[0], closeTo(-58.0, 1e-9));
      expect(MainIslandStyle.cliffBottomCapDrop, lessThan(0.6));
    });

    test('erosion variation is bounded and detail budget is mobile-conscious', () {
      expect(MainIslandStyle.cliffWobbleMax, lessThan(0.14));
      expect(MainIslandStyle.cliffLedgeVerticalVariation, lessThan(0.5));
      expect(MainIslandStyle.cliffLedgeDepthRate, greaterThan(0));
      expect(MainIslandStyle.cliffWobbleDepthRate, greaterThan(0));
      expect(MainIslandStyle.understoryClusterTarget, 22);
      expect(MainIslandStyle.maximumUnderstoryMeshes, 72);
    });
  });

  group('Jannati reference meadow asset experiment', () {
    test('uses one green palette for meadow variants and a distinct earth path', () {
      expect(kMainMeadowTint, 0x78B85A);
      expect(kMainMeadowPathTint, 0x9A8E73);
      expect(kMainMeadowPathSideTint, 0x6F624D);
      expect(kMainMeadowPathFootprintScale, 0.90);
      expect(kMainMeadowPathFootprintScale, greaterThan(0.8));
      expect(kMainMeadowPathFootprintScale, lessThan(1.0));
      expect(kMainMeadowTint, isNot(kMainMeadowPathTint));
    });

    test('exposes four distinct ground treatments with bounded path footprints', () {
      expect(MainGroundStyle.values, hasLength(4));
      expect(
        MainGroundStyle.values.map((style) => style.label).toSet(),
        hasLength(4),
      );
      expect(MainGroundStyle.naturalReference.useReferenceMeshes, isTrue);
      expect(MainGroundStyle.originalForest.useReferenceMeshes, isFalse);
      expect(MainGroundStyle.originalForest.meadowTint, isNull);
      for (final style in MainGroundStyle.values) {
        expect(style.pathFootprintScale, inInclusiveRange(0.80, 1.0));
        expect(style.description, isNotEmpty);
      }
      expect(
        MainGroundStyle.values.map((style) => style.pathFootprintScale).toSet(),
        hasLength(4),
      );
    });

    test('maps only the three meadow-family meshes to reference assets', () {
      expect(kReferenceMeadowAssetPath(8), 'assets/3d/floating_meadow_1.glb');
      expect(kReferenceMeadowAssetPath(9), 'assets/3d/floating_meadow_2.glb');
      expect(kReferenceMeadowAssetPath(10), 'assets/3d/floating_meadow_path.glb');
      expect(kReferenceMeadowAssetPath(7), isNull);
      expect(kReferenceMeadowAssetPath(11), isNull);
    });

    test('aligns reference top surfaces with the active meadow below river level', () {
      // [active max Y, reference max Y, placement Y scale, placement Y].
      const meshes = <List<double>>[
        [2.8251443, 0.6123682, 0.75075, -2.1618],
        [2.9172597, 0.6259044, 0.74100, -2.1618],
        [3.3307238, 0.8678502, 0.69225, -2.1617],
      ];
      for (var i = 0; i < meshes.length; i++) {
        final mesh = meshes[i];
        final activeTop = mesh[3] + mesh[0] * mesh[2];
        final referenceTop =
            mesh[3] + mesh[1] * mesh[2] +
            referenceMeadowVerticalCompensation(i + 8);
        expect(referenceTop, closeTo(activeTop, 1e-6));
        // Even the highest path surface stays below the river's water plane.
        expect(referenceTop, lessThan(0.26));
      }
      expect(referenceMeadowVerticalCompensation(0), 0);
    });
  });
}



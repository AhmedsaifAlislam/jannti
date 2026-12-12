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
    test('maps only the three meadow-family meshes to reference assets', () {
      expect(kReferenceMeadowAssetPath(8), 'assets/3d/floating_meadow_1.glb');
      expect(kReferenceMeadowAssetPath(9), 'assets/3d/floating_meadow_2.glb');
      expect(kReferenceMeadowAssetPath(10), 'assets/3d/floating_meadow_path.glb');
      expect(kReferenceMeadowAssetPath(7), isNull);
      expect(kReferenceMeadowAssetPath(11), isNull);
    });

    test('compensates each reference mesh local vertical origin', () {
      expect(referenceMeadowVerticalCompensation(8), closeTo(2.212776, 1e-5));
      expect(referenceMeadowVerticalCompensation(9), closeTo(2.291356, 1e-5));
      expect(referenceMeadowVerticalCompensation(10), closeTo(2.462874, 1e-5));
      expect(referenceMeadowVerticalCompensation(0), 0);
    });
  });
}

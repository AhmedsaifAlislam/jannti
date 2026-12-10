import 'package:flutter_test/flutter_test.dart';
import 'package:jannti/three/archipelago_style.dart';

void main() {
  group('Archipelago organic silhouette', () {
    test('the underside is a shallow rounded shelf, not a pointed keel', () {
      expect(ArchipelagoStyle.keelVerticalRadius, lessThan(ArchipelagoStyle.keelCenterDrop * 2));
      expect(ArchipelagoStyle.keelHorizontalOverhang, greaterThan(1));
    });

    test('moss crowns overlap the old apex and soften its silhouette', () {
      expect(
        ArchipelagoStyle.mossCrownCenterRatio + ArchipelagoStyle.mossCrownVerticalRatio,
        greaterThan(1),
      );
      expect(ArchipelagoStyle.mossCrownHorizontalRatio, greaterThan(0.5));
    });

    test('nine islands produce 60 intentional detail meshes', () {
      expect(
        ArchipelagoStyle.detailMeshCount(mossIslands: 6, meadowIslands: 3),
        60,
      );
    });
  });
}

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

    test('six smaller islands produce 40 intentional detail meshes', () {
      expect(ArchipelagoStyle.totalIslandCount, 6);
      expect(ArchipelagoStyle.minimumIslandScale, closeTo(0.56, 1e-9));
      expect(ArchipelagoStyle.maximumIslandScale, closeTo(0.68, 1e-9));
      expect(
        ArchipelagoStyle.detailMeshCount(
          mossIslands: ArchipelagoStyle.mossIslandCount,
          meadowIslands: ArchipelagoStyle.meadowIslandCount,
        ),
        40,
      );
    });
  });
}

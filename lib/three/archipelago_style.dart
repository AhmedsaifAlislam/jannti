/// Shared, testable shape budget for the floating archipelago.
/// The islands use rounded geology and small meadow groves instead of spikes.
class ArchipelagoStyle {
  const ArchipelagoStyle._();

  static const double keelVerticalRadius = 4.8;
  static const double keelCenterDrop = 2.6;
  static const double keelHorizontalOverhang = 1.08;
  static const double mossCrownCenterRatio = 0.58;
  static const double mossCrownVerticalRatio = 0.46;
  static const double mossCrownHorizontalRatio = 0.58;
  static const int undersideMeshesPerIsland = 4;
  static const int mossCrownMeshesPerIsland = 1;
  static const int meadowTreesPerIsland = 3;
  static const int mossIslandCount = 4;
  static const int meadowIslandCount = 2;
  static const int totalIslandCount = mossIslandCount + meadowIslandCount;
  static const double minimumIslandScale = 0.56;
  static const double maximumIslandScale = 0.68;
  static const int meshesPerMeadowTree = 2;

  static int detailMeshCount({required int mossIslands, required int meadowIslands}) =>
      (mossIslands * (undersideMeshesPerIsland + mossCrownMeshesPerIsland)) +
      (meadowIslands * (undersideMeshesPerIsland + meadowTreesPerIsland * meshesPerMeadowTree));
}

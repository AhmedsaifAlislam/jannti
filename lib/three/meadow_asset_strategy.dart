/// Experimental reference-mesh route for the main-island meadow.
///
/// The reference GLBs preserve the active meshes' X/Z footprints, but their
/// local vertical origins are lower. The compensation keeps their top surface
/// aligned with the current placements. Set the flag to false to roll back.
const bool kUseReferenceMeadowAssets = true;

String? kReferenceMeadowAssetPath(int meshIndex) => switch (meshIndex) {
  8 => 'assets/3d/floating_meadow_1.glb',
  9 => 'assets/3d/floating_meadow_2.glb',
  10 => 'assets/3d/floating_meadow_path.glb',
  _ => null,
};

double referenceMeadowVerticalCompensation(int meshIndex) =>
    switch (meshIndex) {
      8 => 2.21277594566345,
      9 => 2.2913556098938,
      10 => 2.46287393569946,
      _ => 0.0,
    };

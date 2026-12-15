/// Experimental reference-mesh route for the main-island meadow.
///
/// The reference GLBs use a different local vertical origin and a different
/// top-surface range from the extracted active meshes. Compensation is derived
/// from the *upper walkable surface*, not the lower bound: aligning the bottom
/// of these meshes lifts the meadow above the river and hides the water.
const bool kUseReferenceMeadowAssets = true;

String? kReferenceMeadowAssetPath(int meshIndex) => switch (meshIndex) {
  8 => 'assets/3d/floating_meadow_1.glb',
  9 => 'assets/3d/floating_meadow_2.glb',
  10 => 'assets/3d/floating_meadow_path.glb',
  _ => null,
};

/// Vertical offsets align each reference mesh's highest top vertex with the
/// corresponding active mesh after its placement matrix is applied.
/// Values: (activeMaxY - referenceMaxY) × placement Y scale.
double referenceMeadowVerticalCompensation(int meshIndex) =>
    switch (meshIndex) {
      8 => 1.661241657075,
      9 => 1.697894277300,
      10 => 1.704924249600,
      _ => 0.0,
    };

/// Green-dominant multiplier for the reference GLB's baked pale/yellow grass.
/// Material color multiplies the embedded base-color texture; a neutral muted
/// tint leaves the source's yellow cast intact, so reduce red/blue more firmly.
const int kMainMeadowTint = 0x78B85A;

/// Earth-toned top of the distinct walking path mesh.
const int kMainMeadowPathTint = 0x9A8E73;

/// Darker side material keeps the path edge readable without another ground layer.
const int kMainMeadowPathSideTint = 0x6F624D;

/// Horizontal footprint multiplier for each reference path segment.
/// The vertical basis is deliberately untouched to preserve top-surface alignment.
const double kMainMeadowPathFootprintScale = 0.90;


/// Fixed, low-cost micro-relief budget for the single production meadow.
const double kMainGroundTerrainAmplitude = 0.105;

class MainGroundDetailProfile {
  final int patchCount;
  final double minimumRadius;
  final double maximumRadius;
  final double elongation;
  final double relief;
  final List<int> palette;

  const MainGroundDetailProfile({
    required this.patchCount,
    required this.minimumRadius,
    required this.maximumRadius,
    required this.elongation,
    required this.relief,
    required this.palette,
  });
}

const kMainGroundDetailProfile = MainGroundDetailProfile(
  patchCount: 64,
  minimumRadius: 0.32,
  maximumRadius: 0.78,
  elongation: 1.25,
  relief: 0.075,
  palette: [0x527C3F, 0x789653, 0xA18C62, 0x647F45],
);

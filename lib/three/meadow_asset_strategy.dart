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


/// Runtime-selectable ground treatments used only by the production preview lab.
/// Each preset changes the actual meadow source and/or its material palette;
/// shared river, cliff, plateau and foliage assets remain untouched.
enum MainGroundStyle {
  naturalReference,
  originalForest,
  emeraldMeadow,
  layeredEarth,
}

extension MainGroundStyleDetails on MainGroundStyle {
  String get label => switch (this) {
    MainGroundStyle.naturalReference => 'Natural Meadow',
    MainGroundStyle.originalForest => 'Original Forest',
    MainGroundStyle.emeraldMeadow => 'Emerald Meadow',
    MainGroundStyle.layeredEarth => 'Layered Earth',
  };

  String get description => switch (this) {
    MainGroundStyle.naturalReference => 'Reference meshes · balanced grass and earth path',
    MainGroundStyle.originalForest => 'Original textured meshes · source artwork preserved',
    MainGroundStyle.emeraldMeadow => 'Reference meshes · cooler, denser emerald palette',
    MainGroundStyle.layeredEarth => 'Reference meshes · muted meadow and stronger trail contrast',
  };

  bool get useReferenceMeshes => this != MainGroundStyle.originalForest;

  int? get meadowTint => switch (this) {
    MainGroundStyle.naturalReference => 0x78B85A,
    MainGroundStyle.originalForest => null,
    MainGroundStyle.emeraldMeadow => 0x65A85E,
    MainGroundStyle.layeredEarth => 0x8BB66B,
  };

  int? get pathTint => switch (this) {
    MainGroundStyle.naturalReference => 0x9A8E73,
    MainGroundStyle.originalForest => null,
    MainGroundStyle.emeraldMeadow => 0xA18B68,
    MainGroundStyle.layeredEarth => 0x92745A,
  };

  int? get pathSideTint => switch (this) {
    MainGroundStyle.naturalReference => 0x6F624D,
    MainGroundStyle.originalForest => null,
    MainGroundStyle.emeraldMeadow => 0x705A43,
    MainGroundStyle.layeredEarth => 0x594635,
  };

  double get pathFootprintScale => switch (this) {
    MainGroundStyle.naturalReference => 0.90,
    MainGroundStyle.originalForest => 0.94,
    MainGroundStyle.emeraldMeadow => 0.88,
    MainGroundStyle.layeredEarth => 0.86,
  };
}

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

/// Geometry budget and micro-relief profile for each production ground treatment.
/// Imported meadow meshes remain the walkable base; batched meshes add low-poly
/// surface relief without multiplying draw calls.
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

  static const Map<MainGroundStyle, MainGroundDetailProfile?> profiles = {
    MainGroundStyle.naturalReference: MainGroundDetailProfile(
      patchCount: 64, minimumRadius: 0.32, maximumRadius: 0.78,
      elongation: 1.25, relief: 0.075,
      palette: [0x527C3F, 0x789653, 0xA18C62, 0x647F45],
    ),
    MainGroundStyle.originalForest: null,
    MainGroundStyle.emeraldMeadow: MainGroundDetailProfile(
      patchCount: 42, minimumRadius: 0.58, maximumRadius: 1.22,
      elongation: 1.12, relief: 0.12,
      palette: [0x397D43, 0x4B9450, 0x63A85B, 0x347448],
    ),
    MainGroundStyle.layeredEarth: MainGroundDetailProfile(
      patchCount: 72, minimumRadius: 0.34, maximumRadius: 0.88,
      elongation: 2.45, relief: 0.16,
      palette: [0x76543A, 0x96704B, 0xB18A5D, 0x5F6940],
    ),
  };
}


/// Shape and detail budget for the main floating island.
/// The profile creates two shallow rock shelves before the cliff tapers away.
class MainIslandStyle {
  const MainIslandStyle._();

  static const List<List<double>> cliffProfile = <List<double>>[
    [-0.30, 1.004],
    [-0.58, 1.038],
    [-1.05, 1.058],
    [-1.75, 1.050],
    [-2.65, 1.022],
    [-3.35, 1.044],
    [-4.20, 1.018],
    [-5.80, 1.004],
    [-7.20, 0.995],
    [-8.00, 0.988],
    [-10.0, 0.970],
    [-12.0, 0.948],
    [-16.0, 0.920],
    [-19.0, 0.895],
    [-24.0, 0.830],
    [-27.0, 0.795],
    [-33.0, 0.700],
    [-38.0, 0.615],
    [-42.0, 0.520],
    [-46.0, 0.445],
    [-49.0, 0.380],
    [-53.0, 0.260],
    [-56.0, 0.190],
    [-58.0, 0.140],
  ];

  static const double cliffWobbleStartDepth = 2.2;
  static const double cliffWobbleMax = 0.13;
  static const double cliffBottomCapDrop = 0.45;
  static const double cliffWobbleDepthRate = 0.0048;
  static const double cliffLedgeVerticalVariation = 0.48;
  static const double cliffLedgeDepthRate = 0.009;

  static const int understoryClusterTarget = 22;
  static const int understoryAttemptLimit = 1800;
  static const double understorySpacing = 6.2;
  static const double understoryTreeClearance = 5.0;

  static const int leavesPerCluster = 3;
  static const int bloomEveryClusters = 4;
  static const int expectedBloomCount = 6;
  static const int maximumUnderstoryMeshes =
      understoryClusterTarget * leavesPerCluster + expectedBloomCount;
}

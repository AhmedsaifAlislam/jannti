/// Shape and detail budget for the main floating island.
/// The profile creates two shallow rock shelves before the cliff tapers away.
class MainIslandStyle {
  const MainIslandStyle._();

  static const List<List<double>> cliffProfile = <List<double>>[
    [-0.30, 1.004],
    [-0.58, 1.030],
    [-1.05, 1.045],
    [-1.75, 1.032],
    [-2.65, 1.020],
    [-3.35, 1.038],
    [-4.20, 1.020],
    [-5.80, 1.008],
    [-8.00, 0.988],
    [-10.0, 0.970],
    [-16.0, 0.920],
    [-24.0, 0.830],
    [-33.0, 0.700],
    [-42.0, 0.520],
    [-49.0, 0.380],
    [-53.0, 0.260],
    [-56.0, 0.190],
    [-58.0, 0.140],
  ];

  static const double cliffWobbleStartDepth = 4.0;
  static const double cliffWobbleMax = 0.085;
  static const double cliffBottomCapDrop = 0.45;
  static const double cliffWobbleDepthRate = 0.0042;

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

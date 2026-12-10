import 'dart:math' as math;

typedef ArchipelagoScreenSpot = ({
  double nx,
  double ny,
  double depthFactor,
});

typedef ArchipelagoWorldSpot = ({
  double x,
  double y,
  double z,
  double depth,
  double screenX,
  double screenY,
});

/// Deterministic camera projection shared by the scene and geometry tests.
class ArchipelagoLayout {
  ArchipelagoLayout._();

  static double aspectRatio(double width, double height) {
    if (!width.isFinite || !height.isFinite || width <= 0 || height <= 0) {
      throw ArgumentError('Viewport dimensions must be finite and positive.');
    }
    return (width / height).clamp(0.35, 2.4).toDouble();
  }

  static double verticalFov(double aspect) => aspect < 1.0 ? 56.0 : 44.0;

  static List<ArchipelagoWorldSpot> project({
    required (double, double, double) camera,
    required (double, double, double) target,
    required double width,
    required double height,
    required double homeDistance,
    required List<ArchipelagoScreenSpot> spots,
  }) {
    if (!homeDistance.isFinite || homeDistance <= 0) {
      throw ArgumentError.value(homeDistance, 'homeDistance');
    }
    final aspect = aspectRatio(width, height);
    final tanHalfFov = math.tan(verticalFov(aspect) * math.pi / 360.0);

    var fx = target.$1 - camera.$1;
    var fy = target.$2 - camera.$2;
    var fz = target.$3 - camera.$3;
    final forwardLength = math.sqrt(fx * fx + fy * fy + fz * fz);
    if (!forwardLength.isFinite || forwardLength < 1e-9) {
      throw ArgumentError('Camera position and target must be different.');
    }
    fx /= forwardLength;
    fy /= forwardLength;
    fz /= forwardLength;

    var rx = -fz;
    var rz = fx;
    final rightLength = math.sqrt(rx * rx + rz * rz);
    if (!rightLength.isFinite || rightLength < 1e-9) {
      throw ArgumentError('Camera direction cannot be parallel to world-up.');
    }
    rx /= rightLength;
    rz /= rightLength;

    const ry = 0.0;
    final ux = ry * fz - rz * fy;
    final uy = rz * fx - rx * fz;
    final uz = rx * fy - ry * fx;

    return spots.map((spot) {
      if (!spot.nx.isFinite ||
          !spot.ny.isFinite ||
          !spot.depthFactor.isFinite ||
          spot.nx.abs() > 1.0 ||
          spot.ny.abs() > 1.0 ||
          spot.depthFactor <= 0) {
        throw ArgumentError('Invalid archipelago screen anchor: $spot');
      }
      final depth = homeDistance * spot.depthFactor;
      final halfHeight = depth * tanHalfFov;
      final halfWidth = halfHeight * aspect;
      final ox = spot.nx * halfWidth;
      final oy = spot.ny * halfHeight;
      final x = camera.$1 + fx * depth + rx * ox + ux * oy;
      final y = camera.$2 + fy * depth + ry * ox + uy * oy;
      final z = camera.$3 + fz * depth + rz * ox + uz * oy;
      if (!x.isFinite || !y.isFinite || !z.isFinite) {
        throw StateError('Archipelago projection produced a non-finite point.');
      }
      final offsetX = x - camera.$1;
      final offsetY = y - camera.$2;
      final offsetZ = z - camera.$3;
      final projectedDepth = offsetX * fx + offsetY * fy + offsetZ * fz;
      final projectedX = (offsetX * rx + offsetZ * rz) /
          (projectedDepth * tanHalfFov * aspect);
      final projectedY = (offsetX * ux + offsetY * uy + offsetZ * uz) /
          (projectedDepth * tanHalfFov);
      return (
        x: x,
        y: y,
        z: z,
        depth: projectedDepth,
        screenX: projectedX,
        screenY: projectedY,
      );
    }).toList(growable: false);
  }
}

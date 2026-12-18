import 'dart:math' as math;

/// One ground vertex in mesh-local coordinates and transformed world XZ.
class GroundMeshVertex {
  final double x;
  final double y;
  final double z;
  final double u;
  final double v;
  final double worldX;
  final double worldZ;

  const GroundMeshVertex({
    required this.x,
    required this.y,
    required this.z,
    required this.u,
    required this.v,
    required this.worldX,
    required this.worldZ,
  });

  GroundMeshVertex midpoint(GroundMeshVertex other) => GroundMeshVertex(
        x: (x + other.x) * 0.5,
        y: (y + other.y) * 0.5,
        z: (z + other.z) * 0.5,
        u: (u + other.u) * 0.5,
        v: (v + other.v) * 0.5,
        worldX: (worldX + other.worldX) * 0.5,
        worldZ: (worldZ + other.worldZ) * 0.5,
      );
}

class GroundMeshTriangle {
  final GroundMeshVertex a;
  final GroundMeshVertex b;
  final GroundMeshVertex c;

  const GroundMeshTriangle(this.a, this.b, this.c);
}

class RiverGroundTessellationResult {
  final List<GroundMeshTriangle> triangles;
  final int refinedSourceTriangles;

  const RiverGroundTessellationResult({
    required this.triangles,
    required this.refinedSourceTriangles,
  });
}

/// Adaptive red subdivision for faces that can bridge the river transition.
///
/// Only triangles close enough to the water corridor are refined. All other
/// source faces pass through unchanged, keeping the added geometry local.
class RiverGroundTessellator {
  const RiverGroundTessellator._();

  static RiverGroundTessellationResult refine({
    required List<GroundMeshTriangle> triangles,
    required ({double distance, double radius}) Function(double x, double z)
        corridorQuery,
    double maximumEdgeLength = 1.25,
    int maximumDepth = 4,
  }) {
    if (!maximumEdgeLength.isFinite || maximumEdgeLength <= 0) {
      throw ArgumentError.value(maximumEdgeLength, 'maximumEdgeLength');
    }
    if (maximumDepth < 0 || maximumDepth > 8) {
      throw ArgumentError.value(maximumDepth, 'maximumDepth');
    }

    final output = <GroundMeshTriangle>[];
    var refinedSources = 0;

    double edgeLength(GroundMeshVertex a, GroundMeshVertex b) =>
        math.sqrt(
          math.pow(a.worldX - b.worldX, 2) +
              math.pow(a.worldZ - b.worldZ, 2),
        );

    void emit(GroundMeshTriangle triangle, int depth) {
      final a = triangle.a, b = triangle.b, c = triangle.c;
      final longest = math.max(
        edgeLength(a, b),
        math.max(edgeLength(b, c), edgeLength(c, a)),
      );
      final centerX = (a.worldX + b.worldX + c.worldX) / 3.0;
      final centerZ = (a.worldZ + b.worldZ + c.worldZ) / 3.0;
      final corridor = corridorQuery(centerX, centerZ);
      final nearCorridor = corridor.distance.isFinite &&
          corridor.radius.isFinite &&
          corridor.radius >= 0 &&
          corridor.distance <= corridor.radius + longest * 0.75;

      if (nearCorridor && longest > maximumEdgeLength &&
          depth < maximumDepth) {
        if (depth == 0) refinedSources++;
        final ab = a.midpoint(b);
        final bc = b.midpoint(c);
        final ca = c.midpoint(a);
        emit(GroundMeshTriangle(a, ab, ca), depth + 1);
        emit(GroundMeshTriangle(ab, b, bc), depth + 1);
        emit(GroundMeshTriangle(ca, bc, c), depth + 1);
        emit(GroundMeshTriangle(ab, bc, ca), depth + 1);
        return;
      }
      output.add(triangle);
    }

    for (final triangle in triangles) {
      emit(triangle, 0);
    }
    return RiverGroundTessellationResult(
      triangles: List<GroundMeshTriangle>.unmodifiable(output),
      refinedSourceTriangles: refinedSources,
    );
  }
}

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:jannti/three/river_ground_tessellator.dart';

GroundMeshVertex vertex(double x, double z, double u, double v) =>
    GroundMeshVertex(
      x: x,
      y: 0,
      z: z,
      u: u,
      v: v,
      worldX: x,
      worldZ: z,
    );

void main() {
  group('RiverGroundTessellator', () {
    test('refines only faces that can intersect the river influence band', () {
      final crossing = GroundMeshTriangle(
        vertex(-8, -1, 0, 0),
        vertex(8, -1, 1, 0),
        vertex(0, 8, 0.2, 1),
      );
      final distant = GroundMeshTriangle(
        vertex(20, 20, 0, 0),
        vertex(24, 20, 1, 0),
        vertex(20, 24, 0, 1),
      );

      final result = RiverGroundTessellator.refine(
        triangles: [crossing, distant],
        corridorQuery: (x, z) => (
          distance: x.abs() > 10 ? 100.0 : z.abs(),
          radius: 1.5,
        ),
        maximumEdgeLength: 1.25,
        maximumDepth: 4,
      );

      expect(result.refinedSourceTriangles, 1);
      expect(result.triangles.length, greaterThan(2));
      expect(result.triangles.last, same(distant));
      expect(
        result.triangles.any((triangle) =>
            [triangle.a, triangle.b, triangle.c].any(
              (point) => (point.u - 0.5).abs() < 1e-9,
            )),
        isTrue,
        reason: 'interpolated UV coordinates must survive subdivision',
      );
    });

    test('keeps the subdivision budget bounded by maximum depth', () {
      final triangle = GroundMeshTriangle(
        vertex(-40, -2, 0, 0),
        vertex(40, -2, 1, 0),
        vertex(0, 40, 0.5, 1),
      );
      final result = RiverGroundTessellator.refine(
        triangles: [triangle],
        corridorQuery: (x, z) => (distance: z.abs(), radius: 2.5),
        maximumEdgeLength: 0.75,
        maximumDepth: 3,
      );
      expect(result.refinedSourceTriangles, 1);
      expect(result.triangles.length, lessThanOrEqualTo(64));
      expect(result.triangles, isNotEmpty);
    });

    test('refines the complete terrain surface to a bounded edge length', () {
      final triangle = GroundMeshTriangle(
        vertex(0, 0, 0, 0),
        vertex(12, 0, 1, 0),
        vertex(0, 12, 0, 1),
      );
      final result = RiverGroundTessellator.refine(
        triangles: [triangle],
        corridorQuery: (_, _) => (distance: 0, radius: 100000),
        maximumEdgeLength: 4.5,
        maximumDepth: 4,
      );

      expect(result.refinedSourceTriangles, 1);
      expect(result.triangles.length, greaterThan(1));
      for (final face in result.triangles) {
        double edge(GroundMeshVertex a, GroundMeshVertex b) =>
            math.sqrt(math.pow(a.worldX - b.worldX, 2) +
                math.pow(a.worldZ - b.worldZ, 2));
        expect(edge(face.a, face.b), lessThanOrEqualTo(4.5 + 1e-9));
        expect(edge(face.b, face.c), lessThanOrEqualTo(4.5 + 1e-9));
        expect(edge(face.c, face.a), lessThanOrEqualTo(4.5 + 1e-9));
      }
    });

    test('rejects invalid subdivision limits', () {
      final triangle = GroundMeshTriangle(
        vertex(0, 0, 0, 0),
        vertex(1, 0, 1, 0),
        vertex(0, 1, 0, 1),
      );
      expect(
        () => RiverGroundTessellator.refine(
          triangles: [triangle],
          corridorQuery: (_, _) => (distance: 0, radius: 1),
          maximumEdgeLength: 0,
        ),
        throwsArgumentError,
      );
    });
  });
}

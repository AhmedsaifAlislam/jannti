import 'dart:math' as math;

import 'jannati_terrain_core.dart';

/// Geometry data for the tapered underside of the production island.
///
/// The upper ring is sampled from the exact Terrain Core boundary and height
/// field. Lower rings taper toward the underside. The final ring is explicitly
/// triangulated as a bottom cap, so the shell is a closed volume rather than
/// an open skirt that leaves the island hollow when viewed from below.
class JannatiTerrainShellData {
  const JannatiTerrainShellData({
    required this.positions,
    required this.colors,
    required this.indices,
    required this.boundaryCount,
    required this.ringCount,
    required this.bottomCapTriangleCount,
  });

  final List<double> positions;
  final List<double> colors;
  final List<int> indices;
  final int boundaryCount;
  final int ringCount;
  final int bottomCapTriangleCount;
}

class JannatiTerrainShell {
  JannatiTerrainShell._();

  static const List<(double, double)> _profile = [
    (0.00, 1.000),
    (0.07, 1.012),
    (0.18, 1.008),
    (0.32, 0.985),
    (0.49, 0.945),
    (0.67, 0.865),
    (0.84, 0.710),
    (1.00, 0.470),
  ];

  static JannatiTerrainShellData build(
    JannatiTerrainCore terrain, {
    double depth = 15.0,
  }) {
    if (!depth.isFinite || depth <= 0) {
      throw ArgumentError.value(depth, 'depth', 'Must be finite and positive');
    }
    final boundary = terrain.boundary;
    if (boundary.length < 3) {
      throw ArgumentError('Terrain boundary must contain at least 3 points');
    }
    final centerX = boundary.fold<double>(0, (sum, p) => sum + p[0]) /
        boundary.length;
    final centerZ = boundary.fold<double>(0, (sum, p) => sum + p[1]) /
        boundary.length;
    final positions = <double>[];
    final colors = <double>[];
    final indices = <int>[];

    for (var ring = 0; ring < _profile.length; ring++) {
      final (t, scale) = _profile[ring];
      for (final point in boundary) {
        final x = centerX + (point[0] - centerX) * scale;
        final z = centerZ + (point[1] - centerZ) * scale;
        final y = terrain.heightAt(point[0], point[1]) - depth * t;
        positions.addAll([x, y, z]);
        final angle = math.atan2(z - centerZ, x - centerX);
        final strata = math.sin(y * 1.65 + math.sin(angle * 5.0) * 0.55) * 0.045;
        final grain = math.sin(x * 0.73 + z * 0.91) * 0.022 +
            math.cos(x * 1.31 - z * 0.57) * 0.016;
        final shade = (0.66 - 0.34 * t + strata + grain)
            .clamp(0.0, 1.0);
        colors.addAll([
          (shade * 0.91).clamp(0.0, 1.0),
          (shade * 0.82).clamp(0.0, 1.0),
          (shade * 0.68).clamp(0.0, 1.0),
        ]);
      }
    }

    final count = boundary.length;
    for (var ring = 0; ring < _profile.length - 1; ring++) {
      for (var i = 0; i < count; i++) {
        final next = (i + 1) % count;
        final a = ring * count + i;
        final b = (ring + 1) * count + i;
        final c = ring * count + next;
        final d = (ring + 1) * count + next;
        indices.addAll([a, b, c, b, d, c]);
      }
    }

    // Close the tapered underside. Ear clipping handles concave island outlines
    // without the invalid outside-polygon triangles produced by a center fan.
    final bottomOffset = (_profile.length - 1) * count;
    final bottomPolygon = List<(double, double)>.generate(
      count,
      (i) => (
        positions[(bottomOffset + i) * 3],
        positions[(bottomOffset + i) * 3 + 2],
      ),
    );
    final capTriangles = _triangulateSimplePolygon(bottomPolygon);
    for (final triangle in capTriangles) {
      // The cap faces downward. Ear clipping returns counter-clockwise X/Z
      // triangles, whose 3D winding has a negative Y normal.
      indices.addAll([
        bottomOffset + triangle.$1,
        bottomOffset + triangle.$2,
        bottomOffset + triangle.$3,
      ]);
    }

    return JannatiTerrainShellData(
      positions: List.unmodifiable(positions),
      colors: List.unmodifiable(colors),
      indices: List.unmodifiable(indices),
      boundaryCount: count,
      ringCount: _profile.length,
      bottomCapTriangleCount: capTriangles.length,
    );
  }

  static List<(int, int, int)> _triangulateSimplePolygon(
    List<(double, double)> polygon,
  ) {
    if (polygon.length < 3) return const [];
    double cross((double, double) a, (double, double) b,
        (double, double) c) =>
      (b.$1 - a.$1) * (c.$2 - a.$2) -
      (b.$2 - a.$2) * (c.$1 - a.$1);

    var area = 0.0;
    for (var i = 0; i < polygon.length; i++) {
      final a = polygon[i];
      final b = polygon[(i + 1) % polygon.length];
      area += a.$1 * b.$2 - b.$1 * a.$2;
    }
    if (area.abs() < 1e-9) {
      throw ArgumentError('Terrain boundary has zero projected area');
    }

    final vertices = List<int>.generate(polygon.length, (i) => i);
    if (area < 0) vertices.setAll(0, vertices.reversed);
    final result = <(int, int, int)>[];

    bool insideTriangle(
      (double, double) p,
      (double, double) a,
      (double, double) b,
      (double, double) c,
    ) {
      const epsilon = 1e-9;
      final ab = cross(a, b, p);
      final bc = cross(b, c, p);
      final ca = cross(c, a, p);
      return ab >= -epsilon && bc >= -epsilon && ca >= -epsilon;
    }

    var guard = polygon.length * polygon.length;
    while (vertices.length > 3 && guard-- > 0) {
      var clipped = false;
      for (var i = 0; i < vertices.length; i++) {
        final prev = vertices[(i - 1 + vertices.length) % vertices.length];
        final current = vertices[i];
        final next = vertices[(i + 1) % vertices.length];
        final a = polygon[prev];
        final b = polygon[current];
        final c = polygon[next];
        if (cross(a, b, c) <= 1e-9) continue;

        var containsVertex = false;
        for (final candidate in vertices) {
          if (candidate == prev || candidate == current || candidate == next) {
            continue;
          }
          if (insideTriangle(polygon[candidate], a, b, c)) {
            containsVertex = true;
            break;
          }
        }
        if (containsVertex) continue;

        result.add((prev, current, next));
        vertices.removeAt(i);
        clipped = true;
        break;
      }
      if (!clipped) {
        throw ArgumentError(
          'Terrain boundary cannot be triangulated as a simple polygon',
        );
      }
    }
    if (vertices.length == 3) {
      result.add((vertices[0], vertices[1], vertices[2]));
    }
    return result;
  }
}

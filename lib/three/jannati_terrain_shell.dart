import 'dart:math' as math;

import 'jannati_terrain_core.dart';

/// Geometry data for the tapered underside of the production island.
///
/// The upper ring is sampled from the exact Terrain Core boundary and height
/// field. Lower rings taper toward the underside while descending, producing
/// a single continuous shell rather than disconnected cliff tiles.
class JannatiTerrainShellData {
  const JannatiTerrainShellData({
    required this.positions,
    required this.colors,
    required this.indices,
    required this.boundaryCount,
    required this.ringCount,
  });

  final List<double> positions;
  final List<double> colors;
  final List<int> indices;
  final int boundaryCount;
  final int ringCount;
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
        final shade = (0.66 - 0.34 * t).clamp(0.0, 1.0);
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

    return JannatiTerrainShellData(
      positions: List.unmodifiable(positions),
      colors: List.unmodifiable(colors),
      indices: List.unmodifiable(indices),
      boundaryCount: count,
      ringCount: _profile.length,
    );
  }
}

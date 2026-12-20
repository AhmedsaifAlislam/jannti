import 'dart:math' as math;

import 'jannati_terrain_core.dart';
import 'jannati_terrain_edit_layer.dart';

/// Geometry data for the tapered underside of the production island.
class JannatiTerrainShellData {
  const JannatiTerrainShellData({
    required this.positions,
    required this.colors,
    required this.indices,
    required this.boundaryCount,
    required this.boundaryVertexIndices,
    required this.ringCount,
    required this.bottomCapTriangleCount,
  });

  final List<double> positions;
  final List<double> colors;
  final List<int> indices;

  /// Number of vertices in the tessellated Terrain Core perimeter.
  final int boundaryCount;

  /// Ordered indices into Terrain Core mesh.vertices for the exact top seam.
  final List<int> boundaryVertexIndices;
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
    JannatiTerrainEditLayer? edits,
    double depth = 15.0,
  }) {
    if (!depth.isFinite || depth <= 0) {
      throw ArgumentError.value(depth, 'depth', 'Must be finite and positive');
    }

    // Do not reconstruct the top seam from the coarse authored outline.
    // Extract the actual one-sided edges from the tessellated Terrain Core
    // triangles, so every top-shell vertex is an existing terrain vertex.
    final perimeter = _orderedTerrainBoundary(terrain);
    if (perimeter.length < 3) {
      throw StateError('Terrain Core mesh has no valid closed perimeter');
    }

    final boundaryPoints = perimeter.map((index) {
      final vertex = terrain.mesh.vertices[index];
      final editedHeight = edits?.heightAt(vertex.x, vertex.z);
      if (editedHeight == null) return vertex;
      return JannatiTerrainVertex(
        x: vertex.x,
        y: editedHeight,
        z: vertex.z,
        normalX: vertex.normalX,
        normalY: vertex.normalY,
        normalZ: vertex.normalZ,
      );
    }).toList(growable: false);
    final centerX = boundaryPoints.fold<double>(0, (sum, p) => sum + p.x) /
        boundaryPoints.length;
    final centerZ = boundaryPoints.fold<double>(0, (sum, p) => sum + p.z) /
        boundaryPoints.length;
    final positions = <double>[];
    final colors = <double>[];
    final indices = <int>[];

    for (var ring = 0; ring < _profile.length; ring++) {
      final (t, scale) = _profile[ring];
      for (final point in boundaryPoints) {
        final x = centerX + (point.x - centerX) * scale;
        final z = centerZ + (point.z - centerZ) * scale;
        final y = point.y - depth * t;
        positions.addAll([x, y, z]);

        final angle = math.atan2(z - centerZ, x - centerX);
        final strata =
            math.sin(y * 1.65 + math.sin(angle * 5.0) * 0.55) * 0.045;
        final grain = math.sin(x * 0.73 + z * 0.91) * 0.022 +
            math.cos(x * 1.31 - z * 0.57) * 0.016;
        final shade = (0.66 - 0.34 * t + strata + grain).clamp(0.0, 1.0);
        colors.addAll([
          (shade * 0.91).clamp(0.0, 1.0),
          (shade * 0.82).clamp(0.0, 1.0),
          (shade * 0.68).clamp(0.0, 1.0),
        ]);
      }
    }

    final count = boundaryPoints.length;
    for (var ring = 0; ring < _profile.length - 1; ring++) {
      for (var i = 0; i < count; i++) {
        final next = (i + 1) % count;
        final a = ring * count + i;
        final b = (ring + 1) * count + i;
        final c = ring * count + next;
        final d = (ring + 1) * count + next;

        // Perimeter is counter-clockwise in X/Z. Reverse the side winding so
        // the shell normals face outward rather than into the island volume.
        indices.addAll([a, c, b, c, d, b]);
      }
    }

    // Close the tapered underside using the same tessellated perimeter.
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
      // Counter-clockwise X/Z winding produces a downward-facing Y normal.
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
      boundaryVertexIndices: List.unmodifiable(perimeter),
      ringCount: _profile.length,
      bottomCapTriangleCount: capTriangles.length,
    );
  }

  static List<int> _orderedTerrainBoundary(JannatiTerrainCore terrain) {
    final edgeCounts = <String, int>{};
    final edgeVertices = <String, (int, int)>{};

    void addEdge(int first, int second) {
      final low = first < second ? first : second;
      final high = first < second ? second : first;
      final key = '$low:$high';
      edgeCounts.update(key, (count) => count + 1, ifAbsent: () => 1);
      edgeVertices[key] = (low, high);
    }

    for (final triangle in terrain.mesh.triangles) {
      addEdge(triangle.a, triangle.b);
      addEdge(triangle.b, triangle.c);
      addEdge(triangle.c, triangle.a);
    }

    final adjacency = <int, List<int>>{};
    for (final entry in edgeCounts.entries) {
      if (entry.value > 2) {
        throw StateError('Terrain Core contains a non-manifold mesh edge');
      }
      if (entry.value != 1) continue;
      final (a, b) = edgeVertices[entry.key]!;
      (adjacency[a] ??= <int>[]).add(b);
      (adjacency[b] ??= <int>[]).add(a);
    }
    if (adjacency.length < 3 ||
        adjacency.values.any((neighbors) => neighbors.length != 2)) {
      throw StateError('Terrain Core perimeter is not one closed boundary');
    }

    int compareVertices(int a, int b) {
      final va = terrain.mesh.vertices[a];
      final vb = terrain.mesh.vertices[b];
      final x = va.x.compareTo(vb.x);
      return x != 0 ? x : va.z.compareTo(vb.z);
    }

    final start = adjacency.keys.reduce(
      (a, b) => compareVertices(a, b) <= 0 ? a : b,
    );
    final ordered = <int>[start];
    var previous = -1;
    var current = start;

    while (ordered.length <= adjacency.length) {
      final neighbors = adjacency[current]!..sort(compareVertices);
      final next = neighbors.firstWhere(
        (candidate) => candidate != previous,
        orElse: () => -1,
      );
      if (next < 0 || next == start) break;
      if (ordered.contains(next)) {
        throw StateError('Terrain Core perimeter contains a repeated vertex');
      }
      ordered.add(next);
      previous = current;
      current = next;
    }

    if (ordered.length != adjacency.length ||
        !adjacency[ordered.last]!.contains(start)) {
      throw StateError('Terrain Core perimeter could not be ordered as a loop');
    }

    var area = 0.0;
    for (var i = 0; i < ordered.length; i++) {
      final a = terrain.mesh.vertices[ordered[i]];
      final b = terrain.mesh.vertices[ordered[(i + 1) % ordered.length]];
      area += a.x * b.z - b.x * a.z;
    }
    if (area.abs() < 1e-9) {
      throw StateError('Terrain Core perimeter has zero projected area');
    }
    if (area < 0) ordered.setRange(0, ordered.length, ordered.reversed);
    return ordered;
  }

  static List<(int, int, int)> _triangulateSimplePolygon(
    List<(double, double)> polygon,
  ) {
    if (polygon.length < 3) return const [];
    double cross(
      (double, double) a,
      (double, double) b,
      (double, double) c,
    ) =>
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
    if (area < 0) vertices.setRange(0, vertices.length, vertices.reversed);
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

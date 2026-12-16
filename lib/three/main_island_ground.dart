import 'dart:math' as math;

/// Semantic classification retained from the source GLB that produced a face.
enum MainIslandGroundKind { meadow, path }

/// One coherent result from the rendered ground surface.
class MainIslandGroundSample {
  final double height;
  final double normalX;
  final double normalY;
  final double normalZ;
  final MainIslandGroundKind kind;

  const MainIslandGroundSample({
    required this.height,
    required this.normalX,
    required this.normalY,
    required this.normalZ,
    required this.kind,
  });

  double get slopeRadians =>
      math.acos(normalY.clamp(-1.0, 1.0).toDouble());
}

/// One transformed triangle from the rendered meadow/path GLB geometry.
class MainIslandGroundTriangle {
  final double ax, ay, az;
  final double bx, by, bz;
  final double cx, cy, cz;

  final MainIslandGroundKind kind;

  const MainIslandGroundTriangle(
    this.ax, this.ay, this.az,
    this.bx, this.by, this.bz,
    this.cx, this.cy, this.cz, {
    this.kind = MainIslandGroundKind.meadow,
  });

  /// Absolute cosine between the triangle normal and the world-up axis.
  /// A value near zero describes a wall/edge, not a walkable ground face.
  double get upDot {
    final abX = bx - ax;
    final abY = by - ay;
    final abZ = bz - az;
    final acX = cx - ax;
    final acY = cy - ay;
    final acZ = cz - az;
    final normalX = abY * acZ - abZ * acY;
    final normalY = abZ * acX - abX * acZ;
    final normalZ = abX * acY - abY * acX;
    final length = math.sqrt(
      normalX * normalX + normalY * normalY + normalZ * normalZ,
    );
    if (!length.isFinite || length <= 1e-12) return 0;
    return (normalY.abs() / length).clamp(0.0, 1.0).toDouble();
  }
}

/// Polygon containment plus exact piecewise-planar sampling of the imported
/// meadow surface. A small spatial hash avoids scanning every triangle for
/// every planted object.
class MainIslandGroundCoverage {
  final int expectedSamples;
  final int coveredSamples;
  final double? minimumHeight;
  final double? maximumHeight;
  final int shellEdgeUncoveredSamples;
  final int interiorUncoveredSamples;

  const MainIslandGroundCoverage({
    required this.expectedSamples,
    required this.coveredSamples,
    required this.minimumHeight,
    required this.maximumHeight,
    required this.shellEdgeUncoveredSamples,
    required this.interiorUncoveredSamples,
  });

  int get uncoveredSamples => expectedSamples - coveredSamples;
  double get coverageRatio => expectedSamples == 0
      ? 1.0
      : coveredSamples / expectedSamples;
}


class _MainIslandGroundEdge {
  final double ax, az, bx, bz;
  const _MainIslandGroundEdge(this.ax, this.az, this.bx, this.bz);
}

class MainIslandGroundSurface {
  final List<List<double>> outline;
  final double cellSize;
  final double minimumUpDot;
  final Map<String, List<MainIslandGroundTriangle>> _cells =
      <String, List<MainIslandGroundTriangle>>{};
  final List<MainIslandGroundTriangle> _walkableTriangles =
      <MainIslandGroundTriangle>[];
  final List<_MainIslandGroundEdge> _walkableBoundaryEdges =
      <_MainIslandGroundEdge>[];

  MainIslandGroundSurface({
    required List<List<double>> outline,
    required Iterable<MainIslandGroundTriangle> triangles,
    this.cellSize = 4.0,
    this.minimumUpDot = 0.12,
  }) : outline = List<List<double>>.unmodifiable(
         outline.map((point) => List<double>.unmodifiable(point)),
       ) {
    if (!minimumUpDot.isFinite || minimumUpDot < 0 || minimumUpDot > 1) {
      throw ArgumentError.value(
        minimumUpDot,
        'minimumUpDot',
        'must be finite and between 0 and 1',
      );
    }
    for (final triangle in triangles) {
      // Keep gently sloped terrain; reject vertical cliff/side faces that
      // happen to project onto the XZ plane and could win the max-height test.
      if (triangle.upDot < minimumUpDot) continue;
      _walkableTriangles.add(triangle);
      final minX = math.min(triangle.ax, math.min(triangle.bx, triangle.cx));
      final maxX = math.max(triangle.ax, math.max(triangle.bx, triangle.cx));
      final minZ = math.min(triangle.az, math.min(triangle.bz, triangle.cz));
      final maxZ = math.max(triangle.az, math.max(triangle.bz, triangle.cz));
      final minCellX = (minX / cellSize).floor();
      final maxCellX = (maxX / cellSize).floor();
      final minCellZ = (minZ / cellSize).floor();
      final maxCellZ = (maxZ / cellSize).floor();
      // Degenerate or unexpectedly huge triangles must not explode the index.
      if ((maxCellX - minCellX + 1) * (maxCellZ - minCellZ + 1) > 256) {
        continue;
      }
      for (var x = minCellX; x <= maxCellX; x++) {
        for (var z = minCellZ; z <= maxCellZ; z++) {
          _cells.putIfAbsent(_key(x, z), () => <MainIslandGroundTriangle>[])
              .add(triangle);
        }
      }
    }
    _buildWalkableBoundaryEdges(_walkableTriangles);
  }

  void _buildWalkableBoundaryEdges(Iterable<MainIslandGroundTriangle> triangles) {
    String vertexKey(double x, double z) =>
        '${x.toStringAsFixed(4)},${z.toStringAsFixed(4)}';
    String edgeKey(String a, String b) => a.compareTo(b) <= 0 ? '$a|$b' : '$b|$a';
    final seenTriangles = <String>{};
    final edgeCounts = <String, int>{};
    final edges = <String, _MainIslandGroundEdge>{};
    void addEdge(double ax, double az, double bx, double bz) {
      final a = vertexKey(ax, az), b = vertexKey(bx, bz);
      final key = edgeKey(a, b);
      edgeCounts.update(key, (count) => count + 1, ifAbsent: () => 1);
      edges.putIfAbsent(key, () => _MainIslandGroundEdge(ax, az, bx, bz));
    }

    for (final t in triangles) {
      if (t.upDot < minimumUpDot) continue;
      final vertices = <String>[
        vertexKey(t.ax, t.az), vertexKey(t.bx, t.bz), vertexKey(t.cx, t.cz),
      ]..sort();
      if (!seenTriangles.add(vertices.join('|'))) continue;
      addEdge(t.ax, t.az, t.bx, t.bz);
      addEdge(t.bx, t.bz, t.cx, t.cz);
      addEdge(t.cx, t.cz, t.ax, t.az);
    }
    for (final entry in edgeCounts.entries) {
      if (entry.value == 1) _walkableBoundaryEdges.add(edges[entry.key]!);
    }
  }

  static String _key(int x, int z) => '$x:$z';

  /// Shortest XZ distance from a sample to the supplied polygon perimeter.
  static double distanceToBoundary(List<List<double>> polygon, double x, double z) {
    if (polygon.length < 2 || !x.isFinite || !z.isFinite) return double.infinity;
    var nearest = double.infinity;
    for (var i = 0; i < polygon.length; i++) {
      final a = polygon[i], b = polygon[(i + 1) % polygon.length];
      final dx = b[0] - a[0], dz = b[1] - a[1];
      final lengthSquared = dx * dx + dz * dz;
      final t = lengthSquared <= 1e-12 ? 0.0 :
          (((x-a[0])*dx + (z-a[1])*dz)/lengthSquared).clamp(0.0,1.0).toDouble();
      final px = a[0] + t*dx, pz = a[1] + t*dz;
      final distance = math.sqrt((x-px)*(x-px) + (z-pz)*(z-pz));
      if (distance < nearest) nearest = distance;
    }
    return nearest;
  }

  static bool containsPoint(
    List<List<double>> polygon,
    double x,
    double z, {
    double edgeTolerance = 1e-5,
  }) {
    if (polygon.length < 3 || !x.isFinite || !z.isFinite) return false;
    var inside = false;
    for (var i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
      final ax = polygon[j][0];
      final az = polygon[j][1];
      final bx = polygon[i][0];
      final bz = polygon[i][1];
      final dx = bx - ax;
      final dz = bz - az;
      final lengthSquared = dx * dx + dz * dz;
      if (lengthSquared > 0) {
        final cross = (x - ax) * dz - (z - az) * dx;
        final dot = (x - ax) * dx + (z - az) * dz;
        if (cross.abs() <= edgeTolerance &&
            dot >= -edgeTolerance &&
            dot <= lengthSquared + edgeTolerance) {
          return true;
        }
      }
      if ((az > z) != (bz > z)) {
        final crossingX = ax + (bx - ax) * (z - az) / (bz - az);
        if (x < crossingX) inside = !inside;
      }
    }
    return inside;
  }

  bool contains(double x, double z) => containsPoint(outline, x, z);

  /// Closest point and source edge on the external boundary of the walkable
  /// triangle union. Shared triangulation edges are excluded.
  ({double distance, double ax, double az, double bx, double bz,
    double x, double z})? nearestWalkableBoundaryPoint(double x, double z) {
    if (!x.isFinite || !z.isFinite || _walkableBoundaryEdges.isEmpty) {
      return null;
    }
    var nearest = double.infinity;
    ({double distance, double ax, double az, double bx, double bz,
      double x, double z})? result;
    for (final edge in _walkableBoundaryEdges) {
      final dx = edge.bx - edge.ax, dz = edge.bz - edge.az;
      final lengthSquared = dx * dx + dz * dz;
      final t = lengthSquared <= 1e-12 ? 0.0 :
          (((x - edge.ax) * dx + (z - edge.az) * dz) / lengthSquared)
              .clamp(0.0, 1.0).toDouble();
      final px = edge.ax + t * dx, pz = edge.az + t * dz;
      final distance = math.sqrt((x - px) * (x - px) + (z - pz) * (z - pz));
      if (distance < nearest) {
        nearest = distance;
        result = (
          distance: distance,
          ax: edge.ax, az: edge.az, bx: edge.bx, bz: edge.bz,
          x: px, z: pz,
        );
      }
    }
    return result;
  }

  /// Shortest XZ distance from a sample to the external walkable boundary.
  double distanceToWalkableBoundary(double x, double z) =>
      nearestWalkableBoundaryPoint(x, z)?.distance ?? double.infinity;

  static double _distanceToSegment(
    double x, double z, double ax, double az, double bx, double bz,
  ) {
    final dx = bx - ax, dz = bz - az;
    final lengthSquared = dx * dx + dz * dz;
    final t = lengthSquared <= 1e-12 ? 0.0 :
        (((x - ax) * dx + (z - az) * dz) / lengthSquared)
            .clamp(0.0, 1.0).toDouble();
    final px = ax + t * dx, pz = az + t * dz;
    return math.sqrt((x - px) * (x - px) + (z - pz) * (z - pz));
  }

  /// Returns the highest rendered surface sample at a world-space point.
  /// Height, normal and semantic kind always come from the same winning face.
  MainIslandGroundSample? sampleAt(double x, double z) {
    if (!x.isFinite || !z.isFinite || !contains(x, z)) return null;
    final candidates = _cells[_key((x / cellSize).floor(), (z / cellSize).floor())];
    if (candidates == null) return null;

    MainIslandGroundSample? highest;
    for (final t in candidates) {
      final denominator =
          (t.bz - t.cz) * (t.ax - t.cx) +
          (t.cx - t.bx) * (t.az - t.cz);
      if (denominator.abs() < 1e-10) continue;
      final wa = ((t.bz - t.cz) * (x - t.cx) +
              (t.cx - t.bx) * (z - t.cz)) /
          denominator;
      final wb = ((t.cz - t.az) * (x - t.cx) +
              (t.ax - t.cx) * (z - t.cz)) /
          denominator;
      final wc = 1.0 - wa - wb;
      if (wa < -1e-5 || wb < -1e-5 || wc < -1e-5) continue;
      final y = wa * t.ay + wb * t.by + wc * t.cy;
      if (!y.isFinite || (highest != null && y <= highest.height)) continue;

      final abX = t.bx - t.ax, abY = t.by - t.ay, abZ = t.bz - t.az;
      final acX = t.cx - t.ax, acY = t.cy - t.ay, acZ = t.cz - t.az;
      var nx = abY * acZ - abZ * acY;
      var ny = abZ * acX - abX * acZ;
      var nz = abX * acY - abY * acX;
      final length = math.sqrt(nx * nx + ny * ny + nz * nz);
      if (!length.isFinite || length <= 1e-12) continue;
      nx /= length;
      ny /= length;
      nz /= length;
      if (ny < 0) {
        nx = -nx;
        ny = -ny;
        nz = -nz;
      }
      highest = MainIslandGroundSample(
        height: y,
        normalX: nx,
        normalY: ny,
        normalZ: nz,
        kind: t.kind,
      );
    }
    return highest;
  }

  /// Compatibility accessor; all new placement code should consume sampleAt.
  double? heightAt(double x, double z) => sampleAt(x, z)?.height;

  MainIslandGroundKind? kindAt(double x, double z) => sampleAt(x, z)?.kind;
  (double, double, double)? normalAt(double x, double z) {
    final sample = sampleAt(x, z);
    return sample == null
        ? null
        : (sample.normalX, sample.normalY, sample.normalZ);
  }

  /// Samples the real perimeter on a regular grid. [include] excludes known
  /// intentional voids such as lakes, mountain footprints and the river.
  MainIslandGroundCoverage auditCoverage({
    required bool Function(double x, double z) include,
    double step = 2.5,
    double shellEdgeTolerance = 5.0,
    void Function(double x, double z)? onUncovered,
  }) {
    if (step <= 0 || !step.isFinite) {
      throw ArgumentError.value(step, "step", "must be finite and positive");
    }
    if (shellEdgeTolerance < 0 || !shellEdgeTolerance.isFinite) {
      throw ArgumentError.value(shellEdgeTolerance, "shellEdgeTolerance",
          "must be finite and non-negative");
    }
    if (outline.isEmpty) {
      return const MainIslandGroundCoverage(
        expectedSamples: 0,
        coveredSamples: 0,
        minimumHeight: null,
        maximumHeight: null,
        shellEdgeUncoveredSamples: 0,
        interiorUncoveredSamples: 0,
      );
    }
    final minX = outline.map((point) => point[0]).reduce((a, b) => a < b ? a : b);
    final maxX = outline.map((point) => point[0]).reduce((a, b) => a > b ? a : b);
    final minZ = outline.map((point) => point[1]).reduce((a, b) => a < b ? a : b);
    final maxZ = outline.map((point) => point[1]).reduce((a, b) => a > b ? a : b);
    var expected = 0;
    var covered = 0;
    var shellEdgeUncovered = 0;
    var interiorUncovered = 0;
    double? minY;
    double? maxY;
    for (var x = minX; x <= maxX; x += step) {
      for (var z = minZ; z <= maxZ; z += step) {
        if (!contains(x, z) || !include(x, z)) continue;
        expected++;
        final y = heightAt(x, z);
        if (y == null) {
          if (distanceToBoundary(outline, x, z) <= shellEdgeTolerance) {
            shellEdgeUncovered++;
          } else {
            interiorUncovered++;
          }
          onUncovered?.call(x, z);
          continue;
        }
        covered++;
        if (minY == null || y < minY) minY = y;
        if (maxY == null || y > maxY) maxY = y;
      }
    }
    return MainIslandGroundCoverage(
      expectedSamples: expected,
      coveredSamples: covered,
      minimumHeight: minY,
      maximumHeight: maxY,
      shellEdgeUncoveredSamples: shellEdgeUncovered,
      interiorUncoveredSamples: interiorUncovered,
    );
  }

  int get indexedCellCount => _cells.length;
  int get indexedTriangleCount =>
      _cells.values.fold<int>(0, (sum, bucket) => sum + bucket.length);
}

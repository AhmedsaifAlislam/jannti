import 'dart:math' as math;

import 'celestial_river_route.dart';

/// Deterministic, world-space height offsets for the main-island terrain.
///
/// The profile is deliberately non-destructive: it only displaces the existing
/// meadow/path meshes. Their footprints, transforms, materials and placement
/// remain the active source until a later geometry-generation stage is approved.
class MainIslandTerrainProfile {
  final List<List<double>> outline;
  final int seed;
  final double broadAmplitude;
  final double mediumAmplitude;
  final double fineAmplitude;
  final double coastDrop;
  final double coastWidth;
  final double riverChannelDepth;
  final double riverChannelHalfWidth;
  final double riverChannelFadeWidth;
  final double lookupCellSize;
  final bool useLookupGrid;
  late final _TerrainOffsetGrid? _lookupGrid;

  MainIslandTerrainProfile({
    required List<List<double>> outline,
    this.seed = 0x4A414E,
    this.broadAmplitude = 1.45,
    this.mediumAmplitude = 0.58,
    this.fineAmplitude = 0.12,
    this.coastDrop = 0.52,
    this.coastWidth = 9.5,
    this.riverChannelDepth = 2.50,
    this.riverChannelHalfWidth = 1.80,
    this.riverChannelFadeWidth = 2.70,
    this.lookupCellSize = 1.5,
    this.useLookupGrid = true,
  }) : outline = List<List<double>>.unmodifiable(
         outline.map((point) => List<double>.unmodifiable(point)),
       ) {
    for (final value in [
      broadAmplitude, mediumAmplitude, fineAmplitude, coastDrop, coastWidth,
      riverChannelDepth, riverChannelHalfWidth, riverChannelFadeWidth,
    ]) {
      if (!value.isFinite || value < 0) {
        throw ArgumentError.value(value, 'profile parameter',
            'must be finite and non-negative');
      }
    }
    if (riverChannelHalfWidth <= 0 || riverChannelFadeWidth <= 0) {
      throw ArgumentError('river channel widths must be positive');
    }
    if (coastWidth <= 0) {
      throw ArgumentError.value(coastWidth, 'coastWidth',
          'must be finite and positive');
    }
    if (!lookupCellSize.isFinite || lookupCellSize <= 0) {
      throw ArgumentError.value(lookupCellSize, 'lookupCellSize',
          'must be finite and positive');
    }
    _lookupGrid = useLookupGrid && this.outline.length >= 3
        ? _buildLookupGrid()
        : null;
  }

  /// Signed distance to the island perimeter; positive is inside.
  double signedDistanceAt(double x, double z) {
    if (!x.isFinite || !z.isFinite || outline.length < 3) {
      return double.negativeInfinity;
    }
    var nearestSquared = double.infinity;
    var inside = false;
    var onBoundary = false;
    // Compute exact nearest-edge distance and ray-crossing parity in one pass.
    for (var i = 0, j = outline.length - 1; i < outline.length; j = i++) {
      final a = outline[j];
      final b = outline[i];
      final dx = b[0] - a[0];
      final dz = b[1] - a[1];
      final lengthSquared = dx * dx + dz * dz;
      final t = lengthSquared <= 1e-12
          ? 0.0
          : (((x - a[0]) * dx + (z - a[1]) * dz) / lengthSquared)
              .clamp(0.0, 1.0).toDouble();
      final px = a[0] + t * dx;
      final pz = a[1] + t * dz;
      final offsetX = x - px;
      final offsetZ = z - pz;
      final distanceSquared = offsetX * offsetX + offsetZ * offsetZ;
      if (distanceSquared < nearestSquared) nearestSquared = distanceSquared;
      if (lengthSquared > 0) {
        final cross = (x - a[0]) * dz - (z - a[1]) * dx;
        final dot = (x - a[0]) * dx + (z - a[1]) * dz;
        if (cross.abs() <= 1e-5 &&
            dot >= -1e-5 &&
            dot <= lengthSquared + 1e-5) {
          onBoundary = true;
        }
      }
      if ((a[1] > z) != (b[1] > z)) {
        final crossingX = a[0] + (z - a[1]) * dx / dz;
        if (x < crossingX) inside = !inside;
      }
    }
    final nearest = math.sqrt(nearestSquared);
    return (inside || onBoundary) ? nearest : -nearest;
  }

  /// Coast depression is smooth on both sides of the signed boundary.
  double coastOffsetAt(double x, double z) {
    final distance = signedDistanceAt(x, z).abs();
    if (!distance.isFinite) return 0;
    return -coastDrop * math.exp(-distance / coastWidth);
  }

  /// Broad rolling terrain plus restrained medium/fine variation.
  ///
  /// Existing path geometry receives a reduced amplitude so it remains legible
  /// and walkable while following the same large-scale landform.
  double heightOffsetAt(
    double x,
    double z, {
    bool path = false,
  }) {
    if (!x.isFinite || !z.isFinite) return 0;
    return _lookupGrid?.sample(x, z, path: path) ??
        _heightOffsetExact(x, z, path: path);
  }

  /// Exact reference implementation retained for out-of-grid queries and tests.
  double _heightOffsetExact(double x, double z, {bool path = false}) {
    final signedDistance = signedDistanceAt(x, z);
    if (!signedDistance.isFinite) return 0;

    final broad = _valueNoise(x * 0.018, z * 0.018) * broadAmplitude;
    final medium = _valueNoise(x * 0.047 + 19.3, z * 0.047 - 13.7) *
        mediumAmplitude;
    final fine = _valueNoise(x * 0.11 - 7.1, z * 0.11 + 31.9) *
        fineAmplitude;
    final interiorWeight = _smoothstep(-6.0, 18.0, signedDistance);
    // Paths share the exact coast and broad landform with the meadow. Only
    // medium/fine breakup is attenuated, preventing a raised strip or a
    // visually flat ribbon where the path crosses rolling terrain.
    final relief = (path
            ? broad + medium * 0.45 + fine * 0.18
            : broad + medium + fine) *
        interiorWeight;
    final coast = -coastDrop * math.exp(-signedDistance.abs() / coastWidth);
    // Keep the river corridor below its fixed water plane. Without this
    // coordinated cut, stronger rolling terrain can rise through the water
    // ribbon and visually bury sections of the river.
    final riverDistance = path
        ? double.infinity
        : kCelestialRiverRoute.distanceTo(x, z);
    final riverFade = _smoothstep(
      riverChannelHalfWidth,
      riverChannelHalfWidth + riverChannelFadeWidth,
      riverDistance,
    );
    final riverCut = -riverChannelDepth * (1.0 - riverFade);
    return coast + relief + riverCut;
  }

  _TerrainOffsetGrid _buildLookupGrid() {
    final minX = outline.map((point) => point[0]).reduce(math.min);
    final maxX = outline.map((point) => point[0]).reduce(math.max);
    final minZ = outline.map((point) => point[1]).reduce(math.min);
    final maxZ = outline.map((point) => point[1]).reduce(math.max);
    final columns = ((maxX - minX) / lookupCellSize).ceil() + 1;
    final rows = ((maxZ - minZ) / lookupCellSize).ceil() + 1;
    final values = List<double>.filled(columns * rows, 0);
    final pathValues = List<double>.filled(columns * rows, 0);
    for (var row = 0; row < rows; row++) {
      final z = minZ + row * lookupCellSize;
      for (var column = 0; column < columns; column++) {
        final x = minX + column * lookupCellSize;
        final index = row * columns + column;
        values[index] = _heightOffsetExact(x, z);
        pathValues[index] = _heightOffsetExact(x, z, path: true);
      }
    }
    return _TerrainOffsetGrid(
      minX: minX,
      maxX: maxX,
      minZ: minZ,
      maxZ: maxZ,
      cellSize: lookupCellSize,
      columns: columns,
      rows: rows,
      values: values,
      pathValues: pathValues,
    );
  }

  double _valueNoise(double x, double z) {
    final x0 = x.floor();
    final z0 = z.floor();
    final tx = _fade(x - x0);
    final tz = _fade(z - z0);
    final a = _hash(x0, z0);
    final b = _hash(x0 + 1, z0);
    final c = _hash(x0, z0 + 1);
    final d = _hash(x0 + 1, z0 + 1);
    final top = _lerp(a, b, tx);
    final bottom = _lerp(c, d, tx);
    return _lerp(top, bottom, tz);
  }

  double _hash(int x, int z) {
    var value = (x * 374761393 + z * 668265263 + seed * 1442695041) &
        0x7fffffff;
    value = ((value ^ (value >> 13)) * 1274126177) & 0x7fffffff;
    value ^= value >> 16;
    return (value / 0x7fffffff) * 2.0 - 1.0;
  }

  double _fade(double value) =>
      value * value * value * (value * (value * 6 - 15) + 10);

  double _smoothstep(double edge0, double edge1, double value) {
    final t = ((value - edge0) / (edge1 - edge0))
        .clamp(0.0, 1.0).toDouble();
    return t * t * (3.0 - 2.0 * t);
  }

  double _lerp(double a, double b, double t) => a + (b - a) * t;
}


/// Compact bilinear height-offset cache. The exact profile is evaluated only
/// at grid nodes; mesh vertices use four cached samples instead of scanning
/// every island-outline edge independently.
class _TerrainOffsetGrid {
  final double minX, maxX, minZ, maxZ, cellSize;
  final int columns, rows;
  final List<double> values;
  final List<double> pathValues;

  const _TerrainOffsetGrid({
    required this.minX,
    required this.maxX,
    required this.minZ,
    required this.maxZ,
    required this.cellSize,
    required this.columns,
    required this.rows,
    required this.values,
    required this.pathValues,
  });

  double? sample(double x, double z, {bool path = false}) {
    if (x < minX || x > maxX || z < minZ || z > maxZ ||
        columns < 2 || rows < 2) {
      return null;
    }
    final gridX = (x - minX) / cellSize;
    final gridZ = (z - minZ) / cellSize;
    final ix = gridX.floor().clamp(0, columns - 2);
    final iz = gridZ.floor().clamp(0, rows - 2);
    final tx = (gridX - ix).clamp(0.0, 1.0).toDouble();
    final tz = (gridZ - iz).clamp(0.0, 1.0).toDouble();
    final source = path ? pathValues : values;
    final a = _lerp(
      source[iz * columns + ix],
      source[iz * columns + ix + 1],
      tx,
    );
    final b = _lerp(
      source[(iz + 1) * columns + ix],
      source[(iz + 1) * columns + ix + 1],
      tx,
    );
    return _lerp(a, b, tz);
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;
}

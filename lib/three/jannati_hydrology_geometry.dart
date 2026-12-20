import 'package:flutter_gl_flutterflow/flutter_gl.dart' show Float32Array;
import 'package:three_dart_flutterflow/three_dart.dart' as three;

import 'celestial_river_route.dart';
import 'jannati_hydrology_profile.dart';

/// Builds terrain-following basin substrate beneath the authored liquid assets.
/// Every emitted vertex is sampled from the same Terrain Core used by the meadow.
class JannatiHydrologyGeometry {
  JannatiHydrologyGeometry._();

  static three.Group buildLakeBasins(
    JannatiHydrologyProfile hydrology, {
    int radialSegments = 12,
    int angularSegments = 64,
  }) {
    if (radialSegments < 2 || angularSegments < 8) {
      throw ArgumentError('Lake basin tessellation is too small');
    }
    final group = three.Group();
    final material = three.MeshPhongMaterial({
      'color': 0x52634A,
      'specular': 0x202820,
      'shininess': 7,
      'flatShading': false,
      'side': three.DoubleSide,
    });

    group.add(_buildRiverChannel(hydrology, material));

    for (var lakeIndex = 0; lakeIndex < hydrology.lakes.length; lakeIndex++) {
      final lake = hydrology.lakes[lakeIndex];
      final positions = <double>[];
      final uvs = <double>[];
      final valid = <bool>[];
      final indices = <int>[];

      for (var ring = 0; ring <= radialSegments; ring++) {
        final radius = lake[3] * ring / radialSegments;
        for (var segment = 0; segment <= angularSegments; segment++) {
          final angle = 2 * three.Math.pi * segment / angularSegments;
          final x = lake[0] + radius * three.Math.cos(angle);
          final z = lake[1] + radius * three.Math.sin(angle);
          final sample = hydrology.sampleLake(x, z, lakeIndex: lakeIndex);
          valid.add(sample != null);
          positions
            ..add(x)
            ..add((sample?.bankHeight ?? hydrology.terrain.heightAt(x, z)) - 0.018)
            ..add(z);
          uvs
            ..add(segment / angularSegments)
            ..add(ring / radialSegments);
        }
      }

      final stride = angularSegments + 1;
      for (var ring = 0; ring < radialSegments; ring++) {
        for (var segment = 0; segment < angularSegments; segment++) {
          final a = ring * stride + segment;
          final b = a + stride;
          if (!valid[a] || !valid[b] || !valid[a + 1] || !valid[b + 1]) {
            continue;
          }
          indices
            ..add(a)
            ..add(b)
            ..add(a + 1)
            ..add(b)
            ..add(b + 1)
            ..add(a + 1);
        }
      }

      if (indices.isEmpty) continue;
      final geometry = three.BufferGeometry();
      geometry.setAttribute(
        'position',
        three.Float32BufferAttribute(Float32Array.from(positions), 3),
      );
      geometry.setAttribute(
        'uv',
        three.Float32BufferAttribute(Float32Array.from(uvs), 2),
      );
      geometry.setIndex(indices);
      geometry.computeVertexNormals();
      final mesh = three.Mesh(geometry, material);
      mesh.name = 'JannatiLakeBasin_$lakeIndex';
      group.add(mesh);
    }
    return group;
  }

  /// Finds the longest valid lateral reach on each side of a river sample.
  /// This trims only the substrate at the island perimeter; the water ribbon
  /// and waterfall remain continuous and are still built by CelestialRiver.
  static double _validLateralReach(
    JannatiHydrologyProfile hydrology,
    CelestialRiverSample routeSample,
    double direction,
    double maximumReach,
  ) {
    // Most river rows are comfortably inside the island. Test the outer
    // endpoint first and return immediately; only shoreline rows need a short
    // binary search. This replaces 24 linear probes per side per route row.
    final endpoint = routeSample.offset(direction * maximumReach);
    if (hydrology.terrain.sampleAt(endpoint[0], endpoint[1]) != null) {
      return maximumReach;
    }
    var low = 0.0;
    var high = maximumReach;
    for (var i = 0; i < 6; i++) {
      final middle = (low + high) * 0.5;
      final point = routeSample.offset(direction * middle);
      if (hydrology.terrain.sampleAt(point[0], point[1]) != null) {
        low = middle;
      } else {
        high = middle;
      }
    }
    return low;
  }

  /// Terrain-following channel bed and both banks. Perimeter cross-sections
  /// are clipped to valid Terrain Core samples instead of aborting the river.
  static three.Mesh _buildRiverChannel(
    JannatiHydrologyProfile hydrology,
    three.Material material,
  ) {
    final positions = <double>[];
    final uvs = <double>[];
    final indices = <int>[];
    final rows = <({int routeIndex, int baseVertex})>[];
    const lateralSteps = 7;
    final route = hydrology.riverRoute;
    var clippedRows = 0;
    var skippedRows = 0;
    var disconnectedGaps = 0;
    var previousRouteIndex = -2;

    for (var row = 0; row < route.samples.length; row++) {
      final routeSample = route.samples[row];
      final centre = hydrology.sampleRiverAtRoute(
        routeSample.x,
        routeSample.z,
        routeSample: routeSample,
      );
      if (centre == null) {
        skippedRows++;
        previousRouteIndex = -2;
        continue;
      }
      final halfWidth = route.halfWidthAt(routeSample.s);
      final maxReach = halfWidth + hydrology.riverFadeWidth;
      final leftReach = _validLateralReach(
        hydrology, routeSample, 1.0, maxReach,
      );
      final rightReach = _validLateralReach(
        hydrology, routeSample, -1.0, maxReach,
      );
      if (leftReach + rightReach < 0.5) {
        skippedRows++;
        previousRouteIndex = -2;
        continue;
      }
      if (leftReach < maxReach - 0.01 || rightReach < maxReach - 0.01) {
        clippedRows++;
      }

      final baseVertex = positions.length ~/ 3;
      var rowValid = true;
      final rowPositions = <double>[];
      final rowUvs = <double>[];
      for (var column = 0; column < lateralSteps; column++) {
        final t = column / (lateralSteps - 1);
        final lateral = -rightReach + (leftReach + rightReach) * t;
        final point = routeSample.offset(lateral);
        final sample = hydrology.sampleRiverAtRoute(
          point[0],
          point[1],
          routeSample: routeSample,
        );
        if (sample == null) {
          rowValid = false;
          break;
        }
        rowPositions
          ..add(point[0])
          ..add(sample.bankHeight - 0.025)
          ..add(point[1]);
        rowUvs
          ..add(t)
          ..add(routeSample.s / 5.0);
      }
      if (!rowValid) {
        skippedRows++;
        previousRouteIndex = -2;
        continue;
      }

      if (previousRouteIndex != row - 1) {
        if (rows.isNotEmpty) disconnectedGaps++;
      }
      positions.addAll(rowPositions);
      uvs.addAll(rowUvs);
      rows.add((routeIndex: row, baseVertex: baseVertex));
      previousRouteIndex = row;
    }

    for (var row = 0; row < rows.length - 1; row++) {
      final current = rows[row];
      final next = rows[row + 1];
      if (next.routeIndex != current.routeIndex + 1) continue;
      for (var column = 0; column < lateralSteps - 1; column++) {
        final a = current.baseVertex + column;
        final b = next.baseVertex + column;
        indices
          ..add(a)
          ..add(b)
          ..add(a + 1)
          ..add(b)
          ..add(b + 1)
          ..add(a + 1);
      }
    }

    final geometry = three.BufferGeometry()
      ..setAttribute(
        'position',
        three.Float32BufferAttribute(Float32Array.from(positions), 3),
      )
      ..setAttribute(
        'uv',
        three.Float32BufferAttribute(Float32Array.from(uvs), 2),
      )
      ..setIndex(indices)
      ..computeVertexNormals()
      ..computeBoundingBox()
      ..computeBoundingSphere();
    final mesh = three.Mesh(geometry, material);
    mesh.name = 'JannatiRiverChannelBedAndBanks'
        '|rows=${rows.length}'
        '|clipped=$clippedRows'
        '|skipped=$skippedRows'
        '|gaps=$disconnectedGaps'
        '|triangles=${indices.length ~/ 3}';
    return mesh;
  }
}

import 'package:flutter_gl_flutterflow/flutter_gl.dart' show Float32Array;
import 'package:three_dart_flutterflow/three_dart.dart' as three;

import 'jannati_hydrology_profile.dart';

/// Builds the visible terrain transition beneath the authored lake-water and
/// shoreline assets. The assets remain the water/rock detail; this mesh supplies
/// a continuous, terrain-sampled basin floor and shore substrate.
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
      final indices = <int>[];
      final uvs = <double>[];

      for (var ring = 0; ring <= radialSegments; ring++) {
        final radius = lake[3] * ring / radialSegments;
        for (var segment = 0; segment <= angularSegments; segment++) {
          final angle = 2 * three.Math.pi * segment / angularSegments;
          final x = lake[0] + radius * three.Math.cos(angle);
          final z = lake[1] + radius * three.Math.sin(angle);
          final sample = hydrology.sampleLake(x, z, lakeIndex: lakeIndex);
          if (sample == null) {
            throw StateError('Lake basin sample escaped Terrain Core');
          }
          positions
            ..add(x)
            ..add(sample.bankHeight - 0.018)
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
          indices
            ..add(a)
            ..add(b)
            ..add(a + 1)
            ..add(b)
            ..add(b + 1)
            ..add(a + 1);
        }
      }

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

  /// Continuous channel bed and both banks. The production meadow mesh masks
  /// the river corridor; this surface fills that corridor using the same
  /// Terrain Core + hydrology samples as the visible water ribbon.
  static three.Mesh _buildRiverChannel(
    JannatiHydrologyProfile hydrology,
    three.Material material,
  ) {
    final positions = <double>[];
    final uvs = <double>[];
    final indices = <int>[];
    const lateralSteps = 7;
    final route = hydrology.riverRoute;

    for (var row = 0; row < route.samples.length; row++) {
      final routeSample = route.samples[row];
      final halfWidth = route.halfWidthAt(routeSample.s);
      for (var column = 0; column < lateralSteps; column++) {
        final t = column / (lateralSteps - 1);
        final lateral = -(halfWidth + hydrology.riverFadeWidth) +
            2 * (halfWidth + hydrology.riverFadeWidth) * t;
        final point = routeSample.offset(lateral);
        final sample = hydrology.sampleRiver(point[0], point[1]);
        if (sample == null) {
          throw StateError('River channel sample escaped Terrain Core');
        }
        positions
          ..add(point[0])
          ..add(sample.bankHeight - 0.025)
          ..add(point[1]);
        uvs
          ..add(t)
          ..add(routeSample.s / 5.0);
      }
    }

    for (var row = 0; row < route.samples.length - 1; row++) {
      for (var column = 0; column < lateralSteps - 1; column++) {
        final a = row * lateralSteps + column;
        final b = a + lateralSteps;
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
    return three.Mesh(geometry, material)
      ..name = 'JannatiRiverChannelBedAndBanks';
  }
}

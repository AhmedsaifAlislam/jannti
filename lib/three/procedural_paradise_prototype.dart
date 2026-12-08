import 'dart:math' as math;

import 'package:flutter_gl_flutterflow/flutter_gl.dart' show Float32Array;
import 'package:three_dart_flutterflow/three_dart.dart' as three;

/// Self-contained, asset-free terrain prototype for the next Jannati island.
///
/// This module is deliberately not wired into Jannati3DScreen yet. It lets us
/// validate geometry, materials and mobile rendering in isolation before
/// replacing the production scene. All surfaces are generated from vertices.
class ProceduralParadisePrototype {
  ProceduralParadisePrototype._();

  /// Builds one coherent island: a continuous rolling terrain surface and a
  /// continuous cliff skirt. No GLB, image texture, or external asset is used.
  static three.Group build({
    int radialSegments = 96,
    int rings = 36,
    double radiusX = 92,
    double radiusZ = 72,
    double cliffDepth = 9,
  }) {
    assert(radialSegments >= 24);
    assert(rings >= 8);

    final root = three.Group()..name = 'procedural_paradise_prototype';
    root.add(_buildTerrain(
      radialSegments: radialSegments,
      rings: rings,
      radiusX: radiusX,
      radiusZ: radiusZ,
    ));
    root.add(_buildCliff(
      radialSegments: radialSegments,
      radiusX: radiusX,
      radiusZ: radiusZ,
      depth: cliffDepth,
    ));
    return root;
  }

  static three.Mesh _buildTerrain({
    required int radialSegments,
    required int rings,
    required double radiusX,
    required double radiusZ,
  }) {
    final positions = <double>[];
    final indices = <int>[];

    // Concentric topology guarantees a closed, connected surface. The outer
    // ring is the shoreline; the height function blends the ridge into grass.
    for (var ring = 0; ring <= rings; ring++) {
      final t = ring / rings;
      for (var segment = 0; segment < radialSegments; segment++) {
        final angle = segment * math.pi * 2 / radialSegments;
        final x = math.cos(angle) * radiusX * t;
        final z = math.sin(angle) * radiusZ * t;
        positions
          ..add(x)
          ..add(_height(x / radiusX, z / radiusZ, t))
          ..add(z);
      }
    }

    for (var ring = 0; ring < rings; ring++) {
      for (var segment = 0; segment < radialSegments; segment++) {
        final next = (segment + 1) % radialSegments;
        final a = ring * radialSegments + segment;
        final b = (ring + 1) * radialSegments + segment;
        final c = ring * radialSegments + next;
        final d = (ring + 1) * radialSegments + next;
        // Winding is upward-facing in the x/z plane.
        indices.addAll(<int>[a, c, b, c, d, b]);
      }
    }

    final geometry = three.BufferGeometry()
      ..setAttribute(
        'position',
        three.Float32BufferAttribute(Float32Array.from(positions), 3),
      )
      ..setIndex(indices)
      ..computeVertexNormals()
      ..computeBoundingBox()
      ..computeBoundingSphere();

    final material = three.MeshPhongMaterial({
      'color': 0x79B94B,
      'emissive': 0x101D08,
      'specular': 0x26351A,
      'shininess': 12,
      'flatShading': false,
      'side': three.DoubleSide,
    });
    return three.Mesh(geometry, material)..name = 'prototype_continuous_terrain';
  }

  static double _height(double nx, double nz, double radial) {
    // Broad, overlapping Gaussian hills create continuous terrain rather than
    // separate rocks placed on top of a flat disc.
    double hill(double x, double z, double cx, double cz, double spread,
        double amplitude) {
      final dx = x - cx;
      final dz = z - cz;
      return amplitude * math.exp(-(dx * dx + dz * dz) / spread);
    }

    final central =
        hill(nx, nz, -0.24, -0.10, 0.12, 5.2) +
        hill(nx, nz, 0.28, -0.22, 0.16, 4.2) +
        hill(nx, nz, 0.12, 0.38, 0.18, 3.3) +
        hill(nx, nz, -0.48, 0.34, 0.13, 3.7);
    final ridge = 5.8 * math.exp(-math.pow((radial - 0.88) / 0.10, 2));
    final rolling = 0.55 * math.sin(nx * 13) * math.cos(nz * 11);
    final shorelineBlend = math.pow(radial, 5).toDouble();
    return central * (1 - shorelineBlend * 0.55) +
        ridge +
        rolling * (1 - shorelineBlend) -
        0.25;
  }

  static three.Mesh _buildCliff({
    required int radialSegments,
    required double radiusX,
    required double radiusZ,
    required double depth,
  }) {
    final positions = <double>[];
    final indices = <int>[];

    for (var segment = 0; segment < radialSegments; segment++) {
      final angle = segment * math.pi * 2 / radialSegments;
      final wobble = 1 + 0.025 * math.sin(angle * 7) +
          0.018 * math.cos(angle * 11);
      final x = math.cos(angle) * radiusX * wobble;
      final z = math.sin(angle) * radiusZ * wobble;
      final top = _height(x / radiusX, z / radiusZ, 1);
      positions
        ..addAll(<double>[x, top - 0.08, z])
        ..addAll(<double>[x * 1.025, top - depth, z * 1.025]);
    }

    for (var segment = 0; segment < radialSegments; segment++) {
      final next = (segment + 1) % radialSegments;
      final a = segment * 2;
      final b = a + 1;
      final c = next * 2;
      final d = c + 1;
      indices.addAll(<int>[a, b, c, b, d, c]);
    }

    final geometry = three.BufferGeometry()
      ..setAttribute(
        'position',
        three.Float32BufferAttribute(Float32Array.from(positions), 3),
      )
      ..setIndex(indices)
      ..computeVertexNormals()
      ..computeBoundingBox()
      ..computeBoundingSphere();

    final material = three.MeshPhongMaterial({
      'color': 0x76634D,
      'emissive': 0x171008,
      'specular': 0x30251B,
      'shininess': 8,
      'flatShading': true,
      'side': three.DoubleSide,
    });
    return three.Mesh(geometry, material)..name = 'prototype_continuous_cliff';
  }
}

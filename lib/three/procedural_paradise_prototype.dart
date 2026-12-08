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
    root.add(_buildRiver(radiusX: radiusX, radiusZ: radiusZ));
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
        final edgeWobble = 1 + 0.025 * math.sin(angle * 7) +
            0.018 * math.cos(angle * 11);
        final x = math.cos(angle) * radiusX * t * edgeWobble;
        final z = math.sin(angle) * radiusZ * t * edgeWobble;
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


  /// One continuous water ribbon follows the terrain and feeds a vertical
  /// waterfall sheet at the shoreline. Its outlet is deliberately on the
  /// shared island boundary rather than ending in the meadow.
  static three.Group _buildRiver({
    required double radiusX,
    required double radiusZ,
  }) {
    const samples = 72;
    const halfWidth = 2.15;
    const p0 = (-0.34, -0.72);
    const p1 = (-0.18, -0.30);
    const p2 = (0.22, 0.12);
    const p3 = (0.08, 0.94);
    final positions = <double>[];
    final indices = <int>[];
    final centreline = <(double, double)>[];

    for (var i = 0; i <= samples; i++) {
      final t = i / samples;
      final u = 1 - t;
      final nx = u * u * u * p0.$1 +
          3 * u * u * t * p1.$1 +
          3 * u * t * t * p2.$1 +
          t * t * t * p3.$1;
      final nz = u * u * u * p0.$2 +
          3 * u * u * t * p1.$2 +
          3 * u * t * t * p2.$2 +
          t * t * t * p3.$2;
      centreline.add((nx * radiusX, nz * radiusZ));
    }

    for (var i = 0; i <= samples; i++) {
      final point = centreline[i];
      final before = centreline[math.max(0, i - 1)];
      final after = centreline[math.min(samples, i + 1)];
      final dx = after.$1 - before.$1;
      final dz = after.$2 - before.$2;
      final length = math.sqrt(dx * dx + dz * dz);
      final nx = -dz / length;
      final nz = dx / length;
      final leftX = point.$1 + nx * halfWidth;
      final leftZ = point.$2 + nz * halfWidth;
      final rightX = point.$1 - nx * halfWidth;
      final rightZ = point.$2 - nz * halfWidth;
      final terrainY = _height(
        point.$1 / radiusX,
        point.$2 / radiusZ,
        math.min(1.0, math.sqrt(
          math.pow(point.$1 / radiusX, 2) +
          math.pow(point.$2 / radiusZ, 2),
        )),
      );
      positions
        ..addAll(<double>[leftX, terrainY + 0.20, leftZ])
        ..addAll(<double>[rightX, terrainY + 0.20, rightZ]);
    }

    for (var i = 0; i < samples; i++) {
      final a = i * 2;
      final b = a + 1;
      final c = a + 2;
      final d = a + 3;
      indices.addAll(<int>[a, b, c, b, d, c]);
    }

    final waterGeometry = three.BufferGeometry()
      ..setAttribute(
        'position',
        three.Float32BufferAttribute(Float32Array.from(positions), 3),
      )
      ..setIndex(indices)
      ..computeVertexNormals()
      ..computeBoundingBox()
      ..computeBoundingSphere();
    final waterMaterial = three.MeshPhongMaterial({
      'color': 0x32C8D0,
      'emissive': 0x06383D,
      'specular': 0xB8FFFF,
      'shininess': 72,
      'side': three.DoubleSide,
    });
    final group = three.Group()..name = 'prototype_continuous_river';
    group.add(three.Mesh(waterGeometry, waterMaterial)
      ..name = 'prototype_river_surface');

    // The final centreline sample is the river outlet. The waterfall starts
    // at that exact position and descends below the cliff rim.
    final outlet = centreline.last;
    final outletY = _height(
      outlet.$1 / radiusX,
      outlet.$2 / radiusZ,
      0.94,
    ) + 0.18;
    final fallPositions = <double>[
      outlet.$1 - halfWidth, outletY, outlet.$2,
      outlet.$1 + halfWidth, outletY, outlet.$2,
      outlet.$1 - halfWidth * 0.82, outletY - 8.0, outlet.$2 + 1.2,
      outlet.$1 + halfWidth * 0.82, outletY - 8.0, outlet.$2 + 1.2,
    ];
    final fallGeometry = three.BufferGeometry()
      ..setAttribute(
        'position',
        three.Float32BufferAttribute(Float32Array.from(fallPositions), 3),
      )
      ..setIndex(<int>[0, 2, 1, 1, 2, 3])
      ..computeVertexNormals()
      ..computeBoundingBox()
      ..computeBoundingSphere();
    final fallMaterial = three.MeshPhongMaterial({
      'color': 0x6DE7E8,
      'emissive': 0x124B50,
      'specular': 0xFFFFFF,
      'shininess': 90,
      'side': three.DoubleSide,
    });
    group.add(three.Mesh(fallGeometry, fallMaterial)
      ..name = 'prototype_connected_waterfall');
    return group;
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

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
    root.add(_buildDetails(radiusX: radiusX, radiusZ: radiusZ));
    root.add(_buildBridge(radiusX: radiusX, radiusZ: radiusZ));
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
        final edgeWobble = _shorelineWobble(angle);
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
      'color': 0xC8D39A,
      'emissive': 0x252712,
      'specular': 0x5A6240,
      'shininess': 12,
      'flatShading': false,
      'side': three.DoubleSide,
    });
    return three.Mesh(geometry, material)..name = 'prototype_continuous_terrain';
  }


  /// Returns the same height field used by the terrain mesh for a world-space
  /// point. Kept public so geometry tests can verify that generated surfaces
  /// conform to the exact terrain function rather than a copied approximation.
  static double terrainHeightAt(
    double x,
    double z, {
    required double radiusX,
    required double radiusZ,
  }) {
    final nx = x / radiusX;
    final nz = z / radiusZ;
    final radial = math.sqrt(nx * nx + nz * nz);
    final angle = math.atan2(nz, nx);
    // The shoreline is radially displaced by _shorelineWobble. Invert that
    // same mapping to recover the terrain mesh's concentric-ring parameter.
    final ring = radial / _shorelineWobble(angle);
    return _height(nx, nz, ring.clamp(0.0, 1.0).toDouble());
  }

  static double _shorelineWobble(double angle) =>
      1 + 0.025 * math.sin(angle * 7) + 0.018 * math.cos(angle * 11);

  static (double, double) _clampToShoreline(
    double x,
    double z, {
    required double radiusX,
    required double radiusZ,
  }) {
    final nx = x / radiusX;
    final nz = z / radiusZ;
    final radial = math.sqrt(nx * nx + nz * nz);
    final angle = math.atan2(nz, nx);
    final edge = _shorelineWobble(angle);
    if (radial <= edge) return (x, z);
    final scale = edge / radial;
    return (x * scale, z * scale);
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
    final outletAngle = math.atan2(0.94, 0.08);
    final outletDirectionLength = math.sqrt(0.08 * 0.08 + 0.94 * 0.94);
    final outletRadius = _shorelineWobble(outletAngle);
    final p3 = (
      0.08 / outletDirectionLength * outletRadius,
      0.94 / outletDirectionLength * outletRadius,
    );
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
      final before = centreline[math.max(0, i - 1).toInt()];
      final after = centreline[math.min(samples, i + 1).toInt()];
      final dx = after.$1 - before.$1;
      final dz = after.$2 - before.$2;
      final length = math.sqrt(dx * dx + dz * dz);
      final nx = -dz / length;
      final nz = dx / length;
      final left = _clampToShoreline(
        point.$1 + nx * halfWidth,
        point.$2 + nz * halfWidth,
        radiusX: radiusX,
        radiusZ: radiusZ,
      );
      final right = _clampToShoreline(
        point.$1 - nx * halfWidth,
        point.$2 - nz * halfWidth,
        radiusX: radiusX,
        radiusZ: radiusZ,
      );
      final leftY = terrainHeightAt(
        left.$1, left.$2, radiusX: radiusX, radiusZ: radiusZ,
      );
      final rightY = terrainHeightAt(
        right.$1, right.$2, radiusX: radiusX, radiusZ: radiusZ,
      );
      positions
        ..addAll(<double>[left.$1, leftY + 0.20, left.$2])
        ..addAll(<double>[right.$1, rightY + 0.20, right.$2]);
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
      'color': 0x43C9DD,
      'emissive': 0x0A424A,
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
    final beforeOutlet = centreline[centreline.length - 2];
    final tangentX = outlet.$1 - beforeOutlet.$1;
    final tangentZ = outlet.$2 - beforeOutlet.$2;
    final tangentLength = math.sqrt(
      tangentX * tangentX + tangentZ * tangentZ,
    );
    final flowX = tangentX / tangentLength;
    final flowZ = tangentZ / tangentLength;
    final leftTop = (
      positions[positions.length - 6],
      positions[positions.length - 5],
      positions[positions.length - 4],
    );
    final rightTop = (
      positions[positions.length - 3],
      positions[positions.length - 2],
      positions[positions.length - 1],
    );
    const fallDepth = 8.0;
    const fallDrift = 1.2;
    final fallPositions = <double>[
      leftTop.$1, leftTop.$2, leftTop.$3,
      rightTop.$1, rightTop.$2, rightTop.$3,
      leftTop.$1 + flowX * fallDrift, leftTop.$2 - fallDepth,
      leftTop.$3 + flowZ * fallDrift,
      rightTop.$1 + flowX * fallDrift, rightTop.$2 - fallDepth,
      rightTop.$3 + flowZ * fallDrift,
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
      'color': 0x8AE8E9,
      'emissive': 0x164F55,
      'specular': 0xFFFFFF,
      'shininess': 90,
      'side': three.DoubleSide,
    });
    group.add(three.Mesh(fallGeometry, fallMaterial)
      ..name = 'prototype_connected_waterfall');
    return group;
  }


  /// Lightweight procedural dressing: one conforming path, shared low-poly
  /// tree/rock geometry and deterministic placement. No per-frame work.
  static three.Group _buildDetails({
    required double radiusX,
    required double radiusZ,
  }) {
    final group = three.Group()..name = 'prototype_procedural_details';
    group.add(_buildPath(radiusX: radiusX, radiusZ: radiusZ));

    final trunkGeometry = three.CylinderGeometry(0.48, 0.72, 4.8, 7);
    final crownGeometry = three.ConeGeometry(3.1, 6.8, 7);
    final crownSmallGeometry = three.ConeGeometry(2.45, 5.2, 7);
    final trunkMaterial = three.MeshPhongMaterial({
      'color': 0x765039,
      'flatShading': true,
    });
    final crownMaterials = <three.MeshPhongMaterial>[
      three.MeshPhongMaterial({'color': 0x2F7D43, 'flatShading': true}),
      three.MeshPhongMaterial({'color': 0x438F4A, 'flatShading': true}),
      three.MeshPhongMaterial({'color': 0x5B9F50, 'flatShading': true}),
    ];

    const treeSites = <(double, double, double)>[
      (-0.66, -0.36, 1.00),
      (-0.72, 0.05, 0.88),
      (-0.55, 0.58, 0.92),
      (-0.18, 0.70, 1.08),
      (0.36, 0.66, 0.95),
      (0.69, 0.36, 1.12),
      (0.72, -0.16, 0.90),
      (0.45, -0.62, 1.05),
      (-0.22, -0.67, 0.92),
      (0.10, 0.48, 0.78),
      (-0.43, 0.16, 0.82),
    ];
    for (var i = 0; i < treeSites.length; i++) {
      final site = treeSites[i];
      final x = site.$1 * radiusX;
      final z = site.$2 * radiusZ;
      final radial = math.sqrt(
        math.pow(x / radiusX, 2) + math.pow(z / radiusZ, 2),
      );
      final y = _height(x / radiusX, z / radiusZ, radial);
      final tree = three.Group()
        ..name = 'prototype_tree_$i'
        ..position.set(x, y, z)
        ..scale.setScalar(site.$3);
      tree.add(three.Mesh(trunkGeometry, trunkMaterial)
        ..position.y = 2.4);
      final crown = crownMaterials[i % crownMaterials.length];
      tree.add(three.Mesh(crownGeometry, crown)
        ..position.y = 7.0);
      tree.add(three.Mesh(crownSmallGeometry, crown)
        ..position.set(0, 10.1, 0));
      group.add(tree);
    }

    final rockGeometry = three.DodecahedronGeometry(1.0, 0);
    final rockMaterials = <three.MeshPhongMaterial>[
      three.MeshPhongMaterial({'color': 0xB8B9B2, 'flatShading': true}),
      three.MeshPhongMaterial({'color': 0xD0C9B8, 'flatShading': true}),
    ];
    const rockSites = <(double, double, double)>[
      (-0.78, -0.08, 1.8), (-0.61, 0.72, 1.3),
      (-0.08, 0.84, 1.5), (0.62, 0.72, 1.7),
      (0.80, 0.02, 1.5), (0.65, -0.57, 1.4),
      (0.02, -0.82, 1.6), (-0.72, -0.55, 1.3),
      (-0.34, 0.52, 1.0), (0.38, 0.43, 1.2),
    ];
    for (var i = 0; i < rockSites.length; i++) {
      final site = rockSites[i];
      final x = site.$1 * radiusX;
      final z = site.$2 * radiusZ;
      final radial = math.sqrt(
        math.pow(x / radiusX, 2) + math.pow(z / radiusZ, 2),
      );
      final rock = three.Mesh(rockGeometry, rockMaterials[i % 2])
        ..name = 'prototype_rock_$i'
        ..position.set(x, _height(x / radiusX, z / radiusZ, radial) + 0.35, z)
        ..scale.set(site.$3, site.$3 * 0.68, site.$3 * 0.82)
        ..rotation.set(i * 0.13, i * 0.71, i * 0.09);
      group.add(rock);
    }
    return group;
  }

  static three.Mesh _buildPath({
    required double radiusX,
    required double radiusZ,
  }) {
    const samples = 52;
    const halfWidth = 2.35;
    const p0 = (-0.70, 0.22);
    const p1 = (-0.34, 0.42);
    const p2 = (0.30, 0.12);
    const p3 = (0.69, 0.30);
    final positions = <double>[];
    final indices = <int>[];
    final points = <(double, double)>[];
    for (var i = 0; i <= samples; i++) {
      final t = i / samples;
      final u = 1 - t;
      final x = (u * u * u * p0.$1 +
          3 * u * u * t * p1.$1 +
          3 * u * t * t * p2.$1 +
          t * t * t * p3.$1) * radiusX;
      final z = (u * u * u * p0.$2 +
          3 * u * u * t * p1.$2 +
          3 * u * t * t * p2.$2 +
          t * t * t * p3.$2) * radiusZ;
      points.add((x, z));
    }
    for (var i = 0; i <= samples; i++) {
      final point = points[i];
      final before = points[math.max(0, i - 1).toInt()];
      final after = points[math.min(samples, i + 1).toInt()];
      final dx = after.$1 - before.$1;
      final dz = after.$2 - before.$2;
      final length = math.sqrt(dx * dx + dz * dz);
      final nx = -dz / length;
      final nz = dx / length;
      final y = _height(
        point.$1 / radiusX,
        point.$2 / radiusZ,
        math.min(1.0, math.sqrt(
          math.pow(point.$1 / radiusX, 2) +
          math.pow(point.$2 / radiusZ, 2),
        )),
      ) + 0.24;
      positions
        ..addAll(<double>[
          point.$1 + nx * halfWidth, y, point.$2 + nz * halfWidth,
        ])
        ..addAll(<double>[
          point.$1 - nx * halfWidth, y, point.$2 - nz * halfWidth,
        ]);
    }
    for (var i = 0; i < samples; i++) {
      final a = i * 2;
      indices.addAll(<int>[a, a + 1, a + 2, a + 1, a + 3, a + 2]);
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
      'color': 0xD1B77D,
      'emissive': 0x2A2110,
      'shininess': 4,
      'flatShading': true,
      'side': three.DoubleSide,
    });
    return three.Mesh(geometry, material)..name = 'prototype_conforming_path';
  }

  /// A low sandy footbridge sits where the main path crosses the river.
  /// It is one static mesh aligned to the path tangent.
  static three.Mesh _buildBridge({
    required double radiusX,
    required double radiusZ,
  }) {
    const crossingX = 0.0736;
    const crossingZ = 0.2579;
    const pathTangentX = 1.5223;
    const pathTangentZ = -0.1583;
    final angle = -math.atan2(pathTangentZ, pathTangentX);
    final x = crossingX * radiusX;
    final z = crossingZ * radiusZ;
    final groundY = terrainHeightAt(
      x, z, radiusX: radiusX, radiusZ: radiusZ,
    );
    final geometry = three.BoxGeometry(12.0, 0.28, 5.8);
    final material = three.MeshPhongMaterial({
      'color': 0xD8BE8B,
      'emissive': 0x211A0D,
      'specular': 0x55452C,
      'shininess': 5,
      'flatShading': true,
    });
    return three.Mesh(geometry, material)
      ..name = 'prototype_low_sandy_bridge'
      ..position.set(x, groundY + 0.14, z)
      ..rotation.y = angle;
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
      final wobble = _shorelineWobble(angle);
      final x = math.cos(angle) * radiusX * wobble;
      final z = math.sin(angle) * radiusZ * wobble;
      final top = _height(x / radiusX, z / radiusZ, 1);
      positions
        ..addAll(<double>[x, top, z])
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
      'color': 0xB59B79,
      'emissive': 0x241B11,
      'specular': 0x5A4834,
      'shininess': 8,
      'flatShading': true,
      'side': three.DoubleSide,
    });
    return three.Mesh(geometry, material)..name = 'prototype_continuous_cliff';
  }
}

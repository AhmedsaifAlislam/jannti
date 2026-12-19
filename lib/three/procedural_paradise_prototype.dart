import 'dart:math' as math;

import 'package:flutter_gl_flutterflow/flutter_gl.dart' show Float32Array;
import 'package:three_dart_flutterflow/three_dart.dart' as three;

import 'jannati_terrain_core.dart';
import 'jannati_terrain_mesh_adapter.dart';
import 'nature_layout.dart';

/// Self-contained, asset-free terrain prototype for the next Jannati island.
///
/// The preview screen invokes this module only in prototype mode. Keep it
/// isolated from production planting, persistence and HUD until its silhouette
/// and materials pass visual acceptance. All surfaces are generated locally.
class ProceduralParadisePrototype {
  ProceduralParadisePrototype._();

  /// Builds one coherent island: a continuous rolling terrain surface and a
  /// continuous cliff skirt. No GLB, image texture, or external asset is used.

  /// Isolated preview of the independent terrain engine. The surface and
  /// cliff lip are both derived from the same polygon and height field.
  static three.Group buildTerrainEnginePreview() {
    final terrain = JannatiTerrainCore(
      boundary: kNatureOutline,
      baseHeight: -0.04,
      broadRelief: 1.15,
      mediumRelief: 0.32,
      fineRelief: 0.04,
      coastDrop: 0.68,
      coastWidth: 10.5,
      maxEdgeLength: 6.5,
      lookupCellSize: 8.0,
    );
    final root = three.Group()..name = 'jannati_independent_terrain_preview';
    root.add(JannatiTerrainMeshAdapter.buildMesh(
      terrain,
      color: 0x71994C,
    )..name = 'jannati_independent_terrain_surface');
    root.add(_buildTerrainEngineCliff(terrain, depth: 12.0));
    return root;
  }

  static three.Mesh _buildTerrainEngineCliff(
    JannatiTerrainCore terrain, {
    required double depth,
  }) {
    const profile = <(double, double)>[
      (0.00, 1.000), (0.06, 1.018), (0.16, 1.006),
      (0.29, 0.982), (0.44, 0.948), (0.60, 0.875),
      (0.76, 0.755), (0.90, 0.565), (1.00, 0.30),
    ];
    final positions = <double>[];
    final colors = <double>[];
    final indices = <int>[];
    final boundary = terrain.boundary;
    for (var ring = 0; ring < profile.length; ring++) {
      final t = profile[ring].$1;
      final scale = profile[ring].$2;
      for (final point in boundary) {
        final x = point[0];
        final z = point[1];
        final y = terrain.heightAt(x, z) - depth * t;
        final radialX = x * scale;
        final radialZ = z * scale;
        positions.addAll([radialX, y, radialZ]);
        final shade = (0.68 - 0.34 * t).clamp(0.0, 1.0);
        colors.addAll([shade * 0.92, shade * 0.86, shade * 0.76]);
      }
    }
    final count = boundary.length;
    for (var ring = 0; ring < profile.length - 1; ring++) {
      for (var i = 0; i < count; i++) {
        final next = (i + 1) % count;
        final a = ring * count + i;
        final b = (ring + 1) * count + i;
        final c = ring * count + next;
        final d = (ring + 1) * count + next;
        indices.addAll([a, b, c, b, d, c]);
      }
    }
    final geometry = three.BufferGeometry()
      ..setAttribute(
        'position',
        three.Float32BufferAttribute(Float32Array.from(positions), 3),
      )
      ..setAttribute(
        'color',
        three.Float32BufferAttribute(Float32Array.from(colors), 3),
      )
      ..setIndex(indices)
      ..computeVertexNormals()
      ..computeBoundingBox()
      ..computeBoundingSphere();
    final material = three.MeshPhongMaterial({
      'color': 0xFFFFFF,
      'vertexColors': true,
      'flatShading': false,
      'side': three.DoubleSide,
      'shininess': 4,
    });
    return three.Mesh(geometry, material)
      ..name = 'jannati_independent_terrain_cliff';
  }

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
    root.add(_buildRiverbankAccents(radiusX: radiusX, radiusZ: radiusZ));
    root.add(_buildDetails(radiusX: radiusX, radiusZ: radiusZ));
    root.add(_buildMeadowUnderstory(radiusX: radiusX, radiusZ: radiusZ));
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
      'color': 0x4F9854,
      'emissive': 0x101D0C,
      'specular': 0x405C35,
      'shininess': 8,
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
      'color': 0x27B9CC,
      'emissive': 0x06333A,
      'specular': 0xD2FFFF,
      'shininess': 54,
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
      'color': 0x62D8DE,
      'emissive': 0x103D43,
      'specular': 0xFFFFFF,
      'shininess': 72,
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
      three.MeshPhongMaterial({'color': 0x9EA69A, 'flatShading': true}),
      three.MeshPhongMaterial({'color': 0xC1B69E, 'flatShading': true}),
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

  /// Low-profile stones sit just outside both river banks. Their positions
  /// are sampled from the same cubic centreline as the water and conformed to
  /// the terrain height field, so they never float above or cut through it.
  static three.Group _buildRiverbankAccents({
    required double radiusX,
    required double radiusZ,
  }) {
    const halfWidth = 2.15;
    const p0 = (-0.34, -0.72);
    const p1 = (-0.18, -0.30);
    const p2 = (0.22, 0.12);
    final outletAngle = math.atan2(0.94, 0.08);
    final outletLength = math.sqrt(0.08 * 0.08 + 0.94 * 0.94);
    final p3 = (
      0.08 / outletLength * _shorelineWobble(outletAngle),
      0.94 / outletLength * _shorelineWobble(outletAngle),
    );
    final geometry = three.DodecahedronGeometry(1.0, 0);
    final materials = <three.MeshPhongMaterial>[
      three.MeshPhongMaterial({'color': 0x817B68, 'flatShading': true}),
      three.MeshPhongMaterial({'color': 0xA19378, 'flatShading': true}),
      three.MeshPhongMaterial({'color': 0x6F8068, 'flatShading': true}),
    ];
    final group = three.Group()..name = 'prototype_riverbank_accents';

    for (var i = 1; i <= 9; i++) {
      final t = i / 10;
      final u = 1 - t;
      final nx = u * u * u * p0.$1 +
          3 * u * u * t * p1.$1 +
          3 * u * t * t * p2.$1 +
          t * t * t * p3.$1;
      final nz = u * u * u * p0.$2 +
          3 * u * u * t * p1.$2 +
          3 * u * t * t * p2.$2 +
          t * t * t * p3.$2;
      final beforeT = (t - 0.01).clamp(0.0, 1.0).toDouble();
      final afterT = (t + 0.01).clamp(0.0, 1.0).toDouble();
      (double, double) pointAt(double value) {
        final v = 1 - value;
        return (
          (v * v * v * p0.$1 + 3 * v * v * value * p1.$1 +
              3 * v * value * value * p2.$1 +
              value * value * value * p3.$1) * radiusX,
          (v * v * v * p0.$2 + 3 * v * v * value * p1.$2 +
              3 * v * value * value * p2.$2 +
              value * value * value * p3.$2) * radiusZ,
        );
      }
      final before = pointAt(beforeT);
      final after = pointAt(afterT);
      final dx = after.$1 - before.$1;
      final dz = after.$2 - before.$2;
      final length = math.sqrt(dx * dx + dz * dz);
      final normalX = -dz / length;
      final normalZ = dx / length;
      for (var side = -1; side <= 1; side += 2) {
        final x = nx * radiusX + normalX * (halfWidth + 1.0) * side;
        final z = nz * radiusZ + normalZ * (halfWidth + 1.0) * side;
        final groundY = terrainHeightAt(
          x, z, radiusX: radiusX, radiusZ: radiusZ,
        );
        final size = 0.48 + ((i * 7 + side * 3).abs() % 5) * 0.09;
        group.add(three.Mesh(geometry, materials[(i + side.abs()) % 3])
          ..name = 'prototype_riverbank_stone_${i}_${side}'
          ..position.set(x, groundY + size * 0.28, z)
          ..scale.set(size * 1.25, size * 0.55, size * 0.82)
          ..rotation.set(i * 0.07, i * 0.41, side * 0.08));
      }
    }
    return group;
  }

  /// Ten compact understory pockets break up the broad green surface without
  /// changing the island silhouette, river route, bridge, or tree placements.
  /// Every cluster shares geometry/materials to keep the added draw cost low.
  static three.Group _buildMeadowUnderstory({
    required double radiusX,
    required double radiusZ,
  }) {
    const sites = <(double, double, double)>[
      (-0.86, 0.28, 0.82),
      (-0.82, -0.42, 0.72),
      (-0.58, -0.82, 0.78),
      (-0.20, 0.88, 0.76),
      (0.26, 0.88, 0.84),
      (0.84, 0.50, 0.78),
      (0.88, -0.32, 0.82),
      (0.58, -0.82, 0.74),
      (0.02, -0.90, 0.80),
      (-0.92, -0.02, 0.70),
    ];
    final group = three.Group()..name = 'prototype_meadow_understory';
    final leafGeometry = three.SphereGeometry(1.0, 7, 5);
    final flowerGeometry = three.SphereGeometry(0.28, 6, 4);
    final leafMaterials = <three.MeshPhongMaterial>[
      three.MeshPhongMaterial({'color': 0x477F3D, 'flatShading': true}),
      three.MeshPhongMaterial({'color': 0x5C9347, 'flatShading': true}),
      three.MeshPhongMaterial({'color': 0x78A64E, 'flatShading': true}),
    ];
    final flowerMaterial = three.MeshPhongMaterial({
      'color': 0xE8C875,
      'emissive': 0x241605,
      'flatShading': true,
    });

    for (var i = 0; i < sites.length; i++) {
      final site = sites[i];
      final x = site.$1 * radiusX;
      final z = site.$2 * radiusZ;
      final y = terrainHeightAt(
        x, z, radiusX: radiusX, radiusZ: radiusZ,
      );
      final pocket = three.Group()
        ..name = 'prototype_understory_cluster_$i'
        ..position.set(x, y, z)
        ..scale.setScalar(site.$3);
      const offsets = <(double, double, double)>[
        (-0.85, 0.52, 0.12),
        (0.72, 0.62, -0.18),
        (0.02, 0.74, 0.78),
      ];
      for (var leaf = 0; leaf < offsets.length; leaf++) {
        final offset = offsets[leaf];
        pocket.add(three.Mesh(leafGeometry, leafMaterials[(i + leaf) % 3])
          ..name = 'prototype_understory_leaf_${i}_$leaf'
          ..position.set(offset.$1, offset.$2, offset.$3)
          ..scale.set(0.92, 0.66, 0.84));
      }
      pocket.add(three.Mesh(flowerGeometry, flowerMaterial)
        ..name = 'prototype_understory_bloom_$i'
        ..position.set(0.08, 1.12, 0.02));
      group.add(pocket);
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
      'color': 0xD5A85F,
      'emissive': 0x30200A,
      'shininess': 3,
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
      'color': 0xC99B55,
      'emissive': 0x291A08,
      'specular': 0x6A512E,
      'shininess': 4,
      'flatShading': true,
    });
    return three.Mesh(geometry, material)
      ..name = 'prototype_low_sandy_bridge'
      ..position.set(x, groundY + 0.14, z)
      ..rotation.y = angle;
  }

  static double _height(double nx, double nz, double radial) {
    // Overlapping landforms create an asymmetric highland/meadow composition.
    // The shoreline deliberately has no continuous raised ridge: its height
    // eases down toward the edge so the island reads as one sculpted landmass.
    double hill(double x, double z, double cx, double cz, double spread,
        double amplitude) {
      final dx = x - cx;
      final dz = z - cz;
      return amplitude * math.exp(-(dx * dx + dz * dz) / spread);
    }

    final highlands =
        hill(nx, nz, -0.25, -0.12, 0.105, 5.4) +
        hill(nx, nz, 0.27, -0.24, 0.145, 4.4) +
        hill(nx, nz, 0.10, 0.39, 0.17, 3.5) +
        hill(nx, nz, -0.49, 0.32, 0.12, 3.8);

    // Three offset shoulders replace the old uniform mountain ring. Their
    // lower amplitudes keep the perimeter varied without forming a wall.
    final shoulders =
        hill(nx, nz, -0.68, -0.18, 0.045, 1.55) +
        hill(nx, nz, 0.62, -0.48, 0.052, 1.85) +
        hill(nx, nz, 0.30, 0.69, 0.040, 1.35) +
        hill(nx, nz, -0.18, 0.72, 0.050, 1.10);

    final basins =
        hill(nx, nz, -0.03, -0.42, 0.055, -0.72) +
        hill(nx, nz, 0.48, 0.20, 0.060, -0.55) +
        hill(nx, nz, -0.55, 0.02, 0.045, -0.38);

    final edgeT = ((radial - 0.66) / 0.34).clamp(0.0, 1.0).toDouble();
    final edgeFade = 1 - edgeT * edgeT * (3 - 2 * edgeT);
    final gentleUndulation =
        0.22 * math.sin(nx * 9.0 + nz * 3.0) *
        math.cos(nz * 8.0 - nx * 2.0) * edgeFade;

    return (highlands + shoulders + basins) * edgeFade +
        gentleUndulation -
        0.30;
  }

  static three.Mesh _buildCliff({
    required int radialSegments,
    required double radiusX,
    required double radiusZ,
    required double depth,
  }) {
    // Depth fraction -> radial profile. Uneven shelves are deliberately
    // separated by shallow recesses; the base remains broad instead of
    // collapsing into the old tapered cone.
    const profile = <(double, double)>[
      (0.00, 1.000),
      (0.035, 1.016),
      (0.085, 1.030),
      (0.145, 1.008),
      (0.225, 1.024),
      (0.305, 1.002),
      (0.405, 0.986),
      (0.535, 0.948),
      (0.665, 0.884),
      (0.785, 0.790),
      (0.890, 0.650),
      (0.965, 0.455),
      (1.000, 0.245),
    ];
    final positions = <double>[];
    final colors = <double>[];
    final indices = <int>[];

    for (var ring = 0; ring < profile.length; ring++) {
      final depthT = profile[ring].$1;
      final radialScale = profile[ring].$2;
      for (var segment = 0; segment < radialSegments; segment++) {
        final angle = segment * math.pi * 2 / radialSegments;
        final shoreline = _shorelineWobble(angle);
        final topX = math.cos(angle) * radiusX * shoreline;
        final topZ = math.sin(angle) * radiusZ * shoreline;
        final topY = _height(topX / radiusX, topZ / radiusZ, 1);

        // The first ring exactly matches the terrain boundary. Below it,
        // erosion varies by angle and depth so shelves do not form perfect
        // horizontal hoops around the island.
        final erosion =
            0.010 * math.sin(angle * 5.0 + depthT * 4.2) +
            0.006 * math.cos(angle * 9.0 - depthT * 3.1);
        final scale = radialScale * (1 + erosion * depthT * 2.0);
        final shelfLift = depthT == 0
            ? 0.0
            : 0.16 * math.sin(angle * 3.0 + depthT * 7.0) *
                math.sin(depthT * math.pi);
        positions.addAll(<double>[
          topX * scale,
          topY - depth * depthT + shelfLift,
          topZ * scale,
        ]);
        final color = _cliffColor(depthT);
        colors.addAll(<double>[color.$1, color.$2, color.$3]);
      }
    }

    for (var ring = 0; ring < profile.length - 1; ring++) {
      for (var segment = 0; segment < radialSegments; segment++) {
        final next = (segment + 1) % radialSegments;
        final a = ring * radialSegments + segment;
        final b = (ring + 1) * radialSegments + segment;
        final c = ring * radialSegments + next;
        final d = (ring + 1) * radialSegments + next;
        indices.addAll(<int>[a, b, c, b, d, c]);
      }
    }

    final geometry = three.BufferGeometry()
      ..setAttribute(
        'position',
        three.Float32BufferAttribute(Float32Array.from(positions), 3),
      )
      ..setAttribute(
        'color',
        three.Float32BufferAttribute(Float32Array.from(colors), 3),
      )
      ..setIndex(indices)
      ..computeVertexNormals()
      ..computeBoundingBox()
      ..computeBoundingSphere();

    final material = three.MeshPhongMaterial({
      'color': 0xFFFFFF,
      'vertexColors': true,
      'emissive': 0x17130F,
      'specular': 0x51483C,
      'shininess': 5,
      'flatShading': false,
      'side': three.DoubleSide,
    });
    return three.Mesh(geometry, material)..name = 'prototype_layered_cliff';
  }

  static (double, double, double) _cliffColor(double depth) {
    const stops = <(double, int)>[
      (0.00, 0xA68A68),
      (0.16, 0x8D795F),
      (0.42, 0x817565),
      (0.72, 0x706A60),
      (1.00, 0x4F514B),
    ];
    for (var i = 0; i < stops.length - 1; i++) {
      final from = stops[i];
      final to = stops[i + 1];
      if (depth <= to.$1) {
        final t = ((depth - from.$1) / (to.$1 - from.$1))
            .clamp(0.0, 1.0)
            .toDouble();
        final r0 = (from.$2 >> 16) & 0xFF;
        final g0 = (from.$2 >> 8) & 0xFF;
        final b0 = from.$2 & 0xFF;
        final r1 = (to.$2 >> 16) & 0xFF;
        final g1 = (to.$2 >> 8) & 0xFF;
        final b1 = to.$2 & 0xFF;
        return (
          (r0 + (r1 - r0) * t) / 255,
          (g0 + (g1 - g0) * t) / 255,
          (b0 + (b1 - b0) * t) / 255,
        );
      }
    }
    return (0.31, 0.32, 0.29);
  }
}

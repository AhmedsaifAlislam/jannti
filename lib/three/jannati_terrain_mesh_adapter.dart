import 'package:flutter_gl_flutterflow/flutter_gl.dart' show Float32Array;
import 'package:three_dart_flutterflow/three_dart.dart' as three;

import 'jannati_terrain_core.dart';
import 'jannati_terrain_edit_layer.dart';

/// Converts the CPU terrain source into renderer-owned buffers.
/// Rebuilds only when explicitly requested; callers must dispose the returned
/// geometry/material with the owning scene. No legacy GLB is involved.
class JannatiTerrainMeshAdapter {
  JannatiTerrainMeshAdapter._();

  static three.BufferGeometry buildGeometry(
    JannatiTerrainCore terrain, {
    JannatiTerrainEditLayer? edits,
  }) {
    final positions = <double>[];
    final indices = <int>[];
    for (var i = 0; i < terrain.mesh.vertices.length; i++) {
      final vertex = terrain.mesh.vertices[i];
      final y = edits?.heightAt(vertex.x, vertex.z) ?? vertex.y;
      positions
        ..add(vertex.x)
        ..add(y)
        ..add(vertex.z);
    }
    for (final face in terrain.mesh.triangles) {
      indices
        ..add(face.a)
        ..add(face.b)
        ..add(face.c);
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
    return geometry;
  }

  /// Replaces a displayed terrain mesh's geometry from the authoritative
  /// terrain/edit data, retaining its material and scene identity.
  ///
  /// This is a stroke-commit operation, not a per-pointer-move operation.
  /// Dirty bounds are exposed by the edit layer for the later partial-buffer
  /// path; until that path is implemented, normals are rebuilt consistently
  /// for the complete indexed surface.
  static void refreshMesh(
    three.Mesh mesh,
    JannatiTerrainCore terrain, {
    JannatiTerrainEditLayer? edits,
  }) {
    final previous = mesh.geometry;
    mesh.geometry = buildGeometry(terrain, edits: edits);
    previous?.dispose();
  }

  static three.Mesh buildMesh(
    JannatiTerrainCore terrain, {
    JannatiTerrainEditLayer? edits,
    int color = 0x568B45,
  }) {
    final material = three.MeshPhongMaterial({
      'color': color,
      'flatShading': false,
      'side': three.DoubleSide,
      'shininess': 7,
    });
    return three.Mesh(
      buildGeometry(terrain, edits: edits),
      material,
    )..name = 'jannati_independent_terrain_surface';
  }
}

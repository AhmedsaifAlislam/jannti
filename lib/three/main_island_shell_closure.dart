import 'dart:math' as math;

import 'jannati_terrain_core.dart';
import 'main_island_ground.dart';

/// Builds a low-cost closure only in the outer shell where the imported
/// walkable meadow has no triangle. Interior gaps are deliberately not
/// patched by this helper; protected lakes, mountains, river and plateau
/// remain authoritative exclusions.
class MainIslandShellClosure {
  static List<MainIslandGroundTriangle> build({
    required List<List<double>> outline,
    required MainIslandGroundSurface surface,
    required JannatiTerrainCore terrain,
    required String? Function(double x, double z) isExcluded,
    double sampleStep = 2.5,
    double patchRadius = 1.8,
    double boundaryBand = 7.5,
    double surfaceLift = 0.045,
  }) {
    if (outline.length < 3) {
      throw ArgumentError.value(outline.length, 'outline', 'needs 3 points');
    }
    if (!sampleStep.isFinite || sampleStep <= 0 ||
        !patchRadius.isFinite || patchRadius <= 0 ||
        !boundaryBand.isFinite || boundaryBand <= 0 ||
        !surfaceLift.isFinite) {
      throw ArgumentError('invalid shell closure dimensions');
    }
    final minX = outline.map((p) => p[0]).reduce((a, b) => a < b ? a : b);
    final maxX = outline.map((p) => p[0]).reduce((a, b) => a > b ? a : b);
    final minZ = outline.map((p) => p[1]).reduce((a, b) => a < b ? a : b);
    final maxZ = outline.map((p) => p[1]).reduce((a, b) => a > b ? a : b);
    final result = <MainIslandGroundTriangle>[];

    bool validPoint(double x, double z) =>
        MainIslandGroundSurface.containsPoint(outline, x, z) &&
        isExcluded(x, z) == null;

    List<double> vertex(double x, double z) {
      final existing = surface.sampleAt(x, z);
      final height = existing?.height ?? terrain.heightAt(x, z);
      return [x, height + surfaceLift, z];
    }

    // Match auditCoverage's exact origin and lattice, so every generated fan
    // is centered on the sample that the coverage audit actually missed.
    for (var x = minX; x <= maxX + 1e-8; x += sampleStep) {
      for (var z = minZ; z <= maxZ + 1e-8; z += sampleStep) {
        if (!MainIslandGroundSurface.containsPoint(outline, x, z)) continue;
        if (MainIslandGroundSurface.distanceToBoundary(outline, x, z) >
            boundaryBand) continue;
        if (isExcluded(x, z) != null || surface.sampleAt(x, z) != null) {
          continue;
        }
        const ringSegments = 16;
        final ring = <List<double>>[];
        for (var i = 0; i < ringSegments; i++) {
          final angle = (i / ringSegments) * 6.283185307179586;
          ring.add([
            x + math.cos(angle) * patchRadius,
            z + math.sin(angle) * patchRadius,
          ]);
        }
        final center = vertex(x, z);
        for (var i = 0; i < ring.length; i++) {
          final a = ring[i], b = ring[(i + 1) % ring.length];
          final midX = (a[0] + b[0]) * 0.5;
          final midZ = (a[1] + b[1]) * 0.5;
          final centroidX = (x + a[0] + b[0]) / 3;
          final centroidZ = (z + a[1] + b[1]) / 3;
          if (!validPoint(a[0], a[1]) || !validPoint(b[0], b[1]) ||
              !validPoint(midX, midZ) ||
              !validPoint(centroidX, centroidZ)) continue;
          final va = vertex(a[0], a[1]);
          final vb = vertex(b[0], b[1]);
          result.add(MainIslandGroundTriangle(
            center[0], center[1], center[2],
            va[0], va[1], va[2],
            vb[0], vb[1], vb[2],
            kind: MainIslandGroundKind.meadow,
          ));
        }
      }
    }
    return List<MainIslandGroundTriangle>.unmodifiable(result);
  }
}

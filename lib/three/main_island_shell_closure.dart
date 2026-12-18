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
    double step = 1.5,
    double boundaryBand = 7.5,
    double surfaceLift = 0.045,
  }) {
    if (outline.length < 3) {
      throw ArgumentError.value(outline.length, 'outline', 'needs 3 points');
    }
    if (!step.isFinite || step <= 0 ||
        !boundaryBand.isFinite || boundaryBand <= 0 ||
        !surfaceLift.isFinite) {
      throw ArgumentError('invalid shell closure dimensions');
    }
    final minX = outline.map((p) => p[0]).reduce((a, b) => a < b ? a : b);
    final maxX = outline.map((p) => p[0]).reduce((a, b) => a > b ? a : b);
    final minZ = outline.map((p) => p[1]).reduce((a, b) => a < b ? a : b);
    final maxZ = outline.map((p) => p[1]).reduce((a, b) => a > b ? a : b);
    final double startX = (minX / step).floor() * step;
    final double startZ = (minZ / step).floor() * step;
    final result = <MainIslandGroundTriangle>[];

    bool validPoint(double x, double z) =>
        MainIslandGroundSurface.containsPoint(outline, x, z) &&
        isExcluded(x, z) == null;

    void addIfUncovered(List<double> a, List<double> b, List<double> c) {
      final cx = (a[0] + b[0] + c[0]) / 3;
      final cz = (a[1] + b[1] + c[1]) / 3;
      if (!MainIslandGroundSurface.containsPoint(outline, cx, cz)) return;
      if (MainIslandGroundSurface.distanceToBoundary(outline, cx, cz) >
          boundaryBand) return;
      if (surface.sampleAt(cx, cz) != null) return;
      final ab = [(a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5];
      final bc = [(b[0] + c[0]) * 0.5, (b[1] + c[1]) * 0.5];
      final ca = [(c[0] + a[0]) * 0.5, (c[1] + a[1]) * 0.5];
      for (final p in [a, b, c, ab, bc, ca, [cx, cz]]) {
        if (!validPoint(p[0], p[1])) return;
      }
      List<double> vertex(List<double> p) {
        final existing = surface.sampleAt(p[0], p[1]);
        final height = existing?.height ?? terrain.heightAt(p[0], p[1]);
        return [p[0], height + surfaceLift, p[1]];
      }
      final va = vertex(a), vb = vertex(b), vc = vertex(c);
      result.add(MainIslandGroundTriangle(
        va[0], va[1], va[2], vb[0], vb[1], vb[2], vc[0], vc[1], vc[2],
        kind: MainIslandGroundKind.meadow,
      ));
    }

    for (var x = startX; x + step <= maxX + 1e-8; x += step) {
      for (var z = startZ; z + step <= maxZ + 1e-8; z += step) {
        final a = [x, z], b = [x + step, z];
        final c = [x + step, z + step], d = [x, z + step];
        addIfUncovered(a, b, c);
        addIfUncovered(a, c, d);
      }
    }
    return List<MainIslandGroundTriangle>.unmodifiable(result);
  }
}

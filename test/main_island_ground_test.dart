import 'package:flutter_test/flutter_test.dart';
import 'package:jannti/three/main_island_ground.dart';

void main() {
  const square = <List<double>>[
    [-2, -2],
    [2, -2],
    [2, 2],
    [-2, 2],
  ];

  group('Main island ground surface', () {
    test('accepts interior and boundary points, rejects exterior points', () {
      expect(MainIslandGroundSurface.containsPoint(square, 0, 0), isTrue);
      expect(MainIslandGroundSurface.containsPoint(square, 2, 0), isTrue);
      expect(MainIslandGroundSurface.containsPoint(square, -2, -2), isTrue);
      expect(MainIslandGroundSurface.containsPoint(square, 2.001, 0), isFalse);
      expect(MainIslandGroundSurface.containsPoint(square, 0, -2.01), isFalse);
    });

    test('samples a sloped surface by barycentric interpolation', () {
      final surface = MainIslandGroundSurface(
        outline: square,
        triangles: const [
          MainIslandGroundTriangle(-2, 0, -2, 2, 2, -2, 2, 4, 2),
          MainIslandGroundTriangle(-2, 0, -2, 2, 4, 2, -2, 2, 2),
        ],
      );
      expect(surface.heightAt(0, 0), closeTo(2, 1e-8));
      expect(surface.heightAt(1, -1), closeTo(2.0, 1e-8));
    });

    test('returns a normalized upward normal from the same winning triangle', () {
      final surface = MainIslandGroundSurface(
        outline: square,
        triangles: const [
          MainIslandGroundTriangle(
            -2, 0, -2, 2, 2, -2, 2, 4, 2,
            kind: MainIslandGroundKind.path,
          ),
          MainIslandGroundTriangle(-2, 0, -2, 2, 4, 2, -2, 2, 2),
        ],
      );
      final sample = surface.sampleAt(0, 0)!;
      expect(sample.height, closeTo(2, 1e-8));
      expect(sample.kind, MainIslandGroundKind.path);
      expect(sample.normalY, greaterThan(0));
      expect(
        sample.normalX * sample.normalX +
            sample.normalY * sample.normalY +
            sample.normalZ * sample.normalZ,
        closeTo(1, 1e-8),
      );
      expect(surface.heightAt(0, 0), sample.height);
      expect(surface.kindAt(0, 0), sample.kind);
      expect(surface.normalAt(0, 0), (
        sample.normalX, sample.normalY, sample.normalZ
      ));
    });

    test('returns null where the polygon has no ground triangle', () {
      final surface = MainIslandGroundSurface(
        outline: square,
        triangles: const [
          MainIslandGroundTriangle(-2, 0, -2, 0, 0, -2, -2, 0, 0),
        ],
      );
      expect(surface.heightAt(1.5, 1.5), isNull);
    });

    test('reports expected-ground coverage and height range', () {
      final surface = MainIslandGroundSurface(
        outline: square,
        triangles: const [
          MainIslandGroundTriangle(-2, 1, -2, 2, 1, -2, 2, 1, 2),
          MainIslandGroundTriangle(-2, 1, -2, 2, 1, 2, -2, 1, 2),
        ],
      );
      final audit = surface.auditCoverage(
        step: 1,
        include: (x, z) => !(x == 0 && z == 0),
      );
      expect(audit.expectedSamples, 24);
      expect(audit.coveredSamples, 24);
      expect(audit.uncoveredSamples, 0);
      expect(audit.coverageRatio, 1);
      expect(audit.minimumHeight, 1);
      expect(audit.maximumHeight, 1);
    });

    test('reports coordinates for uncovered expected-ground samples', () {
      final surface = MainIslandGroundSurface(
        outline: square,
        triangles: const [
          MainIslandGroundTriangle(-2, 0, -2, 0, 0, -2, -2, 0, 0),
        ],
      );
      final uncovered = <List<double>>[];
      final audit = surface.auditCoverage(
        step: 1,
        include: (x, z) => true,
        onUncovered: (x, z) => uncovered.add(<double>[x, z]),
      );
      expect(audit.uncoveredSamples, greaterThan(0));
      expect(uncovered, hasLength(audit.uncoveredSamples));
      expect(
        uncovered.any((point) => point[0] == 1.0 && point[1] == 1.0),
        isTrue,
      );
    });

    test('classifies uncovered samples by distance to the shell perimeter', () {
      final surface = MainIslandGroundSurface(
        outline: square,
        triangles: const [
          MainIslandGroundTriangle(-2, 0, -2, 0, 0, -2, -2, 0, 0),
        ],
      );
      final audit = surface.auditCoverage(
        step: 1,
        include: (x, z) => true,
        shellEdgeTolerance: 0.5,
      );
      expect(audit.uncoveredSamples,
          audit.shellEdgeUncoveredSamples + audit.interiorUncoveredSamples);
      expect(audit.shellEdgeUncoveredSamples, greaterThan(0));
      expect(audit.interiorUncoveredSamples, greaterThan(0));
      expect(MainIslandGroundSurface.distanceToBoundary(square, 0, 0), 2);
    });

    test('measures only the external boundary, not shared triangle edges', () {
      final surface = MainIslandGroundSurface(
        outline: square,
        triangles: const [
          MainIslandGroundTriangle(-2, 0, -2, 2, 0, -2, 2, 0, 2),
          MainIslandGroundTriangle(-2, 0, -2, 2, 0, 2, -2, 0, 2),
        ],
      );
      // The point lies on the shared diagonal, but is two units from the
      // external square boundary. A shared-edge implementation returns zero.
      expect(surface.distanceToWalkableBoundary(0, 0), closeTo(2, 1e-8));
      expect(surface.distanceToWalkableBoundary(0, -3), closeTo(1, 1e-8));
      final nearest = surface.nearestWalkableBoundaryPoint(0, 0)!;
      expect(nearest.distance, closeTo(2, 1e-8));
      expect(nearest.x, closeTo(0, 1e-8));
      expect(nearest.z.abs(), closeTo(2, 1e-8));
      expect(
        {nearest.ax, nearest.az, nearest.bx, nearest.bz},
        containsAll(<double>[-2, 2]),
      );
    });

    test('uses the highest surface when triangles overlap', () {
      final surface = MainIslandGroundSurface(
        outline: square,
        triangles: const [
          MainIslandGroundTriangle(-2, 0, -2, 2, 0, -2, 0, 0, 2),
          MainIslandGroundTriangle(-2, 0.2, -2, 2, 0.2, -2, 0, 0.2, 2),
        ],
      );
      expect(surface.heightAt(0, 0), closeTo(0.2, 1e-8));
    });

    test('does not return a sample for an uncovered point', () {
      final surface = MainIslandGroundSurface(
        outline: square,
        triangles: const [
          MainIslandGroundTriangle(-2, 0, -2, 0, 0, -2, -2, 0, 0),
        ],
      );
      expect(surface.sampleAt(1.5, 1.5), isNull);
      expect(surface.normalAt(1.5, 1.5), isNull);
      expect(surface.kindAt(1.5, 1.5), isNull);
    });

    test('ignores steep side faces when selecting walkable ground', () {
      final surface = MainIslandGroundSurface(
        outline: square,
        triangles: const [
          MainIslandGroundTriangle(-2, 0, -2, 2, 0, -2, 0, 0, 2),
          MainIslandGroundTriangle(-2, 5, -2, 2, 5, -2, 0, 105, 2),
        ],
      );
      expect(surface.heightAt(0, 0), closeTo(0, 1e-8));
    });
    test('reports intentionally excluded samples separately from ground gaps', () {
      final surface = MainIslandGroundSurface(
        outline: square,
        triangles: const [
          MainIslandGroundTriangle(-2, 0, -2, 2, 0, -2, 2, 0, 2),
          MainIslandGroundTriangle(-2, 0, -2, 2, 0, 2, -2, 0, 2),
        ],
      );
      var excluded = 0;
      final audit = surface.auditCoverage(
        step: 1,
        include: (x, z) => !(x == 0 && z == 0),
        onExcluded: (x, z) => excluded++,
      );
      expect(excluded, 1);
      expect(audit.expectedSamples, 24);
      expect(audit.uncoveredSamples, 0);
    });

  });
}

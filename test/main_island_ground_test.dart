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

    test('returns null where the polygon has no ground triangle', () {
      final surface = MainIslandGroundSurface(
        outline: square,
        triangles: const [
          MainIslandGroundTriangle(-2, 0, -2, 0, 0, -2, -2, 0, 0),
        ],
      );
      expect(surface.heightAt(1.5, 1.5), isNull);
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
  });
}

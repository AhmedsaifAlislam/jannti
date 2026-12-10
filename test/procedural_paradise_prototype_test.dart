import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:jannti/three/procedural_paradise_prototype.dart';

void main() {
  group('Procedural paradise main island', () {
    test('shoreline eases down without a continuous raised mountain ring', () {
      const radiusX = 92.0;
      const radiusZ = 72.0;
      final edgeHeights = <double>[];
      for (var i = 0; i < 48; i++) {
        final angle = i * math.pi * 2 / 48;
        final wobble = 1 +
            0.025 * math.sin(angle * 7) +
            0.018 * math.cos(angle * 11);
        edgeHeights.add(ProceduralParadisePrototype.terrainHeightAt(
          math.cos(angle) * radiusX * wobble,
          math.sin(angle) * radiusZ * wobble,
          radiusX: radiusX,
          radiusZ: radiusZ,
        ));
      }
      expect(edgeHeights.reduce((a, b) => a > b ? a : b) -
              edgeHeights.reduce((a, b) => a < b ? a : b),
          lessThan(0.08));
      expect(edgeHeights.reduce((a, b) => a > b ? a : b), lessThan(0.2));
    });

    test('interior landforms rise above the shoreline and remain asymmetric', () {
      const radiusX = 92.0;
      const radiusZ = 72.0;
      double height(double x, double z) =>
          ProceduralParadisePrototype.terrainHeightAt(
            x, z, radiusX: radiusX, radiusZ: radiusZ,
          );

      final shoreline = height(radiusX, 0);
      final westernHighland = height(-0.25 * radiusX, -0.12 * radiusZ);
      final easternCounterpoint = height(0.25 * radiusX, 0.12 * radiusZ);
      expect(westernHighland, greaterThan(shoreline + 2.0));
      expect((westernHighland - easternCounterpoint).abs(), greaterThan(0.35));
      expect(height(0, 0), greaterThan(shoreline + 1.0));
    });

    test('builds one connected terrain and a layered cliff surface', () {
      final island = ProceduralParadisePrototype.build();
      final names = island.children.map((child) => child.name).toSet();
      expect(names, contains('prototype_continuous_terrain'));
      expect(names, contains('prototype_layered_cliff'));
      expect(names, contains('prototype_continuous_river'));
      expect(island.children.length, greaterThanOrEqualTo(7));
    });
  });
}

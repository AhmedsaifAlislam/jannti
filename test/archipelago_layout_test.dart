import 'package:flutter_test/flutter_test.dart';
import 'package:jannti/three/archipelago_layout.dart';

void main() {
  group('Archipelago camera projection', () {
    const anchors = <ArchipelagoScreenSpot>[
      (nx: -0.92, ny: 0.70, depthFactor: 0.66),
      (nx: -0.42, ny: 0.91, depthFactor: 0.78),
      (nx: 0.38, ny: 0.91, depthFactor: 0.82),
      (nx: 0.91, ny: 0.62, depthFactor: 0.72),
      (nx: 0.96, ny: 0.02, depthFactor: 0.84),
      (nx: 0.48, ny: -0.84, depthFactor: 0.76),
      (nx: -0.34, ny: -0.91, depthFactor: 0.68),
      (nx: -0.91, ny: -0.58, depthFactor: 0.86),
      (nx: -0.96, ny: 0.02, depthFactor: 0.74),
    ];

    test('all nine anchors stay finite in landscape and portrait', () {
      for (final viewport in [(1231.0, 713.0), (393.0, 873.0)]) {
        final points = ArchipelagoLayout.project(
          camera: (150, 172, 180),
          target: (0, 2, 0),
          width: viewport.$1,
          height: viewport.$2,
          homeDistance: 221,
          spots: anchors,
        );
        expect(points, hasLength(9));
        for (var i = 0; i < points.length; i++) {
          final point = points[i];
          expect(point.x.isFinite && point.y.isFinite && point.z.isFinite, isTrue);
          expect(point.depth, closeTo(221 * anchors[i].depthFactor, 1e-8));
          expect(point.screenX, closeTo(anchors[i].nx, 1e-9));
          expect(point.screenY, closeTo(anchors[i].ny, 1e-9));
        }
      }
    });

    test('projected world points round-trip to their normalized screen anchors', () {
      final points = ArchipelagoLayout.project(
        camera: (150, 172, 180),
        target: (0, 2, 0),
        width: 1231,
        height: 713,
        homeDistance: 221,
        spots: anchors,
      );
      for (var i = 0; i < points.length; i++) {
        expect(points[i].screenX, closeTo(anchors[i].nx, 1e-9));
        expect(points[i].screenY, closeTo(anchors[i].ny, 1e-9));
      }
    });

    test('anchors outside the normalized viewport are rejected', () {
      expect(
        () => ArchipelagoLayout.project(
          camera: (150, 172, 180),
          target: (0, 2, 0),
          width: 1231,
          height: 713,
          homeDistance: 221,
          spots: const [(nx: 1.2, ny: 0, depthFactor: 0.7)],
        ),
        throwsArgumentError,
      );
    });

    test('depth bands remain distinct and within the authored range', () {
      final points = ArchipelagoLayout.project(
        camera: (150, 172, 180),
        target: (0, 2, 0),
        width: 1231,
        height: 713,
        homeDistance: 221,
        spots: anchors,
      );
      final depths = points.map((point) => point.depth).toList()..sort();
      expect(depths.first, closeTo(145.86, 1e-2));
      expect(depths.last, closeTo(190.06, 1e-2));
      expect(depths.toSet(), hasLength(anchors.length));
    });

    test('field of view switches predictably by orientation', () {
      expect(
        ArchipelagoLayout.verticalFov(
          ArchipelagoLayout.aspectRatio(1231, 713),
        ),
        44,
      );
      expect(
        ArchipelagoLayout.verticalFov(
          ArchipelagoLayout.aspectRatio(393, 873),
        ),
        56,
      );
    });

    test('invalid viewport and coincident camera target are rejected', () {
      expect(() => ArchipelagoLayout.aspectRatio(0, 700), throwsArgumentError);
      expect(
        () => ArchipelagoLayout.project(
          camera: (1, 1, 1),
          target: (1, 1, 1),
          width: 1200,
          height: 700,
          homeDistance: 221,
          spots: anchors,
        ),
        throwsArgumentError,
      );
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:jannti/three/jannati_terrain_core.dart';
import 'package:jannti/three/jannati_terrain_edit_layer.dart';

void main() {
  const boundary = <List<double>>[
    [-30, -30], [30, -30], [30, 30], [-30, 30],
  ];

  JannatiTerrainCore makeBase() => JannatiTerrainCore(
        boundary: boundary,
        broadRelief: 0,
        mediumRelief: 0,
        fineRelief: 0,
        coastDrop: 0,
        maxEdgeLength: 4,
      );

  group('JannatiTerrainEditLayer', () {
    test('raises and lowers the base without mutating it', () {
      final base = makeBase();
      final layer = JannatiTerrainEditLayer(base);
      final original = base.heightAt(0, 0);
      expect(layer.applyStroke(
        mode: JannatiTerrainEditMode.raise,
        points: const [[0, 0]],
        radius: 5,
        strength: 0.5,
      ), isTrue);
      expect(layer.heightAt(0, 0), greaterThan(original));
      expect(base.heightAt(0, 0), original);
      layer.applyStroke(
        mode: JannatiTerrainEditMode.lower,
        points: const [[0, 0]],
        radius: 5,
        strength: 0.2,
      );
      expect(layer.heightAt(0, 0), closeTo(original + 0.3, 1e-8));
    });

    test('interpolates long pointer movement into a continuous stroke', () {
      final layer = JannatiTerrainEditLayer(makeBase());
      layer.applyStroke(
        mode: JannatiTerrainEditMode.raise,
        points: const [[-15, 0], [15, 0]],
        radius: 2,
        strength: 0.4,
      );
      expect(layer.heightAt(0, 0), greaterThan(-2.15));
      expect(layer.heightAt(-14, 0), greaterThan(-2.15));
      expect(layer.heightAt(14, 0), greaterThan(-2.15));
      expect(layer.lastDirtyBounds, isNotNull);
      expect(layer.lastDirtyBounds!.contains(0, 0), isTrue);
    });

    test('flattens toward the requested target with a soft falloff', () {
      final layer = JannatiTerrainEditLayer(makeBase());
      layer.applyStroke(
        mode: JannatiTerrainEditMode.flatten,
        points: const [[0, 0]],
        radius: 8,
        strength: 1,
        targetHeight: 3,
      );
      expect(layer.heightAt(0, 0), closeTo(3, 1e-8));
      expect(layer.heightAt(7, 0), lessThan(3));
      expect(layer.heightAt(9, 0), closeTo(-2.15, 1e-8));
    });

    test('smooth brush reduces a raised peak toward its local neighborhood', () {
      final layer = JannatiTerrainEditLayer(makeBase());
      layer.applyStroke(
        mode: JannatiTerrainEditMode.raise,
        points: const [[0, 0]],
        radius: 7,
        strength: 1,
      );
      final peakBefore = layer.heightAt(0, 0);
      layer.applyStroke(
        mode: JannatiTerrainEditMode.smooth,
        points: const [[0, 0]],
        radius: 6,
        strength: 0.8,
      );
      expect(layer.heightAt(0, 0), lessThan(peakBefore));
      expect(layer.heightAt(0, 0), greaterThan(-2.15));
    });

    test('undo and redo operate on complete strokes', () {
      final layer = JannatiTerrainEditLayer(makeBase());
      final original = layer.heightAt(0, 0);
      layer.applyStroke(
        mode: JannatiTerrainEditMode.raise,
        points: const [[0, 0], [3, 0]],
        radius: 4,
        strength: 0.4,
      );
      final edited = layer.heightAt(0, 0);
      expect(layer.undo(), isTrue);
      expect(layer.heightAt(0, 0), original);
      expect(layer.canRedo, isTrue);
      expect(layer.redo(), isTrue);
      expect(layer.heightAt(0, 0), edited);
      expect(layer.undo(), isTrue);
      expect(layer.undo(), isFalse);
    });

    test('serializes and restores editable strokes deterministically', () {
      final base = makeBase();
      final original = JannatiTerrainEditLayer(base);
      original.applyStroke(
        mode: JannatiTerrainEditMode.raise,
        points: const [[-3, 1], [4, 2]],
        radius: 3,
        strength: 0.6,
      );
      original.applyStroke(
        mode: JannatiTerrainEditMode.flatten,
        points: const [[0, 0]],
        radius: 5,
        strength: 0.25,
        targetHeight: 1.2,
      );
      final restored = JannatiTerrainEditLayer.fromJson(
        base,
        Map<String, dynamic>.from(original.toJson()),
      );
      for (final point in const [[-3.0, 1.0], [0.0, 0.0], [8.0, 2.0]]) {
        expect(restored.heightAt(point[0], point[1]),
            closeTo(original.heightAt(point[0], point[1]), 1e-9));
      }
      expect(restored.undoCount, 2);
    });

    test('surface query returns edited height and an upward unit normal', () {
      final layer = JannatiTerrainEditLayer(makeBase());
      layer.applyStroke(
        mode: JannatiTerrainEditMode.raise,
        points: const [[0, 0]],
        radius: 6,
        strength: 0.7,
      );
      final sample = layer.sampleAt(0, 0)!;
      expect(sample.height, greaterThan(-2.15));
      expect(sample.normalY, greaterThan(0));
      expect(
        sample.normalX * sample.normalX +
            sample.normalY * sample.normalY +
            sample.normalZ * sample.normalZ,
        closeTo(1, 1e-8),
      );
      expect(layer.sampleAt(100, 100), isNull);
    });

    test('rejects invalid brush and serialized data', () {
      final layer = JannatiTerrainEditLayer(makeBase());
      expect(
        () => layer.applyStroke(
          mode: JannatiTerrainEditMode.raise,
          points: const [[0, 0]],
          radius: 0,
        ),
        throwsArgumentError,
      );
      expect(
        () => JannatiTerrainEditLayer.fromJson(
          makeBase(),
          <String, dynamic>{'version': 9, 'strokes': []},
        ),
        throwsFormatException,
      );
    });

    test('ignores strokes entirely outside the island', () {
      final layer = JannatiTerrainEditLayer(makeBase());
      expect(layer.applyStroke(
        mode: JannatiTerrainEditMode.raise,
        points: const [[100, 100]],
        radius: 4,
      ), isFalse);
      expect(layer.undoCount, 0);
    });
  });
}

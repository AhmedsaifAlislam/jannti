import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:jannti/three/procedural_paradise_prototype.dart';
import 'package:three_dart_flutterflow/three_dart.dart' as three;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  three.Mesh meshNamed(three.Object3D root, String name) {
    three.Mesh? found;
    root.traverse((object) {
      if (object is three.Mesh && object.name == name) found = object;
    });
    return found ?? (throw StateError('Mesh not found: $name'));
  }

  group('هندسة الجزيرة الإجرائية', () {
    late three.Group island;
    late three.Mesh terrain;
    late three.Mesh cliff;
    late three.Mesh water;
    late three.Mesh waterfall;
    late three.Mesh bridge;

    setUp(() {
      island = ProceduralParadisePrototype.build();
      terrain = meshNamed(island, 'prototype_continuous_terrain');
      cliff = meshNamed(island, 'prototype_continuous_cliff');
      water = meshNamed(island, 'prototype_river_surface');
      waterfall = meshNamed(island, 'prototype_connected_waterfall');
      bridge = meshNamed(island, 'prototype_low_sandy_bridge');
    });

    test('الجسر منخفض ومتمركز عند تقاطع المسار والنهر', () {
      expect(bridge.position.x, closeTo(0.0736 * 92, 1e-3));
      expect(bridge.position.z, closeTo(0.2579 * 72, 1e-3));
      expect(bridge.position.y.isFinite, isTrue);
      expect(bridge.geometry, isNotNull);
    });

    test('توزيع الجزيرة الرئيسية يحتوي 11 شجرة صنوبر', () {
      var treeCount = 0;
      island.traverse((object) {
        if (object is three.Group &&
            object.name.startsWith('prototype_tree_')) {
          treeCount++;
        }
      });
      expect(treeCount, 11);
    });

    test('الضفاف النباتية والحجرية تُبنى بأعداد ثابتة', () {
      var bankStones = 0;
      var understoryClusters = 0;
      var understoryLeaves = 0;
      var understoryBlooms = 0;
      island.traverse((object) {
        if (object is three.Mesh && object.name.startsWith('prototype_riverbank_stone_')) {
          bankStones++;
        }
        if (object is three.Group && object.name.startsWith('prototype_understory_cluster_')) {
          understoryClusters++;
        }
        if (object is three.Mesh && object.name.startsWith('prototype_understory_leaf_')) {
          understoryLeaves++;
        }
        if (object is three.Mesh && object.name.startsWith('prototype_understory_bloom_')) {
          understoryBlooms++;
        }
      });
      expect(bankStones, 18);
      expect(understoryClusters, 10);
      expect(understoryLeaves, 30);
      expect(understoryBlooms, 10);
    });

    test('كل رؤوس الأسطح المولدة أعداد منتهية', () {
      for (final mesh in [terrain, cliff, water, waterfall]) {
        final geometry = mesh.geometry!;
        final position = geometry.getAttribute('position')!;
        for (var i = 0; i < position.count; i++) {
          expect(position.getX(i).isFinite, isTrue, reason: '${mesh.name} x[$i]');
          expect(position.getY(i).isFinite, isTrue, reason: '${mesh.name} y[$i]');
          expect(position.getZ(i).isFinite, isTrue, reason: '${mesh.name} z[$i]');
        }
        expect(geometry.boundingBox, isNotNull, reason: mesh.name);
        expect(geometry.boundingSphere, isNotNull, reason: mesh.name);
      }
    });

    test('محيط التضاريس وأعلى الجرف يستخدمان الرؤوس نفسها', () {
      const segments = 96;
      const rings = 36;
      final terrainPosition = terrain.geometry!.getAttribute('position')!;
      final cliffPosition = cliff.geometry!.getAttribute('position')!;

      for (var segment = 0; segment < segments; segment++) {
        final terrainIndex = rings * segments + segment;
        final cliffIndex = segment * 2;
        expect(
          terrainPosition.getX(terrainIndex),
          closeTo(cliffPosition.getX(cliffIndex), 1e-5),
          reason: 'shoreline x[$segment]',
        );
        expect(
          terrainPosition.getY(terrainIndex),
          closeTo(cliffPosition.getY(cliffIndex), 1e-5),
          reason: 'shoreline y[$segment]',
        );
        expect(
          terrainPosition.getZ(terrainIndex),
          closeTo(cliffPosition.getZ(cliffIndex), 1e-5),
          reason: 'shoreline z[$segment]',
        );
      }
    });

    test('كل ضفة نهر تتبع ارتفاع التضاريس عند رأسها الفعلي', () {
      final position = water.geometry!.getAttribute('position')!;
      for (var i = 0; i < position.count; i++) {
        final x = position.getX(i);
        final y = position.getY(i);
        final z = position.getZ(i);
        final terrainY = ProceduralParadisePrototype.terrainHeightAt(
          x,
          z,
          radiusX: 92,
          radiusZ: 72,
        );
        expect(
          y,
          closeTo(terrainY + 0.20, 2e-4),
          reason: 'river bank vertex $i',
        );
      }
    });

    test('مصب النهر يقع على محيط الجزيرة الفعلي', () {
      final position = water.geometry!.getAttribute('position')!;
      final left = position.count - 2;
      final right = position.count - 1;
      double radialDistance(int index) {
        final x = position.getX(index) / 92;
        final z = position.getZ(index) / 72;
        return math.sqrt(x * x + z * z);
      }
      double shorelineRadius(int index) {
        final x = position.getX(index) / 92;
        final z = position.getZ(index) / 72;
        final angle = math.atan2(z, x);
        return 1 + 0.025 * math.sin(angle * 7) +
            0.018 * math.cos(angle * 11);
      }
      final leftGap = shorelineRadius(left) - radialDistance(left);
      final rightGap = shorelineRadius(right) - radialDistance(right);

      // At least one bank reaches the perimeter; neither bank may extend
      // beyond it. The final cross-section is clipped to the real shoreline.
      expect(math.min(leftGap, rightGap), closeTo(0, 1e-4));
      expect(leftGap, greaterThanOrEqualTo(-1e-4));
      expect(rightGap, greaterThanOrEqualTo(-1e-4));
    });


    test('مجرى النهر متصل بعرض صالح ولا يحتوي مقاطع مطوية', () {
      final geometry = water.geometry!;
      final position = geometry.getAttribute('position')!;
      final indices = geometry.index!;
      const sections = 73;

      expect(position.count, sections * 2);
      expect(indices.count, (sections - 1) * 6);

      for (var section = 0; section < sections; section++) {
        final left = section * 2;
        final right = left + 1;
        final dx = position.getX(left) - position.getX(right);
        final dy = position.getY(left) - position.getY(right);
        final dz = position.getZ(left) - position.getZ(right);
        final width = math.sqrt(dx * dx + dy * dy + dz * dz);
        expect(width, greaterThan(3.0), reason: 'river width at section $section');
        expect(width, lessThan(5.0), reason: 'river width at section $section');
      }

      for (var i = 0; i < indices.count; i += 3) {
        final a = indices.getX(i)!.toInt();
        final b = indices.getX(i + 1)!.toInt();
        final c = indices.getX(i + 2)!.toInt();
        expect(a, inInclusiveRange(0, position.count - 1));
        expect(b, inInclusiveRange(0, position.count - 1));
        expect(c, inInclusiveRange(0, position.count - 1));

        final ab = (
          position.getX(b) - position.getX(a),
          position.getY(b) - position.getY(a),
          position.getZ(b) - position.getZ(a),
        );
        final ac = (
          position.getX(c) - position.getX(a),
          position.getY(c) - position.getY(a),
          position.getZ(c) - position.getZ(a),
        );
        final crossX = ab.$2 * ac.$3 - ab.$3 * ac.$2;
        final crossY = ab.$3 * ac.$1 - ab.$1 * ac.$3;
        final crossZ = ab.$1 * ac.$2 - ab.$2 * ac.$1;
        final twiceArea = math.sqrt(
          crossX * crossX + crossY * crossY + crossZ * crossZ,
        );
        expect(twiceArea, greaterThan(1e-5), reason: 'river triangle $i');
      }
    });

    test('الشلال يبدأ من ضفتي آخر مقطع ويتجه مع تدفق النهر', () {
      final river = water.geometry!.getAttribute('position')!;
      final fall = waterfall.geometry!.getAttribute('position')!;
      final left = river.count - 2;
      final right = river.count - 1;

      for (final pair in [(left, 0), (right, 1)]) {
        expect(fall.getX(pair.$2), closeTo(river.getX(pair.$1), 1e-5));
        expect(fall.getY(pair.$2), closeTo(river.getY(pair.$1), 1e-5));
        expect(fall.getZ(pair.$2), closeTo(river.getZ(pair.$1), 1e-5));
      }

      final lowerLeftX = fall.getX(2);
      final lowerLeftZ = fall.getZ(2);
      final lowerRightX = fall.getX(3);
      final lowerRightZ = fall.getZ(3);
      final topWidthX = fall.getX(1) - fall.getX(0);
      final topWidthZ = fall.getZ(1) - fall.getZ(0);
      final lowerWidthX = lowerRightX - lowerLeftX;
      final lowerWidthZ = lowerRightZ - lowerLeftZ;

      // The width vector stays parallel through the sheet; the waterfall's
      // centre drifts downstream rather than along a hard-coded world axis.
      expect(
        topWidthX * lowerWidthZ - topWidthZ * lowerWidthX,
        closeTo(0, 1e-4),
      );
      expect(
        (lowerLeftX + lowerRightX) / 2,
        isNot(closeTo((fall.getX(0) + fall.getX(1)) / 2, 1e-4)),
      );
      expect(fall.getY(2), lessThan(fall.getY(0)));
      expect(fall.getY(3), lessThan(fall.getY(1)));
    });
  });
}


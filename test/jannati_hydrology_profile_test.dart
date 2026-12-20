import 'package:flutter_test/flutter_test.dart';
import 'package:jannti/three/jannati_terrain_core.dart';
import 'package:jannti/three/jannati_hydrology_profile.dart';
import 'package:jannti/three/jannati_hydrology_field.dart';
import 'package:jannti/three/celestial_river_route.dart';
import 'package:jannti/three/nature_layout.dart';

void main() {
  const boundary = <List<double>>[
    [-110, -95], [110, -95], [110, 95], [-110, 95],
  ];
  late JannatiTerrainCore terrain;
  late JannatiHydrologyProfile hydrology;
  late JannatiHydrologyField field;

  setUp(() {
    field = JannatiHydrologyField();
    terrain = JannatiTerrainCore(
      boundary: boundary,
      baseHeight: -0.04,
      broadRelief: 0.35,
      mediumRelief: 0.08,
      fineRelief: 0.01,
      maxEdgeLength: 3,
      heightModifier: field.deformHeightAt,
    );
    hydrology = JannatiHydrologyProfile(terrain: terrain, field: field);
  });

  test('river bed is below water and channel blends back into terrain', () {
    final p = kCelestialRiverRoute.samples[80];
    final centre = hydrology.sampleRiver(p.x, p.z)!;
    expect(centre.bedHeight, lessThan(centre.waterHeight));
    expect(centre.channelWeight, closeTo(1, 1e-6));
    expect(centre.waterHeight - centre.bedHeight, greaterThanOrEqualTo(0.179));
    expect(centre.waterWeight, greaterThan(0.99));
    final lateral = p.offset(0.8);
    final direct = hydrology.sampleRiverAtRoute(
      lateral[0],
      lateral[1],
      routeSample: p,
    )!;
    final nearest = hydrology.sampleRiver(lateral[0], lateral[1])!;
    expect(direct.bedHeight, closeTo(nearest.bedHeight, 0.03));
    final outside = p.offset(kCelestialRiverRoute.halfWidthAt(p.s) + 4);
    final bank = hydrology.sampleRiver(outside[0], outside[1])!;
    expect(bank.channelWeight, closeTo(0, 1e-6));
    expect(bank.bedHeight, closeTo(terrain.sampleAt(outside[0], outside[1])!.height, 1e-6));
    expect(bank.bankHeight, closeTo(bank.groundHeight, 1e-6));
  });

  test('lake basin lowers beneath water and blends into the outer shore', () {
    final lake = kNatureLakes.first;
    final centre = hydrology.sampleLake(lake[0], lake[1])!;
    expect(centre.bedHeight, lessThan(centre.waterHeight));
    expect(centre.waterWeight, greaterThan(0.99));
    expect(centre.channelWeight, closeTo(1, 1e-6));
    expect(
      centre.waterHeight - centre.bedHeight,
      greaterThanOrEqualTo(0.179),
    );

    final innerShore = hydrology.sampleLake(
      lake[0] + lake[2],
      lake[1],
    )!;
    expect(innerShore.bedHeight, lessThan(innerShore.groundHeight));
    expect(innerShore.bankHeight, closeTo(innerShore.bedHeight, 1e-6));

    final outerShore = hydrology.sampleLake(
      lake[0] + lake[3] + hydrology.shoreTransitionWidth + 0.25,
      lake[1],
    )!;
    expect(outerShore.waterWeight, closeTo(0, 1e-6));
    expect(
      outerShore.bedHeight,
      closeTo(terrain.sampleAt(
        lake[0] + lake[3] + hydrology.shoreTransitionWidth + 0.25,
        lake[1],
      )!.height, 1e-6),
    );
    expect(outerShore.bankHeight, closeTo(outerShore.groundHeight, 1e-6));
  });

  test('river and both lake basins are baked into the Terrain Core mesh', () {
    final productionField = JannatiHydrologyField();
    final productionTerrain = JannatiTerrainCore(
      boundary: kNatureOutline,
      baseHeight: -0.04,
      broadRelief: 1.15,
      mediumRelief: 0.32,
      fineRelief: 0.04,
      coastDrop: 0.68,
      coastWidth: 10.5,
      maxEdgeLength: 3.0,
      lookupCellSize: 8.0,
      heightModifier: productionField.deformHeightAt,
    );
    final productionHydrology = JannatiHydrologyProfile(
      terrain: productionTerrain,
      field: productionField,
    );
    for (final routeSample in kCelestialRiverRoute.samples.where((s) => s.s > 8 && s.s < kCelestialRiverRoute.length - 8).where((s) => (s.s % 12) < 0.5)) {
      final natural = productionTerrain.baseHeightAt(routeSample.x, routeSample.z);
      final carved = productionTerrain.sampleAt(routeSample.x, routeSample.z)!.height;
      expect(carved, lessThan(natural - 0.25));
      final water = productionHydrology.sampleRiver(routeSample.x, routeSample.z)!;
      expect(water.bedHeight, closeTo(carved, 1e-6));
      expect(water.waterHeight - water.bedHeight, greaterThanOrEqualTo(0.179));
    }
    for (var i = 0; i < kNatureLakes.length; i++) {
      final lake = kNatureLakes[i];
      final natural = productionTerrain.baseHeightAt(lake[0], lake[1]);
      final carved = productionTerrain.sampleAt(lake[0], lake[1])!.height;
      expect(carved, lessThan(natural - 0.40));
      final sample = productionHydrology.sampleLake(lake[0], lake[1], lakeIndex: i)!;
      expect(sample.bedHeight, closeTo(carved, 1e-6));
      expect(sample.waterHeight - sample.bedHeight, greaterThanOrEqualTo(0.179));
    }
  });

  test('height modifiers are baked into generated mesh and sampled consistently', () {
    final modified = JannatiTerrainCore(
      boundary: boundary,
      baseHeight: 0,
      broadRelief: 0,
      mediumRelief: 0,
      fineRelief: 0,
      maxEdgeLength: 2,
      heightModifier: (x, z, natural) => natural - (x.abs() < 3 ? 1.0 : 0.0),
    );
    for (final vertex in modified.mesh.vertices) {
      expect(vertex.y, closeTo(modified.heightAt(vertex.x, vertex.z), 1e-8));
    }
    final sample = modified.sampleAt(0, 0)!;
    expect(sample.height, lessThan(0));
    expect(modified.heightOnMeshAt(0, 0), closeTo(sample.height, 1e-8));
  });
  test('profile rejects invalid widths and radii', () {
    expect(
      () => JannatiHydrologyProfile(terrain: terrain, riverFadeWidth: 0),
      throwsArgumentError,
    );
    expect(
      () => JannatiHydrologyProfile(terrain: terrain, lakes: const [[0, 0, 8, 7]]),
      throwsArgumentError,
    );
  });

  test('production audit samples route and both authored lake centres', () {
    final summary = hydrology.auditSummary();
    expect(summary, contains('HYDROLOGY PROFILE'));
    expect(summary, contains('missing=0'));
    expect(summary, contains('lakeCenters=2'));
    expect(summary, contains('waterBedClearanceRiver='));
    expect(summary, contains('lake2='));
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:jannti/three/jannati_terrain_core.dart';
import 'package:jannti/three/jannati_hydrology_profile.dart';
import 'package:jannti/three/celestial_river_route.dart';
import 'package:jannti/three/nature_layout.dart';

void main() {
  const boundary = <List<double>>[
    [-110, -95], [110, -95], [110, 95], [-110, 95],
  ];
  late JannatiTerrainCore terrain;
  late JannatiHydrologyProfile hydrology;

  setUp(() {
    terrain = JannatiTerrainCore(
      boundary: boundary,
      baseHeight: -0.04,
      broadRelief: 0.35,
      mediumRelief: 0.08,
      fineRelief: 0.01,
      maxEdgeLength: 5,
    );
    hydrology = JannatiHydrologyProfile(terrain: terrain);
  });

  test('river bed is below water and channel blends back into terrain', () {
    final p = kCelestialRiverRoute.samples[80];
    final centre = hydrology.sampleRiver(p.x, p.z)!;
    expect(centre.bedHeight, lessThan(centre.waterHeight));
    expect(centre.channelWeight, closeTo(1, 1e-6));
    expect(centre.waterWeight, greaterThan(0.99));
    final outside = p.offset(kCelestialRiverRoute.halfWidthAt(p.s) + 4);
    final bank = hydrology.sampleRiver(outside[0], outside[1])!;
    expect(bank.channelWeight, closeTo(0, 1e-6));
    expect(bank.bedHeight, closeTo(bank.groundHeight, 1e-6));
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
      closeTo(
        hydrology.lakeWaterHeight - centre.groundHeight + hydrology.lakeDepth,
        1e-6,
      ),
    );

    final innerShore = hydrology.sampleLake(
      lake[0] + lake[2],
      lake[1],
    )!;
    expect(innerShore.bedHeight, lessThan(innerShore.groundHeight));
    expect(innerShore.bankHeight, closeTo(innerShore.bedHeight, 1e-6));

    final outerShore = hydrology.sampleLake(
      lake[0] + lake[3] + 0.25,
      lake[1],
    )!;
    expect(outerShore.waterWeight, closeTo(0, 1e-6));
    expect(outerShore.bedHeight, closeTo(outerShore.groundHeight, 1e-6));
    expect(outerShore.bankHeight, closeTo(outerShore.groundHeight, 1e-6));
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
  });
}

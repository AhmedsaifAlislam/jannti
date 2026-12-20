import 'dart:math' as math;

import 'celestial_river_route.dart';
import 'nature_layout.dart';

/// Deterministic terrain deformation shared by mesh generation and hydrology queries.
/// It contains no TerrainCore dependency, so it can safely shape the core before
/// the mesh and its spatial query index exist.
class JannatiHydrologyField {
  JannatiHydrologyField({
    CelestialRiverRoute? riverRoute,
    List<List<double>>? lakes,
    this.riverDepth = 0.42,
    this.riverFadeWidth = 3.0,
    this.lakeDepth = 0.62,
    this.shoreTransitionWidth = 3.5,
    this.lakeWaterHeight = kNatureWaterY,
  }) : riverRoute = riverRoute ?? kCelestialRiverRoute,
       lakes = List<List<double>>.unmodifiable(
         (lakes ?? kNatureLakes).map((lake) => List<double>.unmodifiable(lake)),
       );

  final CelestialRiverRoute riverRoute;
  final List<List<double>> lakes;
  final double riverDepth, riverFadeWidth, lakeDepth, shoreTransitionWidth;
  final double lakeWaterHeight;

  static double _smooth(double value) {
    final t = value.clamp(0.0, 1.0).toDouble();
    return t * t * (3 - 2 * t);
  }

  static double _smoothRange(double start, double end, double value) {
    if (value <= start) return 0;
    if (value >= end) return 1;
    return _smooth((value - start) / (end - start));
  }

  ({double weight, double distance, double halfWidth, double s}) riverAt(
    double x,
    double z,
  ) {
    // Outside the river's maximum influence, the deformation is exactly
    // zero. Avoid a global nearest-route search for the vast majority of
    // meadow vertices; the indexed local query is exact inside this radius.
    final maxInfluence = kCelestialRiverHeadHalfWidth + riverFadeWidth;
    final nearest = riverRoute.nearestSampleToWithin(x, z, maxInfluence);
    if (nearest == null) {
      return (
        weight: 0.0,
        distance: double.infinity,
        halfWidth: kCelestialRiverHalfWidth,
        s: 0.0,
      );
    }
    final halfWidth = riverRoute.halfWidthAt(nearest.sample.s);
    final weight = 1 -
        _smoothRange(
          halfWidth * 0.82,
          halfWidth + riverFadeWidth,
          nearest.distance,
        );
    return (
      weight: weight,
      distance: nearest.distance,
      halfWidth: halfWidth,
      s: nearest.sample.s,
    );
  }

  ({int index, double distance, double basinWeight, double waterWeight})? lakeAt(
    double x,
    double z,
  ) {
    var index = -1;
    var distance = double.infinity;
    for (var i = 0; i < lakes.length; i++) {
      final lake = lakes[i];
      final dx = x - lake[0], dz = z - lake[1];
      final candidate = math.sqrt(dx * dx + dz * dz);
      if (candidate < distance) {
        distance = candidate;
        index = i;
      }
    }
    if (index < 0) return null;
    final lake = lakes[index];
    return (
      index: index,
      distance: distance,
      basinWeight: 1 - _smoothRange(lake[2] * 0.72, lake[3], distance),
      waterWeight: 1 - _smoothRange(lake[2] * 0.92, lake[2], distance),
    );
  }

  double deformHeightAt(double x, double z, double naturalHeight) {
    final river = riverAt(x, z);
    var result = naturalHeight - riverDepth * river.weight;
    final lakeSample = lakeAt(x, z);
    if (lakeSample != null) {
      final naturalBed = naturalHeight - lakeDepth * lakeSample.basinWeight;
      final correction = math.max(
        0.0,
        naturalBed - (lakeWaterHeight - 0.18),
      );
      final lakeBed = naturalBed - correction * lakeSample.waterWeight;
      result = math.min(result, lakeBed);
    }
    return result;
  }
}

import 'dart:math' as math;
import 'celestial_river_route.dart';
import 'jannati_terrain_core.dart';
import 'jannati_hydrology_field.dart';
import 'nature_layout.dart';

/// Shared height contract for lakes, river beds and their bank transitions.
class JannatiHydrologySample {
  const JannatiHydrologySample({required this.groundHeight,required this.bedHeight,required this.waterHeight,required this.bankHeight,required this.waterWeight,required this.channelWeight});
  final double groundHeight,bedHeight,waterHeight,bankHeight,waterWeight,channelWeight;
}

class JannatiHydrologyProfile {
  JannatiHydrologyProfile({required this.terrain,CelestialRiverRoute? riverRoute,List<List<double>>? lakes,JannatiHydrologyField? field,this.riverDepth=0.42,this.riverFadeWidth=3.0,this.lakeDepth=0.62,this.shoreTransitionWidth=3.5,this.riverWaterOffset=0.18,this.lakeWaterHeight=kNatureWaterY})
    : riverRoute=riverRoute??kCelestialRiverRoute,lakes=List<List<double>>.unmodifiable((lakes??kNatureLakes).map((lake)=>List<double>.unmodifiable(lake))),field=field??JannatiHydrologyField(riverRoute:riverRoute??kCelestialRiverRoute,lakes:lakes,riverDepth:riverDepth,riverFadeWidth:riverFadeWidth,lakeDepth:lakeDepth,shoreTransitionWidth:shoreTransitionWidth,lakeWaterHeight:lakeWaterHeight) {
    for(final value in [riverDepth,riverFadeWidth,lakeDepth,shoreTransitionWidth,riverWaterOffset,lakeWaterHeight]) {if(!value.isFinite)throw ArgumentError('Hydrology values must be finite');}
    if(riverDepth<=0||riverFadeWidth<=0||lakeDepth<=0||shoreTransitionWidth<=0||riverWaterOffset<=0)throw ArgumentError('Hydrology depths and widths must be positive');
    for(final lake in this.lakes){if(lake.length<4||!lake.take(4).every((v)=>v.isFinite)||lake[2]<=0||lake[3]<=lake[2])throw ArgumentError('Each lake needs finite centre and valid water/shore radii');}
  }
  final JannatiTerrainCore terrain;
  final CelestialRiverRoute riverRoute;
  final List<List<double>> lakes;
  final JannatiHydrologyField field;
  final double riverDepth,riverFadeWidth,lakeDepth,shoreTransitionWidth,riverWaterOffset,lakeWaterHeight;
  static double _smooth(double value){final t=value.clamp(0.0,1.0).toDouble();return t*t*(3-2*t);}
  static double _smoothRange(double start,double end,double value){if(value<=start)return 0;if(value>=end)return 1;return _smooth((value-start)/(end-start));}

  /// Arbitrary-position query; resolves the nearest point on the authored route.
  JannatiHydrologySample? sampleRiver(double x, double z) {
    final nearest = riverRoute.nearestSampleTo(x, z);
    return _sampleRiverAtDistance(
      x,
      z,
      nearest.sample,
      nearest.distance,
    );
  }

  /// Cross-section query for geometry already iterating a known route sample.
  /// Avoids a full route scan for every lateral vertex.
  JannatiHydrologySample? sampleRiverAtRoute(
    double x,
    double z, {
    required CelestialRiverSample routeSample,
  }) {
    final dx = x - routeSample.x;
    final dz = z - routeSample.z;
    return _sampleRiverAtDistance(
      x,
      z,
      routeSample,
      math.sqrt(dx * dx + dz * dz),
    );
  }

  JannatiHydrologySample? _sampleRiverAtDistance(
    double x,
    double z,
    CelestialRiverSample routeSample,
    double distance,
  ) {
    final coreSample = terrain.sampleAt(x, z);
    if (coreSample == null) return null;
    final naturalHeight = terrain.baseHeightAt(x, z);
    final coreHeight = coreSample.height;
    final halfWidth = riverRoute.halfWidthAt(routeSample.s);
    final channelWeight = field.riverAt(x, z).weight;
    final bed = coreHeight;
    final waterWeight =
        1 - _smoothRange(halfWidth * 0.82, halfWidth, distance);
    final water = bed + riverWaterOffset * waterWeight;
    final bank = coreHeight + (naturalHeight - coreHeight) *
        _smoothRange(halfWidth, halfWidth + riverFadeWidth, distance);
    return JannatiHydrologySample(
      groundHeight: naturalHeight,
      bedHeight: bed,
      waterHeight: water,
      bankHeight: bank,
      waterWeight: waterWeight,
      channelWeight: channelWeight,
    );
  }

  /// Lake bed and shoreline return are radial profiles over authored footprints.
  JannatiHydrologySample? sampleLake(double x,double z,{int? lakeIndex}){
    final naturalHeight=terrain.baseHeightAt(x,z);
    var bestIndex=-1;var bestDistance=double.infinity;
    for(var i=0;i<lakes.length;i++){if(lakeIndex!=null&&i!=lakeIndex)continue;final lake=lakes[i];final distance=math.sqrt(math.pow(x-lake[0],2)+math.pow(z-lake[1],2));if(distance<bestDistance){bestDistance=distance;bestIndex=i;}}
    if(bestIndex<0)return null;
    final lake=lakes[bestIndex];
    final lakeSample=field.lakeAt(x,z)!;
    final shoreStart=math.max(lake[2],lake[3]-shoreTransitionWidth);
    final coreSample=terrain.sampleAt(x,z);
    if(coreSample==null)return null;
    final bed=coreSample.height;
    final shoreBlend=_smoothRange(shoreStart,lake[3],bestDistance);
    final water=lakeWaterHeight;
    final waterWeight=lakeSample.waterWeight;
    final bank=bed+(naturalHeight-bed)*shoreBlend;
    return JannatiHydrologySample(
      groundHeight:naturalHeight,
      bedHeight:bed,
      waterHeight:water,
      bankHeight:bank,
      waterWeight:waterWeight,
      channelWeight:lakeSample.basinWeight,
    );
  }

  String auditSummary(){
    var riverSamples=0,riverMissing=0,lakeSamples=0,lakeMissing=0;
    // Positions are already authored route samples; don't scan the full
    // route again via nearestSampleTo for each diagnostic point.
    for(var i=0;i<riverRoute.samples.length;i+=12){
      final point=riverRoute.samples[i];
      if(sampleRiverAtRoute(point.x,point.z,routeSample:point)==null){riverMissing++;}else{riverSamples++;}
    }
    for(var i=0;i<lakes.length;i++){
      final lake=lakes[i];
      if(sampleLake(lake[0],lake[1],lakeIndex:i)==null){lakeMissing++;}else{lakeSamples++;}
    }
    final riverCentre = riverRoute.samples[riverRoute.samples.length ~/ 2];
    final riverCentreSample = sampleRiverAtRoute(riverCentre.x,riverCentre.z,routeSample:riverCentre);
    final firstLake = lakes.isEmpty ? null : sampleLake(lakes.first[0], lakes.first[1], lakeIndex: 0);
    final riverClearance = riverCentreSample == null
        ? double.nan
        : riverCentreSample.waterHeight - riverCentreSample.bedHeight;
    final lakeClearance = firstLake == null
        ? double.nan
        : firstLake.waterHeight - firstLake.bedHeight;
    final secondLake = lakes.length < 2
        ? null
        : sampleLake(lakes[1][0], lakes[1][1], lakeIndex: 1);
    final secondLakeClearance = secondLake == null
        ? double.nan
        : secondLake.waterHeight - secondLake.bedHeight;
    return 'HYDROLOGY PROFILE | river=$riverSamples missing=$riverMissing lakeCenters=$lakeSamples missing=$lakeMissing riverDepth=$riverDepth fade=$riverFadeWidth lakeDepth=$lakeDepth shoreTransition=$shoreTransitionWidth waterBedClearanceRiver=${riverClearance.toStringAsFixed(3)} lake=${lakeClearance.toStringAsFixed(3)} lake2=${secondLakeClearance.toStringAsFixed(3)}';
  }
}

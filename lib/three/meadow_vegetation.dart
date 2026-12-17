import 'dart:math';

import 'main_island_ground.dart';

/// One independently oriented blade in a deterministic meadow vegetation plan.
class MeadowGrassBladePlacement {
  final double x, y, z, yaw, width, height, tiltX, tiltZ, tone;
  const MeadowGrassBladePlacement({
    required this.x, required this.y, required this.z, required this.yaw,
    required this.width, required this.height, required this.tiltX,
    required this.tiltZ, required this.tone,
  });
}

class MeadowGrassPlan {
  final List<MeadowGrassBladePlacement> blades;
  final int tufts;
  final int attempts;
  const MeadowGrassPlan({
    required this.blades, required this.tufts, required this.attempts,
  });
}

/// Seeded, surface-aware blade distribution inspired by Pelican's instanced
/// vegetation pipeline. The caller supplies the exact ground sampler/masks.
MeadowGrassPlan generateMeadowGrassPlan({
  required int seed,
  required int targetTufts,
  required int bladesPerTuft,
  required double minX,
  required double maxX,
  required double minZ,
  required double maxZ,
  required bool Function(double x, double z) isPlantable,
  required MainIslandGroundSample? Function(double x, double z) sampleGround,
  bool Function(double x, double z)? isExcluded,
}) {
  if (targetTufts < 0 || bladesPerTuft < 1 ||
      !minX.isFinite || !maxX.isFinite || minX >= maxX ||
      !minZ.isFinite || !maxZ.isFinite || minZ >= maxZ) {
    throw ArgumentError('Invalid meadow vegetation bounds or density.');
  }
  if (targetTufts == 0) {
    return const MeadowGrassPlan(blades: [], tufts: 0, attempts: 0);
  }

  final random = Random(seed);
  final blades = <MeadowGrassBladePlacement>[];
  var tufts = 0;
  var attempts = 0;
  final maxAttempts = targetTufts * 24;

  while (tufts < targetTufts && attempts < maxAttempts) {
    attempts++;
    final x = minX + random.nextDouble() * (maxX - minX);
    final z = minZ + random.nextDouble() * (maxZ - minZ);
    if (!isPlantable(x, z) || (isExcluded?.call(x, z) ?? false)) continue;
    final sample = sampleGround(x, z);
    if (sample == null || sample.kind != MainIslandGroundKind.meadow) continue;

    final baseYaw = random.nextDouble() * pi * 2;
    final tiltX = atan2(sample.normalZ, sample.normalY);
    final tiltZ = -atan2(sample.normalX, sample.normalY);
    for (var blade = 0; blade < bladesPerTuft; blade++) {
      final yaw = baseYaw + blade * (pi * 2 / bladesPerTuft) +
          (random.nextDouble() - 0.5) * 0.34;
      final radius = 0.035 + random.nextDouble() * 0.075;
      blades.add(MeadowGrassBladePlacement(
        x: x + cos(yaw) * radius,
        y: sample.height - 0.025,
        z: z + sin(yaw) * radius,
        yaw: yaw,
        width: 0.85 + random.nextDouble() * 0.60,
        height: 0.95 + random.nextDouble() * 0.55,
        tiltX: tiltX,
        tiltZ: tiltZ,
        tone: random.nextDouble(),
      ));
    }
    tufts++;
  }
  return MeadowGrassPlan(
    blades: List<MeadowGrassBladePlacement>.unmodifiable(blades),
    tufts: tufts,
    attempts: attempts,
  );
}

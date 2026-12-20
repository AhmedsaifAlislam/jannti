import 'dart:math' as math;

import 'jannati_terrain_core.dart';

enum JannatiTerrainEditMode { raise, lower, flatten, smooth }

class JannatiTerrainDirtyBounds {
  final double minX, minZ, maxX, maxZ;
  const JannatiTerrainDirtyBounds({
    required this.minX,
    required this.minZ,
    required this.maxX,
    required this.maxZ,
  });

  JannatiTerrainDirtyBounds expand(JannatiTerrainDirtyBounds other) =>
      JannatiTerrainDirtyBounds(
        minX: math.min(minX, other.minX),
        minZ: math.min(minZ, other.minZ),
        maxX: math.max(maxX, other.maxX),
        maxZ: math.max(maxZ, other.maxZ),
      );

  bool contains(double x, double z) =>
      x >= minX && x <= maxX && z >= minZ && z <= maxZ;

  Map<String, double> toJson() => {
        'minX': minX,
        'minZ': minZ,
        'maxX': maxX,
        'maxZ': maxZ,
      };

  factory JannatiTerrainDirtyBounds.fromJson(Map<String, dynamic> json) =>
      JannatiTerrainDirtyBounds(
        minX: (json['minX'] as num).toDouble(),
        minZ: (json['minZ'] as num).toDouble(),
        maxX: (json['maxX'] as num).toDouble(),
        maxZ: (json['maxZ'] as num).toDouble(),
      );
}

class _TerrainStamp {
  final JannatiTerrainEditMode mode;
  final double x, z, radius, strength, targetHeight;
  const _TerrainStamp({
    required this.mode,
    required this.x,
    required this.z,
    required this.radius,
    required this.strength,
    required this.targetHeight,
  });

  double apply(double height, double sampleX, double sampleZ) {
    final dx = sampleX - x, dz = sampleZ - z;
    final distance = math.sqrt(dx * dx + dz * dz);
    if (distance >= radius) return height;
    final t = (distance / radius).clamp(0.0, 1.0).toDouble();
    final smooth = t * t * (3 - 2 * t);
    final weight = (1 - smooth) * strength;
    switch (mode) {
      case JannatiTerrainEditMode.raise:
        return height + weight;
      case JannatiTerrainEditMode.lower:
        return height - weight;
      case JannatiTerrainEditMode.flatten:
      case JannatiTerrainEditMode.smooth:
        return height + (targetHeight - height) * weight;
    }
  }

  Map<String, Object> toJson() => {
        'mode': mode.name,
        'x': x,
        'z': z,
        'radius': radius,
        'strength': strength,
        'targetHeight': targetHeight,
      };

  factory _TerrainStamp.fromJson(Map<String, dynamic> json) {
    final modeName = json['mode'] as String;
    JannatiTerrainEditMode? mode;
    for (final candidate in JannatiTerrainEditMode.values) {
      if (candidate.name == modeName) mode = candidate;
    }
    if (mode == null) throw const FormatException('Unknown terrain edit mode');
    final stamp = _TerrainStamp(
      mode: mode,
      x: (json['x'] as num).toDouble(),
      z: (json['z'] as num).toDouble(),
      radius: (json['radius'] as num).toDouble(),
      strength: (json['strength'] as num).toDouble(),
      targetHeight: (json['targetHeight'] as num).toDouble(),
    );
    if (![stamp.x, stamp.z, stamp.radius, stamp.strength, stamp.targetHeight]
            .every((value) => value.isFinite) ||
        stamp.radius <= 0 ||
        stamp.strength < 0 ||
        stamp.strength > 1) {
      throw const FormatException('Invalid terrain edit stamp');
    }
    return stamp;
  }
}

class _TerrainStroke {
  final List<_TerrainStamp> stamps;
  final JannatiTerrainDirtyBounds bounds;
  const _TerrainStroke(this.stamps, this.bounds);

  Map<String, Object> toJson() => {
        'bounds': bounds.toJson(),
        'stamps': stamps.map((stamp) => stamp.toJson()).toList(),
      };

  factory _TerrainStroke.fromJson(Map<String, dynamic> json) {
    final stamps = (json['stamps'] as List)
        .map((value) => _TerrainStamp.fromJson(
              Map<String, dynamic>.from(value as Map),
            ))
        .toList(growable: false);
    if (stamps.isEmpty) throw const FormatException('Empty terrain stroke');
    return _TerrainStroke(
      List.unmodifiable(stamps),
      JannatiTerrainDirtyBounds.fromJson(
        Map<String, dynamic>.from(json['bounds'] as Map),
      ),
    );
  }
}

/// Non-destructive edit data layered over the immutable terrain base.
///
/// This first implementation owns edit commands and CPU surface queries. The
/// production renderer is intentionally not switched to edited geometry here;
/// mesh rebuild/dirty-region upload is the next integration step.
class JannatiTerrainEditLayer {
  final JannatiTerrainCore base;
  final List<_TerrainStroke> _history = [];
  final List<_TerrainStroke> _redo = [];
  JannatiTerrainDirtyBounds? lastDirtyBounds;

  JannatiTerrainEditLayer(this.base);

  int get undoCount => _history.length;
  int get redoCount => _redo.length;
  bool get canUndo => _history.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  double heightAt(double x, double z) {
    var height = base.heightAt(x, z);
    for (final stroke in _history) {
      if (!stroke.bounds.contains(x, z)) continue;
      for (final stamp in stroke.stamps) {
        height = stamp.apply(height, x, z);
      }
    }
    return height;
  }

  JannatiTerrainSample? sampleAt(double x, double z) {
    if (!base.containsPoint(x, z)) return null;
    // The production scene performs thousands of alignment queries before
    // the user makes the first edit. Preserve TerrainCore's indexed sampler
    // in that state instead of evaluating five edited-height probes per vertex.
    if (_history.isEmpty) return base.sampleAt(x, z);
    const epsilon = 0.35;
    final center = heightAt(x, z);
    final left = heightAt(x - epsilon, z);
    final right = heightAt(x + epsilon, z);
    final back = heightAt(x, z - epsilon);
    final front = heightAt(x, z + epsilon);
    final dx = (right - left) / (2 * epsilon);
    final dz = (front - back) / (2 * epsilon);
    var nx = -dx, ny = 1.0, nz = -dz;
    final length = math.sqrt(nx * nx + ny * ny + nz * nz);
    nx /= length;
    ny /= length;
    nz /= length;
    final baseSample = base.sampleAt(x, z);
    return JannatiTerrainSample(
      height: center,
      normalX: nx,
      normalY: ny,
      normalZ: nz,
      biome: baseSample?.biome ?? base.biomeAt(x, z),
    );
  }

  /// Applies one complete user gesture as one undoable transaction.
  /// Points are interpolated so fast pointer movement cannot leave gaps.
  bool applyStroke({
    required JannatiTerrainEditMode mode,
    required List<List<double>> points,
    required double radius,
    double strength = 0.35,
    double targetHeight = 0,
  }) {
    if (points.isEmpty) return false;
    if (!radius.isFinite ||
        radius <= 0 ||
        !strength.isFinite ||
        strength < 0 ||
        strength > 1 ||
        !targetHeight.isFinite) {
      throw ArgumentError('Invalid terrain brush settings');
    }
    for (final point in points) {
      if (point.length < 2 || !point[0].isFinite || !point[1].isFinite) {
        throw ArgumentError('Brush points must contain finite X/Z values');
      }
    }

    final spacing = math.max(0.25, radius * 0.22);
    final centers = <List<double>>[
      [points.first[0], points.first[1]],
    ];
    for (var i = 1; i < points.length; i++) {
      final a = points[i - 1], b = points[i];
      final dx = b[0] - a[0], dz = b[1] - a[1];
      final distance = math.sqrt(dx * dx + dz * dz);
      final steps = (distance / spacing).ceil().clamp(1, 10000);
      for (var step = 1; step <= steps; step++) {
        final t = step / steps;
        centers.add([a[0] + dx * t, a[1] + dz * t]);
      }
    }

    final stamps = <_TerrainStamp>[];
    JannatiTerrainDirtyBounds? bounds;
    for (final center in centers) {
      if (!base.containsPoint(center[0], center[1])) continue;
      stamps.add(_TerrainStamp(
        mode: mode,
        x: center[0],
        z: center[1],
        radius: radius,
        strength: strength,
        targetHeight: mode == JannatiTerrainEditMode.smooth
            ? _localAverageHeight(center[0], center[1], radius)
            : targetHeight,
      ));
      final stampBounds = JannatiTerrainDirtyBounds(
        minX: center[0] - radius,
        minZ: center[1] - radius,
        maxX: center[0] + radius,
        maxZ: center[1] + radius,
      );
      bounds = bounds == null ? stampBounds : bounds.expand(stampBounds);
    }
    if (stamps.isEmpty || bounds == null) return false;
    _history.add(_TerrainStroke(List.unmodifiable(stamps), bounds));
    _redo.clear();
    lastDirtyBounds = bounds;
    return true;
  }

  /// Nine-point local average captured per brush stamp. Capturing the
  /// target when the stroke is authored makes redo deterministic.
  double _localAverageHeight(double x, double z, double radius) {
    final offset = radius * 0.42;
    final diagonal = offset * 0.7071067811865476;
    final samples = <List<double>>[
      [x, z],
      [x + offset, z],
      [x - offset, z],
      [x, z + offset],
      [x, z - offset],
      [x + diagonal, z + diagonal],
      [x + diagonal, z - diagonal],
      [x - diagonal, z + diagonal],
      [x - diagonal, z - diagonal],
    ];
    var total = 0.0;
    var count = 0;
    for (final point in samples) {
      if (!base.containsPoint(point[0], point[1])) continue;
      total += heightAt(point[0], point[1]);
      count++;
    }
    return count == 0 ? heightAt(x, z) : total / count;
  }

  bool undo() {
    if (_history.isEmpty) return false;
    final stroke = _history.removeLast();
    _redo.add(stroke);
    lastDirtyBounds = stroke.bounds;
    return true;
  }

  bool redo() {
    if (_redo.isEmpty) return false;
    final stroke = _redo.removeLast();
    _history.add(stroke);
    lastDirtyBounds = stroke.bounds;
    return true;
  }

  void restoreFromJson(Map<String, dynamic> json) {
    final restored = JannatiTerrainEditLayer.fromJson(base, json);
    _history..clear()..addAll(restored._history);
    _redo.clear();
    lastDirtyBounds = _history.isEmpty ? null : _history.last.bounds;
  }

  Map<String, Object> toJson() => {
        'version': 1,
        'strokes': _history.map((stroke) => stroke.toJson()).toList(),
      };

  factory JannatiTerrainEditLayer.fromJson(
    JannatiTerrainCore base,
    Map<String, dynamic> json,
  ) {
    if (json['version'] != 1) {
      throw const FormatException('Unsupported terrain edit data version');
    }
    final layer = JannatiTerrainEditLayer(base);
    for (final value in json['strokes'] as List) {
      final stroke = _TerrainStroke.fromJson(
        Map<String, dynamic>.from(value as Map),
      );
      layer._history.add(stroke);
    }
    return layer;
  }
}

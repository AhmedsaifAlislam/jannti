import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/adhkar_data.dart';
import '../models/reward.dart';
import '../models/reward_type.dart';

class StorageService {
  static const String _counterCommitJournalKey = 'counter_commit_journal_v1';
  static final StorageService _instance = StorageService._internal();
  static StorageService get instance => _instance;

  factory StorageService() => _instance;

  StorageService._internal();

  SharedPreferences? _prefs;

  Future<void> init() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      await _recoverCounterCommitJournal();
      debugPrint('💾 SharedPreferences ready');
    } catch (e) {
      debugPrint('⚠️ StorageService.init() failed: $e');
    }
  }

  SharedPreferences get _p {
    if (_prefs == null) {
      debugPrint('⚠️ StorageService used before init()!');
      throw StateError('StorageService not initialized. Call init() first.');
    }
    return _prefs!;
  }

  /// Replays a counter/Widget marker pair if the process stopped midway
  /// through a multi-key SharedPreferences flush.
  Future<void> _recoverCounterCommitJournal() async {
    final raw = _p.getString(_counterCommitJournalKey);
    if (raw == null || raw.isEmpty) return;

    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final rewardJson = decoded['rewards'] as List<dynamic>? ?? const [];
    if (rewardJson.isNotEmpty) {
      final recoveredRewards = rewardJson
          .map((item) => Reward.fromJson(item as Map<String, dynamic>))
          .toList();
      final merged = _getPersistedRewards();
      final knownIds = merged.map((reward) => reward.id).toSet();
      for (final reward in recoveredRewards) {
        if (knownIds.add(reward.id)) merged.add(reward);
      }
      await _p.setString(
        'rewards_list',
        jsonEncode(merged.map((reward) => reward.toJson()).toList()),
      );
      _cachedRewardsList = merged;
    }

    final counts = decoded['counts'] as Map<String, dynamic>? ?? const {};
    for (final entry in counts.entries) {
      final value = (entry.value as num).toInt();
      await _p.setInt('dhikr_count_${entry.key}', value);
      await _p.setInt('widget_reconciled_${entry.key}', value);
    }

    await _p.remove(_counterCommitJournalKey);
    debugPrint(
      '♻️ Recovered interrupted storage commit '
      '(${counts.length} counters, ${rewardJson.length} rewards)',
    );
  }

  // --- ⚡ In-Memory Buffer & Fast Batching System ---
  final Map<String, int> _pendingDhikrCounts = {};
  final List<Reward> _pendingRewards = [];
  List<Reward>? _cachedRewardsList;
  DateTime _lastFlushTime = DateTime.now();
  bool _isFlushing = false;
  Completer<void>? _flushCompleter;

  /// Flush pending values without dropping the in-memory batch before persistence
  /// succeeds. Repeated writes are idempotent, so a partially completed flush can
  /// safely be retried.
  Future<void> flushBuffer() async {
    if (_isFlushing) {
      await _flushCompleter?.future;
      return;
    }
    _isFlushing = true;
    final completion = Completer<void>();
    _flushCompleter = completion;
    var succeeded = false;

    try {
      final countsBatch = Map<String, int>.from(_pendingDhikrCounts);
      final rewardsBatch = List<Reward>.from(_pendingRewards);

      if (countsBatch.isNotEmpty || rewardsBatch.isNotEmpty) {
        // One write-ahead record covers both rewards and their associated
        // counters/Widget markers. Startup can replay the whole logical commit.
        await _p.setString(
          _counterCommitJournalKey,
          jsonEncode({
            'counts': countsBatch,
            'rewards': rewardsBatch.map((reward) => reward.toJson()).toList(),
          }),
        );

        List<Reward>? committedRewards;
        if (rewardsBatch.isNotEmpty) {
          final persistedRewards = _getPersistedRewards();
          final knownIds =
              persistedRewards.map((reward) => reward.id).toSet();
          committedRewards = List<Reward>.from(persistedRewards);
          for (final reward in rewardsBatch) {
            if (knownIds.add(reward.id)) committedRewards.add(reward);
          }
          await _p.setString(
            'rewards_list',
            jsonEncode(
              committedRewards.map((reward) => reward.toJson()).toList(),
            ),
          );
        }

        for (final entry in countsBatch.entries) {
          await _p.setInt('dhikr_count_${entry.key}', entry.value);
          await _p.setInt('widget_reconciled_${entry.key}', entry.value);
        }

        // Clearing the journal is the commit point. Until then both batches
        // remain in memory and can be replayed without duplicating reward IDs.
        await _p.remove(_counterCommitJournalKey);

        if (committedRewards != null) {
          _cachedRewardsList = committedRewards;
          if (_pendingRewards.length >= rewardsBatch.length) {
            final sameBatch = List.generate(
              rewardsBatch.length,
              (index) => identical(_pendingRewards[index], rewardsBatch[index]),
            ).every((matches) => matches);
            if (sameBatch) {
              _pendingRewards.removeRange(0, rewardsBatch.length);
            }
          }
        }

        for (final entry in countsBatch.entries) {
          if (_pendingDhikrCounts[entry.key] == entry.value) {
            _pendingDhikrCounts.remove(entry.key);
          }
        }
      }

      _lastFlushTime = DateTime.now();
      succeeded = true;
      debugPrint('💾 Buffer flushed successfully');
    } catch (e) {
      // The write-ahead journal and in-memory batches remain for safe retry.
      debugPrint('⚠️ flushBuffer() failed; pending data retained: $e');
    } finally {
      _isFlushing = false;
      _flushCompleter = null;
      if (!completion.isCompleted) completion.complete();
      if (succeeded &&
          (_pendingDhikrCounts.isNotEmpty || _pendingRewards.isNotEmpty)) {
        unawaited(flushBuffer());
      }
    }
  }

  /// High-performance buffered increment for dhikr counter.
  /// Holds writes in memory and flushes periodically or on threshold to prevent I/O blocking.
  void recordDhikrBuffered(String dhikrId, int newTotalCount, Reward reward) {
    _pendingDhikrCounts[dhikrId] = newTotalCount;
    _pendingRewards.add(reward);

    // The cache contains persisted rewards only. Pending rewards are overlaid
    // by getAllRewards(), never copied into the cache before commit.

    final now = DateTime.now();
    if (_pendingRewards.length >= 15 ||
        now.difference(_lastFlushTime).inSeconds >= 4) {
      unawaited(flushBuffer());
    }
  }

  Future<void> saveDhikrCount(String dhikrId, int count) async {
    final key = 'dhikr_count_$dhikrId';
    try {
      await _p.setInt(key, count);
      // Do not discard a newer buffered value recorded while this write awaited.
      if (_pendingDhikrCounts[dhikrId] == count) {
        _pendingDhikrCounts.remove(dhikrId);
      }
      debugPrint('💾 Saved: $key = $count');
    } catch (e) {
      // Leave the pending value intact so a later flush can retry it.
      debugPrint('⚠️ saveDhikrCount() failed for $key: $e');
      rethrow;
    }
  }

  int getDhikrCount(String dhikrId) {
    if (_pendingDhikrCounts.containsKey(dhikrId)) {
      return _pendingDhikrCounts[dhikrId]!;
    }
    final key = 'dhikr_count_$dhikrId';
    try {
      final value = _p.getInt(key) ?? 0;
      debugPrint('📂 Loaded: $key = $value');
      return value;
    } catch (e) {
      // قراءة آمنة: شاشة 2D المجمّدة تناديها بدون try/catch، فلا يجوز أن ترمي.
      debugPrint('⚠️ getDhikrCount() failed for $key: $e');
      return 0;
    }
  }

  Map<String, int> getAllDhikrCounts() {
    try {
      final keys = _p.getKeys();
      final counts = <String, int>{};
      for (final key in keys) {
        if (key.startsWith('dhikr_count_')) {
          final dhikrId = key.substring('dhikr_count_'.length);
          counts[dhikrId] = _p.getInt(key) ?? 0;
        }
      }
      // Overlay any pending in-memory counts
      counts.addAll(_pendingDhikrCounts);
      return counts;
    } catch (e) {
      debugPrint('⚠️ getAllDhikrCounts() failed: $e');
      return <String, int>{};
    }
  }

  Future<void> addReward(Reward reward) async {
    try {
      _pendingRewards.add(reward);
      await flushBuffer();
      while (_pendingRewards.contains(reward) && _isFlushing) {
        await _flushCompleter?.future;
      }
      if (_pendingRewards.contains(reward)) {
        throw StateError('Reward could not be persisted; it remains pending.');
      }
    } catch (e) {
      debugPrint('⚠️ addReward() failed: $e');
      rethrow;
    }
  }

  /// Replaces the whole reward list in one write.
  ///
  /// Used by the temporary debug injector and by the permanent undo action;
  /// writing once avoids N sequential `setString` calls for large test counts.
  Future<void> saveRewards(List<Reward> rewards) async {
    // A replacement consumes the pending batch visible when the operation
    // starts. Rewards recorded while the disk write is awaiting remain pending.
    final pendingAtStart = List<Reward>.from(_pendingRewards);
    try {
      final snapshot = List<Reward>.from(rewards);
      final jsonList = snapshot.map((r) => r.toJson()).toList();
      await _p.setString('rewards_list', jsonEncode(jsonList));
      _cachedRewardsList = snapshot;

      if (_pendingRewards.length >= pendingAtStart.length) {
        final sameBatch = List.generate(
          pendingAtStart.length,
          (index) => identical(_pendingRewards[index], pendingAtStart[index]),
        ).every((matches) => matches);
        if (sameBatch) {
          _pendingRewards.removeRange(0, pendingAtStart.length);
        }
      }
      debugPrint('💾 Saved: rewards_list (${snapshot.length} items)');
    } catch (e) {
      // The cache and pending list are left unchanged on persistence failure.
      debugPrint('⚠️ saveRewards() failed: $e');
      rethrow;
    }
  }

  /// Removes and returns the newest reward, or null when the list is empty.
  Future<Reward?> removeLastReward() async {
    final rewards = getAllRewards();
    if (rewards.isEmpty) return null;
    final removed = rewards.removeLast();
    await saveRewards(rewards);
    return removed;
  }

  /// Returns the persisted reward list without the in-memory pending overlay.
  /// The returned list is always a defensive copy.
  List<Reward> _getPersistedRewards() {
    if (_cachedRewardsList != null) {
      return List<Reward>.from(_cachedRewardsList!);
    }

    final jsonString = _p.getString('rewards_list');
    if (jsonString == null || jsonString.isEmpty) {
      _cachedRewardsList = <Reward>[];
      return <Reward>[];
    }

    final jsonList = jsonDecode(jsonString) as List<dynamic>;
    final rewards = jsonList
        .map((e) => Reward.fromJson(e as Map<String, dynamic>))
        .toList();
    _cachedRewardsList = List<Reward>.from(rewards);
    debugPrint('📂 Loaded: rewards_list (${rewards.length} items)');
    return rewards;
  }

  List<Reward> getAllRewards() {
    try {
      // Pending rewards are appended exactly once, regardless of cache state.
      return <Reward>[..._getPersistedRewards(), ..._pendingRewards];
    } catch (e) {
      // Never crash a screen because of malformed local data.
      debugPrint('⚠️ getAllRewards() failed — data may be corrupted: $e');
      return List<Reward>.from(_pendingRewards);
    }
  }

  int getTotalByType(RewardType type) {
    return getAllRewards().where((r) => r.type == type).length;
  }

  int getTotalRewards() {
    return getAllRewards().length;
  }

  Future<void> saveRewards3D(List<Map<String, dynamic>> items) async {
    try {
      await _p.setString('rewards_3d', jsonEncode(items));
      debugPrint('💾 Saved: rewards_3d (${items.length} items)');
    } catch (e) {
      debugPrint('⚠️ saveRewards3D() failed: $e');
      rethrow;
    }
  }

  List<Map<String, dynamic>> getRewards3D() {
    try {
      final json = _p.getString('rewards_3d');
      if (json == null || json.isEmpty) return [];
      final list = jsonDecode(json) as List<dynamic>;
      return list.cast<Map<String, dynamic>>();
    } catch (e) {
      // قراءة آمنة: شاشة 3D تناديها مباشرة في initState.
      debugPrint('⚠️ getRewards3D() failed — data may be corrupted: $e');
      return <Map<String, dynamic>>[];
    }
  }

  bool hasSeenOnboarding() {
    return _p.getBool('has_seen_onboarding') ?? false;
  }

  Future<void> setOnboardingSeen([bool seen = true]) async {
    await _p.setBool('has_seen_onboarding', seen);
  }

  /// 🌙 فهرس صيغة الصلاة على النبي ﷺ المعروضة (يدور يوم الجمعة عند كل فتح).
  int getSalahNabiIndex() => _p.getInt('salah_nabi_rotation_index') ?? 0;

  Future<void> setSalahNabiIndex(int index) =>
      _p.setInt('salah_nabi_rotation_index', index);

  /// 🌅 وضع إضاءة عالم الجنة ثلاثي الأبعاد.
  /// 0 = تلقائي حسب ساعة الجهاز (الافتراضي)، 1 = فجر، 2 = ظهيرة، 3 = ليل.
  int getDayLightMode() => _p.getInt('day_light_mode') ?? 0;

  Future<void> setDayLightMode(int mode) => _p.setInt('day_light_mode', mode);

  /// 🎚️ جهارة أصوات التطبيق (0.0 – 1.0). الافتراضي: النصف، ويستطيع
  /// المستخدم رفعها أو خفضها بحرية.
  double getAudioVolume() => _p.getDouble('audio_volume') ?? 0.5;

  Future<void> setAudioVolume(double volume) =>
      _p.setDouble('audio_volume', volume.clamp(0.0, 1.0));

  /// 🌿 معرّفات طبقات الطبيعة المختارة للمزج (مثل `river_pure`).
  List<String> getMixLayers() =>
      _p.getStringList('mix_layers') ?? const <String>[];

  Future<void> setMixLayers(List<String> ids) =>
      _p.setStringList('mix_layers', ids);

  /// مزامنة التسبيحات التي تمّت من الودجت على الشاشة الرئيسية خارج التطبيق
  /// وتحويلها إلى غراس فعلية في [rewards_list] وتحديث العدادات فور العودة للتطبيق.
  Future<bool> reconcileWidgetTaps() async {
    try {
      // Commit app-side buffered work first so the widget reconciliation starts
      // from a stable persisted snapshot.
      await flushBuffer();
      if (_pendingDhikrCounts.isNotEmpty || _pendingRewards.isNotEmpty) {
        debugPrint('⚠️ Widget reconciliation deferred: pending writes remain.');
        return false;
      }

      await _p.reload();
      _cachedRewardsList = null;

      final currentRewards = _getPersistedRewards();
      final existingIds = currentRewards.map((reward) => reward.id).toSet();
      final newRewards = <Reward>[];
      final markerUpdates = <String, int>{};
      final rng = Random();
      final now = DateTime.now();

      for (final dhikr in adhkarList) {
        final currentCount = _p.getInt('dhikr_count_${dhikr.id}') ?? 0;
        final markerKey = 'widget_reconciled_${dhikr.id}';

        if (!_p.containsKey(markerKey)) {
          markerUpdates[markerKey] = currentCount;
          continue;
        }

        final lastReconciled = _p.getInt(markerKey) ?? currentCount;
        if (currentCount <= lastReconciled) continue;

        // Stable IDs make a retry after a crash between reward persistence and
        // marker persistence idempotent: already-written taps are not recreated.
        for (var tapIndex = lastReconciled; tapIndex < currentCount; tapIndex++) {
          final id = '${dhikr.id}_widget_$tapIndex';
          if (!existingIds.add(id)) continue;

          newRewards.add(Reward(
            id: id,
            type: dhikr.rewardType,
            posX: rng.nextDouble(),
            posY: 0.4 + (rng.nextDouble() * 0.5),
            earnedAt: now.add(Duration(microseconds: tapIndex)),
            dhikrId: dhikr.id,
          ));
        }
        markerUpdates[markerKey] = currentCount;
      }

      // Persist rewards before advancing reconciliation markers. If the app
      // stops between these writes, deterministic IDs prevent duplicates on retry.
      if (newRewards.isNotEmpty) {
        final updatedRewards = <Reward>[...currentRewards, ...newRewards];
        final jsonList = updatedRewards.map((reward) => reward.toJson()).toList();
        await _p.setString('rewards_list', jsonEncode(jsonList));
        _cachedRewardsList = updatedRewards;
      }

      for (final entry in markerUpdates.entries) {
        await _p.setInt(entry.key, entry.value);
      }

      if (newRewards.isNotEmpty) {
        debugPrint('🌾 Added ${newRewards.length} new rewards from home widget!');
      }
      return newRewards.isNotEmpty || markerUpdates.isNotEmpty;
    } catch (e) {
      debugPrint('⚠️ reconcileWidgetTaps failed: $e');
      return false;
    }
  }

  Future<void> clearAll() async {
    await _p.clear();
    _pendingDhikrCounts.clear();
    _pendingRewards.clear();
    _cachedRewardsList = <Reward>[];
    _lastFlushTime = DateTime.now();
  }
}

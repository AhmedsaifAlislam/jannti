import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jannti/data/adhkar_data.dart';
import 'package:jannti/models/reward.dart';
import 'package:jannti/models/reward_type.dart';
import 'package:jannti/services/storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StorageService storage;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    storage = StorageService();
    await storage.init();
  });

  setUp(() async {
    await storage.clearAll();
  });

  Reward reward(String id) => Reward(
        id: id,
        type: RewardType.palmTree,
        posX: 0.25,
        posY: 0.5,
        earnedAt: DateTime.utc(2026, 12, 5),
        dhikrId: 'subhanallah',
      );

  test('buffered rewards appear once before and after flush', () async {
    storage.recordDhikrBuffered('subhanallah', 1, reward('r1'));

    expect(storage.getAllRewards().map((item) => item.id), ['r1']);
    expect(storage.getTotalRewards(), 1);

    await storage.flushBuffer();

    expect(storage.getAllRewards().map((item) => item.id), ['r1']);
    expect(storage.getTotalRewards(), 1);

    await storage.flushBuffer();
    expect(storage.getAllRewards().map((item) => item.id), ['r1']);

    final prefs = await SharedPreferences.getInstance();
    final saved = jsonDecode(prefs.getString('rewards_list')!) as List;
    expect(saved, hasLength(1));
    expect(saved.single['id'], 'r1');
  });

  test('multiple buffered rewards are not duplicated on flush', () async {
    storage.recordDhikrBuffered('subhanallah', 1, reward('r1'));
    storage.recordDhikrBuffered('subhanallah', 2, reward('r2'));
    storage.recordDhikrBuffered('subhanallah', 3, reward('r3'));

    expect(storage.getTotalRewards(), 3);
    await storage.flushBuffer();

    expect(storage.getTotalRewards(), 3);
    expect(
      storage.getAllRewards().map((item) => item.id).toSet(),
      {'r1', 'r2', 'r3'},
    );

    final prefs = await SharedPreferences.getInstance();
    final saved = jsonDecode(prefs.getString('rewards_list')!) as List;
    expect(saved, hasLength(3));
  });

  test('buffered dhikr count remains the latest value after flush', () async {
    storage.recordDhikrBuffered('subhanallah', 1, reward('r1'));
    storage.recordDhikrBuffered('subhanallah', 2, reward('r2'));

    expect(storage.getDhikrCount('subhanallah'), 2);
    await storage.flushBuffer();

    expect(storage.getDhikrCount('subhanallah'), 2);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('dhikr_count_subhanallah'), 2);
    expect(prefs.getInt('widget_reconciled_subhanallah'), 2);
  });
  test('widget reconciliation is idempotent across repeated runs', () async {
    final prefs = await SharedPreferences.getInstance();
    final dhikrId = adhkarList.first.id;
    await prefs.setInt('dhikr_count_$dhikrId', 5);
    await prefs.setInt('widget_reconciled_$dhikrId', 2);

    expect(await storage.reconcileWidgetTaps(), isTrue);
    expect(await storage.reconcileWidgetTaps(), isFalse);

    final widgetRewards = storage
        .getAllRewards()
        .where((item) => item.dhikrId == dhikrId)
        .toList();
    expect(widgetRewards, hasLength(3));
    expect(
      widgetRewards.map((item) => item.id).toSet(),
      {
        '${dhikrId}_widget_2',
        '${dhikrId}_widget_3',
        '${dhikrId}_widget_4',
      },
    );
  });

  test('recovers an interrupted counter and widget-marker commit', () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'counter_commit_journal_v1',
      jsonEncode({
        'counts': {'subhanallah': 7},
        'rewards': [reward('journal-reward').toJson()],
      }),
    );

    await storage.init();

    expect(prefs.getInt('dhikr_count_subhanallah'), 7);
    expect(prefs.getInt('widget_reconciled_subhanallah'), 7);
    expect(prefs.containsKey('counter_commit_journal_v1'), isFalse);
    expect(storage.getAllRewards().map((item) => item.id), ['journal-reward']);
  });

}

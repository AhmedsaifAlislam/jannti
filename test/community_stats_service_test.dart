import 'package:flutter_test/flutter_test.dart';
import 'package:jannti/services/community_stats_service.dart';

void main() {
  test('synthetic community count remains disabled even with remote config', () {
    final service = CommunityStatsService();
    service.configure(base: 14200, enabled: true, growthPerDay: 100);

    expect(service.enabled, isFalse);
    expect(service.trueBase, 0);
    expect(service.displayed.value, 0);
    expect(service.computeDisplayed(DateTime.utc(2026, 12, 5)), 0);
  });
}

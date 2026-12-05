import 'package:flutter/foundation.dart';

/// Community counts are intentionally disabled until a real, consent-based
/// analytics source exists. A remotely configured estimate must never be shown
/// as a live active-user count.
class CommunityStatsService {
  static final CommunityStatsService _instance =
      CommunityStatsService._internal();
  factory CommunityStatsService() => _instance;
  CommunityStatsService._internal();

  final ValueNotifier<int> _displayed = ValueNotifier<int>(0);
  ValueNotifier<int> get displayed => _displayed;

  final ValueNotifier<bool> _reveal = ValueNotifier<bool>(false);
  ValueNotifier<bool> get reveal => _reveal;

  bool get enabled => false;

  /// No synthetic base, growth, or time-based drift is accepted.
  int get trueBase => 0;

  /// Kept as a compatibility boundary for existing update configuration.
  /// The values are deliberately ignored until verified metrics are available.
  void configure({int? base, bool? enabled, int? growthPerDay}) {
    _displayed.value = 0;
    _reveal.value = false;
  }

  void start() {
    _displayed.value = 0;
  }

  void stop() {
    _displayed.value = 0;
  }

  void revealTrueNumber() {
    _reveal.value = false;
  }

  int computeDisplayed(DateTime now) => 0;
}

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// خدمة مزامنة الودجت التفاعلي على الشاشة الرئيسية (Home Screen Widget)
class WidgetSyncService {
  static const MethodChannel _channel = MethodChannel('com.example.jannti/widget');

  /// تحديث كافة الودجات على الشاشة الرئيسية
  static Future<void> updateWidget() async {
    if (kIsWeb) return;
    try {
      await _channel.invokeMethod('updateWidget');
    } catch (e) {
      debugPrint('⚠️ Widget update error: $e');
    }
  }

  /// مزامنة عداد ذكر محدد إلى الودجت
  static Future<void> syncDhikr(String dhikrId, int count) async {
    if (kIsWeb) return;
    try {
      await _channel.invokeMethod('syncDhikr', {
        'id': dhikrId,
        'count': count,
      });
    } catch (e) {
      debugPrint('⚠️ Widget sync error: $e');
    }
  }
}

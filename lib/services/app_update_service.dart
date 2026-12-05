import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'url_launcher_stub.dart' if (dart.library.html) 'url_launcher_web.dart';

import '../models/app_version_info.dart';
import '../widgets/jannati_update_dialog.dart';
import '../services/community_stats_service.dart';

class AppUpdateService {
  static final AppUpdateService _instance = AppUpdateService._internal();
  factory AppUpdateService() => _instance;
  AppUpdateService._internal();

  static const int currentVersionCode = 6;
  static const String currentVersionName = '1.0.5';

  // 🌐 Default remote configuration endpoint
  // مربوط بمستودعك على GitHub
  static String updateConfigUrl =
      'https://raw.githubusercontent.com/AhmedsaifAlislam/jannti/main/version.json';

  static const MethodChannel _channel = MethodChannel(
    'com.example.jannti/audio',
  );

  bool _isChecking = false;
  bool get isChecking => _isChecking;

  /// استعلام عن تقدم تنزيل الـ APK من الـ DownloadManager
  Future<Map<String, dynamic>> getDownloadProgress() async {
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'getApkDownloadProgress',
      );
      return result ?? {'status': 'idle', 'progress': 0.0};
    } catch (_) {
      return {'status': 'idle', 'progress': 0.0};
    }
  }

  /// تثبيت الـ APK المحمّل مسبقًا
  Future<void> installDownloadedApk({required String expectedSha256}) async {
    if (!_isValidSha256(expectedSha256)) return;
    try {
      await _channel.invokeMethod('installDownloadedApk', {'sha256': expectedSha256});
    } catch (e) {
      debugPrint('⚠️ Install error: $e');
    }
  }

  /// Fetches remote version info from [updateConfigUrl]
  Future<AppVersionInfo?> fetchRemoteVersion() async {
    try {
      final uri = Uri.parse(updateConfigUrl);
      if (uri.scheme != 'https' || uri.host != 'raw.githubusercontent.com' || uri.path != '/AhmedsaifAlislam/jannti/main/version.json') return null;
      final response = await http.get(uri).timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final data = json.decode(utf8.decode(response.bodyBytes));
        if (data is Map<String, dynamic>) {
          final info = AppVersionInfo.fromJson(data);
          if (!_isValidSha256(info.apkSha256)) return null;
          if (!_isTrustedReleaseUrl(info.apkUrl, requireApk: true)) return null;
          if (info.webUrl != null && !_isTrustedReleaseUrl(info.webUrl!, requireApk: false)) return null;
          return info;
        }
      }
    } catch (e) {
      debugPrint('ℹ️ Update check network note: $e');
    }
    return null;
  }

  /// Checks for updates and displays the luxury dialog if an update is available.
  /// If [isManual] is true, it displays feedback SnackBar if already up to date or failed.
  Future<void> checkAndPromptUpdate(
    BuildContext context, {
    bool isManual = false,
  }) async {
    if (_isChecking) return;
    _isChecking = true;

    try {
      if (isManual) {
        _showSnackBar(
          context,
          'جارٍ التحقق من وجود تحديثات مباركة... ⏳',
          isGold: false,
        );
      }

      final remoteInfo = await fetchRemoteVersion();

      if (!context.mounted) return;

      if (remoteInfo == null) {
        if (isManual) {
          _showSnackBar(
            context,
            'تعذر التحقق من التحديثات، تأكد من اتصال الإنترنت 📶',
            isGold: false,
          );
        }
        return;
      }

      // تهيئة خدمة المستخدمين النشطين من التهيئة البُعدية (بدون طلب شبكة إضافي)
      CommunityStatsService().configure(
        base: remoteInfo.activeUsersBase,
        enabled: remoteInfo.activeUsersEnabled,
        growthPerDay: remoteInfo.activeUsersGrowthPerDay,
      );

      // Check if remote version is newer
      if (remoteInfo.versionCode > currentVersionCode) {
        await JannatiUpdateDialog.show(
          context: context,
          versionInfo: remoteInfo,
          onUpdate: () => openDownloadUrl(remoteInfo.apkUrl, expectedSha256: remoteInfo.apkSha256),
        );
      } else {
        if (isManual) {
          _showSnackBar(
            context,
            'أنت تستخدم أحدث إصدار مبارك من جنّتي (v$currentVersionName) 🌿✨',
            isGold: true,
          );
        }
      }
    } finally {
      _isChecking = false;
    }
  }

  /// Opens the APK download URL or initiates in-app download & install
  Future<void> openDownloadUrl(String url, {required String expectedSha256}) async {
    if (!_isValidSha256(expectedSha256)) return;
    if (!_isTrustedReleaseUrl(url, requireApk: url.toLowerCase().endsWith('.apk'))) {
      debugPrint('⚠️ Rejected untrusted update URL');
      return;
    }

    try {
      if (kIsWeb) {
        launchWebUrl(url);
      } else {
        if (url.toLowerCase().endsWith('.apk')) {
          await _channel.invokeMethod('downloadAndInstallApk', {'url': url, 'sha256': expectedSha256});
        } else {
          await _channel.invokeMethod('openUrl', {'url': url});
        }
      }
      debugPrint('🚀 Handled update URL: $url');
    } catch (e) {
      debugPrint('⚠️ Error launching update URL: $e');
    }
  }

  bool _isValidSha256(String value) => RegExp(r'^[a-fA-F0-9]{64}
    final uri = Uri.tryParse(raw);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'github.com' ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort ||
        uri.hasQuery ||
        uri.hasFragment) {
      return false;
    }
    final parts = uri.pathSegments;
    if (parts.length < 5 ||
        parts[0] != 'AhmedsaifAlislam' ||
        parts[1] != 'jannti' ||
        parts[2] != 'releases') {
      return false;
    }
    if (requireApk) {
      return parts.length == 6 &&
          parts[3] == 'download' &&
          parts[5].toLowerCase().endsWith('.apk');
    }
    return parts.length == 5 && parts[3] == 'tag';
  }

  void _showSnackBar(
    BuildContext context,
    String message, {
    bool isGold = false,
  }) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          textDirection: TextDirection.rtl,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: isGold ? const Color(0xFFFFD700) : Colors.white,
          ),
        ),
        backgroundColor: const Color(0xFF0D2818),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: isGold ? const Color(0xFFFFD700) : Colors.white24,
            width: 1.2,
          ),
        ),
        duration: const Duration(seconds: 3),
      ),
    );
  }
}
).hasMatch(value);

  bool _isTrustedReleaseUrl(String raw, {required bool requireApk}) {
    final uri = Uri.tryParse(raw);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'github.com' ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort ||
        uri.hasQuery ||
        uri.hasFragment) {
      return false;
    }
    final parts = uri.pathSegments;
    if (parts.length < 5 ||
        parts[0] != 'AhmedsaifAlislam' ||
        parts[1] != 'jannti' ||
        parts[2] != 'releases') {
      return false;
    }
    if (requireApk) {
      return parts.length == 6 &&
          parts[3] == 'download' &&
          parts[5].toLowerCase().endsWith('.apk');
    }
    return parts.length == 5 && parts[3] == 'tag';
  }

  void _showSnackBar(
    BuildContext context,
    String message, {
    bool isGold = false,
  }) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          textDirection: TextDirection.rtl,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: isGold ? const Color(0xFFFFD700) : Colors.white,
          ),
        ),
        backgroundColor: const Color(0xFF0D2818),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: isGold ? const Color(0xFFFFD700) : Colors.white24,
            width: 1.2,
          ),
        ),
        duration: const Duration(seconds: 3),
      ),
    );
  }
}

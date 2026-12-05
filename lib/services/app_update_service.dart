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

  static String updateConfigUrl =
      'https://raw.githubusercontent.com/AhmedsaifAlislam/jannti/main/version.json';

  static const MethodChannel _channel = MethodChannel(
    'com.example.jannti/audio',
  );

  bool _isChecking = false;
  bool get isChecking => _isChecking;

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

  Future<void> installDownloadedApk() async {
    try {
      await _channel.invokeMethod('installDownloadedApk');
    } catch (e) {
      debugPrint('⚠️ Install error: $e');
    }
  }

  Future<AppVersionInfo?> fetchRemoteVersion() async {
    try {
      final uri = Uri.parse(updateConfigUrl);
      final response = await http.get(uri).timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final data = json.decode(utf8.decode(response.bodyBytes));
        if (data is Map<String, dynamic>) {
          return AppVersionInfo.fromJson(data);
        }
      }
    } catch (e) {
      debugPrint('ℹ️ Update check network note: $e');
    }
    return null;
  }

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

      // Community figures are disabled until a verified source exists.
      CommunityStatsService().configure(
        base: remoteInfo.activeUsersBase,
        enabled: remoteInfo.activeUsersEnabled,
        growthPerDay: remoteInfo.activeUsersGrowthPerDay,
      );

      if (remoteInfo.versionCode > currentVersionCode) {
        if (!remoteInfo.hasValidApkSha256 ||
            !_isTrustedReleaseApkUrl(remoteInfo.apkUrl)) {
          _showSnackBar(
            context,
            'تم إيقاف التحديث: رابط أو بصمة ملف APK غير موثوقين.',
            isGold: false,
          );
          return;
        }

        await JannatiUpdateDialog.show(
          context: context,
          versionInfo: remoteInfo,
          onUpdate: () => openDownloadUrl(
            remoteInfo.apkUrl,
            expectedSha256: remoteInfo.apkSha256,
          ),
        );
      } else if (isManual) {
        _showSnackBar(
          context,
          'أنت تستخدم أحدث إصدار مبارك من جنّتي (v$currentVersionName) 🌿✨',
          isGold: true,
        );
      }
    } finally {
      _isChecking = false;
    }
  }

  bool _isTrustedReleaseApkUrl(String value) {
    final uri = Uri.tryParse(value);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.toLowerCase() == 'github.com' &&
        uri.userInfo.isEmpty &&
        uri.port == 443 &&
        uri.path.startsWith('/AhmedsaifAlislam/jannti/releases/download/') &&
        uri.path.toLowerCase().endsWith('.apk');
  }

  /// Only install APKs from this repository's HTTPS Releases with a manifest
  /// SHA-256. Native Android verifies the downloaded bytes before installation.
  Future<void> openDownloadUrl(
    String url, {
    String? expectedSha256,
  }) async {
    if (url.isEmpty) return;

    try {
      if (!_isTrustedReleaseApkUrl(url) ||
          !RegExp(r'^[a-fA-F0-9]{64}.hasMatch(expectedSha256 ?? '')) {
        throw const FormatException(
          'APK update requires a trusted HTTPS release URL and SHA-256.',
        );
      }

      if (kIsWeb) {
        launchWebUrl(url);
      } else {
        await _channel.invokeMethod('downloadAndInstallApk', {
          'url': url,
          'sha256': expectedSha256!.toLowerCase(),
        });
      }
      debugPrint('🚀 Handled verified update URL: $url');
    } catch (e) {
      debugPrint('⚠️ Error launching update URL: $e');
    }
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
).hasMatch(expectedSha256 ?? '')) {
        throw const FormatException(
          'APK update requires a trusted HTTPS release URL and SHA-256.',
        );
      }

      if (kIsWeb) {
        launchWebUrl(url);
      } else {
        await _channel.invokeMethod('downloadAndInstallApk', {
          'url': url,
          'sha256': expectedSha256!.toLowerCase(),
        });
      }
      debugPrint('🚀 Handled verified update URL: $url');
    } catch (e) {
      debugPrint('⚠️ Error launching update URL: $e');
    }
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

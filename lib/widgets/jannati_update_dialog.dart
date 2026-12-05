import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/app_version_info.dart';
import '../services/app_update_service.dart';
import 'jannati_logo.dart';

// ─────────────────────────────────────────────
// حالات زر التنزيل
// ─────────────────────────────────────────────
enum _DownloadState { idle, downloading, complete, failed }

class JannatiUpdateDialog extends StatefulWidget {
  final AppVersionInfo versionInfo;
  final VoidCallback onUpdate;

  const JannatiUpdateDialog({
    super.key,
    required this.versionInfo,
    required this.onUpdate,
  });

  static Future<void> show({
    required BuildContext context,
    required AppVersionInfo versionInfo,
    required VoidCallback onUpdate,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: !versionInfo.forceUpdate,
      builder: (ctx) => JannatiUpdateDialog(
        versionInfo: versionInfo,
        onUpdate: onUpdate,
      ),
    );
  }

  @override
  State<JannatiUpdateDialog> createState() => _JannatiUpdateDialogState();
}

class _JannatiUpdateDialogState extends State<JannatiUpdateDialog> {
  bool _showDismissButton = false;
  Timer? _delayTimer;
  Timer? _progressTimer;

  _DownloadState _downloadState = _DownloadState.idle;
  double _progress = 0.0;

  @override
  void initState() {
    super.initState();
    if (!widget.versionInfo.forceUpdate) {
      _delayTimer = Timer(const Duration(milliseconds: 3500), () {
        if (mounted) setState(() => _showDismissButton = true);
      });
    }
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _progressTimer?.cancel();
    super.dispose();
  }

  // ─── بدء التنزيل والاستطلاع ───────────────
  void _startDownload() {
    HapticFeedback.mediumImpact();
    setState(() {
      _downloadState = _DownloadState.downloading;
      _progress = 0.0;
      _showDismissButton = false; // أخفِ زر "لاحقًا" أثناء التنزيل
    });

    // استدعاء callback الأصلي الذي يبدأ downloadAndInstallApk
    widget.onUpdate();

    // استطلاع كل ثانية
    _progressTimer = Timer.periodic(const Duration(seconds: 1), (_) async {
      final data = await AppUpdateService().getDownloadProgress();
      if (!mounted) return;
      final status = data['status'] as String? ?? 'idle';
      final progress = (data['progress'] as num? ?? 0).toDouble();

      setState(() => _progress = progress.clamp(0.0, 1.0));

      if (status == 'complete') {
        _progressTimer?.cancel();
        setState(() => _downloadState = _DownloadState.complete);
        HapticFeedback.heavyImpact();
      } else if (status == 'failed') {
        _progressTimer?.cancel();
        setState(() => _downloadState = _DownloadState.failed);
      }
      // 'downloading' | 'idle' → keep polling
    });
  }

  // ─── تثبيت فوري بعد اكتمال التنزيل ────────
  void _installApk() {
    HapticFeedback.heavyImpact();
    AppUpdateService().installDownloadedApk(expectedSha256: widget.versionInfo.apkSha256);
  }

  // ─── إعادة المحاولة ─────────────────────────
  void _retry() {
    setState(() {
      _downloadState = _DownloadState.idle;
      _progress = 0.0;
    });
  }

  // ─── واجهة زر التنزيل (ثلاثة أوضاع) ────────
  Widget _buildActionButton() {
    switch (_downloadState) {
      // ── وضع الانتظار ──────────────────────
      case _DownloadState.idle:
        return Column(
          children: [
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _startDownload,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFFD700),
                  foregroundColor: const Color(0xFF03140C),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                  elevation: 6,
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.download_rounded, size: 20, color: Color(0xFF03140C)),
                    SizedBox(width: 8),
                    Text(
                      'تحميل وتثبيت التحديث الآن ⚡',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF03140C),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            // نص Play Protect
            const Text(
              '🔒 التطبيق مفتوح المصدر وآمن 100٪ — قد تظهر رسالة حماية Play من أندرويد، اضغط "تثبيت على أي حال".',
              style: TextStyle(fontSize: 11, color: Colors.white38, height: 1.5),
              textAlign: TextAlign.center,
            ),
          ],
        );

      // ── وضع جارٍ التنزيل ─────────────────
      case _DownloadState.downloading:
        final pct = (_progress * 100).toInt();
        return Column(
          children: [
            // شريط تقدم خطي
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: _progress > 0 ? _progress : null,
                minHeight: 8,
                backgroundColor: Colors.white10,
                valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFFFD700)),
              ),
            ),
            const SizedBox(height: 10),
            // نسبة + أيقونة دائرية
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    value: _progress > 0 ? _progress : null,
                    strokeWidth: 2.5,
                    color: const Color(0xFFFFD700),
                    backgroundColor: Colors.white10,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  _progress > 0
                      ? 'جارٍ التنزيل: $pct٪'
                      : 'جارٍ الاتصال...',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFFFD700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // زر معطّل أثناء التنزيل
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white10,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                  elevation: 0,
                ),
                child: const Text(
                  'جارٍ التنزيل...',
                  style: TextStyle(fontSize: 14, color: Colors.white38),
                ),
              ),
            ),
          ],
        );

      // ── وضع اكتمال التنزيل ───────────────
      case _DownloadState.complete:
        return Column(
          children: [
            // شريط ممتلئ أخضر
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: const LinearProgressIndicator(
                value: 1.0,
                minHeight: 8,
                backgroundColor: Colors.white10,
                valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF4CAF50)),
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              '✅ اكتمل التنزيل — اضغط لتثبيت التحديث',
              style: TextStyle(
                fontSize: 12,
                color: Color(0xFF4CAF50),
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _installApk,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF388E3C),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                  elevation: 6,
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.install_mobile_rounded, size: 20),
                    SizedBox(width: 8),
                    Text(
                      '⚡ التحديث جاهز — ثبّت الآن 📦',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              '🔒 قد تظهر رسالة Play Protect — اضغط "تثبيت على أي حال".',
              style: TextStyle(fontSize: 11, color: Colors.white38, height: 1.5),
              textAlign: TextAlign.center,
            ),
          ],
        );

      // ── وضع الفشل ────────────────────────
      case _DownloadState.failed:
        return Column(
          children: [
            const Text(
              '⚠️ فشل التنزيل — تحقق من اتصال الإنترنت',
              style: TextStyle(fontSize: 12, color: Colors.redAccent),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _retry,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.redAccent.withValues(alpha: 0.15),
                  foregroundColor: Colors.redAccent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                    side: const BorderSide(color: Colors.redAccent, width: 1),
                  ),
                  elevation: 0,
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.refresh_rounded, size: 20),
                    SizedBox(width: 8),
                    Text(
                      'فشل التنزيل — أعد المحاولة 🔄',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: PopScope(
        canPop: !widget.versionInfo.forceUpdate &&
            _downloadState != _DownloadState.downloading,
        child: Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 420),
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0D2818), Color(0xFF03140C)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: const Color(0xFFFFD700).withValues(alpha: 0.6),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFFFD700).withValues(alpha: 0.15),
                  blurRadius: 30,
                  spreadRadius: 2,
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.7),
                  blurRadius: 20,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // ── لوجو ──────────────────────────────────
                const Center(child: JannatiLogo(size: 72, showGlow: true)),
                const SizedBox(height: 16),

                // ── العنوان ───────────────────────────────
                ShaderMask(
                  shaderCallback: (bounds) => const LinearGradient(
                    colors: [
                      Color(0xFFFFF9C4),
                      Color(0xFFFFD700),
                      Color(0xFFFFA000),
                    ],
                  ).createShader(bounds),
                  child: Text(
                    widget.versionInfo.title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 8),

                // ── شريحة الإصدار ─────────────────────────
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFD700).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: const Color(0xFFFFD700).withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    'الإصدار الجديد: v${widget.versionInfo.versionName}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFFFD700),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // ── ملاحظات الإصدار ───────────────────────
                if (widget.versionInfo.releaseNotes.isNotEmpty) ...[
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      'ما الجديد في هذا الإصدار المبارك:',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    constraints: const BoxConstraints(maxHeight: 160),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.08),
                      ),
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: widget.versionInfo.releaseNotes.map((note) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('🌿 ', style: TextStyle(fontSize: 12)),
                                Expanded(
                                  child: Text(
                                    note,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      height: 1.4,
                                      color: Colors.white70,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],

                // ── زر الإجراء (يتغيّر حسب الحالة) ─────────
                _buildActionButton(),

                // ── زر "تذكيري لاحقاً" ──────────────────────
                if (!widget.versionInfo.forceUpdate &&
                    _downloadState != _DownloadState.downloading) ...[
                  const SizedBox(height: 10),
                  AnimatedOpacity(
                    opacity: _showDismissButton ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 600),
                    child: _showDismissButton
                        ? TextButton(
                            onPressed: () => Navigator.of(context).pop(),
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.white24,
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 4,
                              ),
                            ),
                            child: const Text(
                              'تذكيري لاحقاً',
                              style: TextStyle(fontSize: 11, color: Colors.white30),
                            ),
                          )
                        : const SizedBox(height: 28),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

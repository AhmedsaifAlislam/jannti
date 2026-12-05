import 'dart:io';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

class AssetDownloadService {
  static final AssetDownloadService _instance =
      AssetDownloadService._internal();
  factory AssetDownloadService() => _instance;
  AssetDownloadService._internal();

  /// ملف الـ zip صار خارج المستودع (كان 18 ميجا داخل التاريخ).
  /// يُرفع مرة واحدة كـ Release asset على وسم `models-v1` ولا يُحذف أبدًا،
  /// لأن تطبيقات المستخدمين المثبّتة تنزّله من هذا الرابط بالحرف.
  static const String remoteZipUrl =
      'https://github.com/AhmedsaifAlislam/jannti/releases/download/models-v1/jannati_tier_models.zip';

  bool _isDownloading = false;
  bool get isDownloading => _isDownloading;

  double _downloadProgress = 0.0;
  double get downloadProgress => _downloadProgress;

  /// Directory where models will reside: `app_docs/3d_models`
  Future<Directory> get modelsDirectory async {
    final baseDir = await getApplicationDocumentsDirectory();
    final targetDir = Directory('${baseDir.path}/3d_models');
    if (!targetDir.existsSync()) {
      targetDir.createSync(recursive: true);
    }
    return targetDir;
  }

  /// Check if high-resolution models are downloaded
  Future<bool> areHighResAssetsDownloaded() async {
    if (kIsWeb) return true; // Web serves from bundle/network
    try {
      final dir = await modelsDirectory;
      // We check if tier1/palm_seedling.glb exists
      final checkFile = File('${dir.path}/tier1/palm_seedling.glb');
      return checkFile.existsSync();
    } catch (e) {
      debugPrint('Error checking high res assets: $e');
      return false;
    }
  }

  static const int _maxArchiveBytes = 16 * 1024 * 1024;
  static const int _maxExtractedBytes = 64 * 1024 * 1024;
  static const int _maxArchiveFiles = 128;

  /// Reject absolute paths, traversal segments and platform-specific drive paths.
  String? _safeArchivePath(String archiveName) {
    final normalized = archiveName.replaceAll(String.fromCharCode(92), '/');
    if (normalized.isEmpty ||
        normalized.startsWith('/') ||
        normalized.contains(String.fromCharCode(0))) {
      return null;
    }

    final segments = normalized.split('/');
    if (segments.any((segment) =>
        segment.isEmpty || segment == '.' || segment == '..') ||
        segments.first.contains(':')) {
      return null;
    }

    return segments.join('/');
  }

  /// Download and extract high-res assets into a staging directory.
  /// The active model directory is replaced only after the complete archive
  /// has passed validation and extraction.
  Stream<double> downloadAndExtractAssets() async* {
    if (_isDownloading) return;
    _isDownloading = true;
    _downloadProgress = 0.0;
    final client = http.Client();

    yield 0.0;
    try {
      final request = http.Request('GET', Uri.parse(remoteZipUrl));
      final response = await client.send(request).timeout(
        const Duration(seconds: 30),
      );
      if (response.statusCode != 200) {
        throw HttpException(
          'Model download failed with HTTP ${response.statusCode}.',
        );
      }
      if (response.contentLength != null &&
          response.contentLength! > _maxArchiveBytes) {
        throw const FormatException('Model archive exceeds the download limit.');
      }

      final bytes = <int>[];
      await for (final chunk in response.stream) {
        if (bytes.length + chunk.length > _maxArchiveBytes) {
          throw const FormatException('Model archive exceeds the download limit.');
        }
        bytes.addAll(chunk);
        final total = response.contentLength;
        _downloadProgress = total != null && total > 0
            ? (bytes.length / total).clamp(0.0, 0.90)
            : 0.0;
        yield _downloadProgress;
      }

      if (bytes.isEmpty) {
        throw const FormatException('Model archive is empty.');
      }

      yield 0.92;
      final archive = ZipDecoder().decodeBytes(bytes);
      if (archive.length > _maxArchiveFiles) {
        throw const FormatException('Model archive contains too many entries.');
      }

      final validatedFiles = <({String path, List<int> bytes})>[];
      final seenPaths = <String>{};
      var extractedBytes = 0;

      for (final file in archive) {
        if (!file.isFile) continue;
        final safePath = _safeArchivePath(file.name);
        if (safePath == null) {
          throw FormatException('Unsafe path in model archive: ${file.name}');
        }
        if (!seenPaths.add(safePath)) {
          throw FormatException('Duplicate path in model archive: $safePath');
        }

        final data = file.content as List<int>;
        extractedBytes += data.length;
        if (extractedBytes > _maxExtractedBytes) {
          throw const FormatException('Extracted model data exceeds the size limit.');
        }
        validatedFiles.add((path: safePath, bytes: data));
      }

      if (validatedFiles.isEmpty ||
          !seenPaths.contains('tier1/palm_seedling.glb')) {
        throw const FormatException('Model archive is incomplete or invalid.');
      }

      final appDir = await getApplicationDocumentsDirectory();
      final targetDir = Directory('${appDir.path}/3d_models');
      final stagingDir = Directory('${appDir.path}/3d_models.staging');
      final backupDir = Directory('${appDir.path}/3d_models.backup');

      // Recover the previous complete model set if the process stopped after
      // moving it to backup but before promoting the staging directory.
      if (await backupDir.exists()) {
        final targetExists = await targetDir.exists();
        final targetIsEmpty = targetExists && targetDir.listSync().isEmpty;
        if (!targetExists || targetIsEmpty) {
          if (targetIsEmpty) await targetDir.delete(recursive: true);
          await backupDir.rename(targetDir.path);
        } else {
          await backupDir.delete(recursive: true);
        }
      }

      if (await stagingDir.exists()) {
        await stagingDir.delete(recursive: true);
      }
      await stagingDir.create(recursive: true);

      try {
        for (final entry in validatedFiles) {
          final outFile = File('${stagingDir.path}/${entry.path}');
          await outFile.parent.create(recursive: true);
          await outFile.writeAsBytes(entry.bytes, flush: true);
        }

        if (await backupDir.exists()) {
          await backupDir.delete(recursive: true);
        }
        final hadPreviousModels = await targetDir.exists();
        if (hadPreviousModels) {
          await targetDir.rename(backupDir.path);
        }

        try {
          await stagingDir.rename(targetDir.path);
        } catch (_) {
          if (hadPreviousModels && await backupDir.exists()) {
            await backupDir.rename(targetDir.path);
          }
          rethrow;
        }

        if (await backupDir.exists()) {
          await backupDir.delete(recursive: true);
        }
      } catch (_) {
        if (await stagingDir.exists()) {
          await stagingDir.delete(recursive: true);
        }
        rethrow;
      }

      _downloadProgress = 1.0;
      yield 1.0;
    } catch (e) {
      debugPrint('Error downloading tier models: $e');
      rethrow;
    } finally {
      client.close();
      _isDownloading = false;
    }
  }
}

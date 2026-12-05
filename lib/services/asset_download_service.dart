import 'dart:io';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Returns a normalized relative path for a ZIP entry, or null when it could
/// escape the extraction directory or address an absolute filesystem path.
@visibleForTesting
String? safeArchiveRelativePath(String filename) {
  if (filename.isEmpty || filename.contains('\u0000')) return null;

  // ZIP paths use '/', but reject Windows separators and drive/UNC paths too.
  final normalized = filename.replaceAll(String.fromCharCode(92), '/');
  if (normalized.startsWith('/') ||
      RegExp(r'^[a-zA-Z]:').hasMatch(normalized)) {
    return null;
  }

  final segments = normalized.split('/');
  if (segments.any(
    (segment) => segment.isEmpty || segment == '.' || segment == '..',
  )) {
    return null;
  }

  return segments.join('/');
}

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

  // Defensive ceilings: the current archive is ~18 MB and contains only the
  // staged tier models. Reject unexpected payloads before writing to disk.
  static const int _maxArchiveBytes = 64 * 1024 * 1024;
  static const int _maxExpandedBytes = 256 * 1024 * 1024;
  static const int _maxArchiveEntries = 256;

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
      final checkFile = File('${dir.path}/tier1/palm_seedling.glb');
      return checkFile.existsSync();
    } catch (e) {
      debugPrint('Error checking high res assets: $e');
      return false;
    }
  }

  /// Download and safely extract high-res assets ZIP.
  Stream<double> downloadAndExtractAssets() async* {
    if (_isDownloading) return;
    _isDownloading = true;
    _downloadProgress = 0.0;
    final client = http.Client();
    yield 0.0;

    try {
      final uri = Uri.parse(remoteZipUrl);
      if (uri.scheme != 'https' || uri.host != 'github.com') {
        throw const FormatException('Untrusted model archive URL');
      }

      final request = http.Request('GET', uri);
      final response = await client.send(request).timeout(
        const Duration(minutes: 2),
      );
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException(
          'Model archive request failed: HTTP ${response.statusCode}',
          uri: uri,
        );
      }
      final declaredLength = response.contentLength;
      if (declaredLength != null && declaredLength > _maxArchiveBytes) {
        throw const FormatException('Model archive exceeds the size limit');
      }

      final bytes = <int>[];
      await for (final chunk in response.stream) {
        if (bytes.length + chunk.length > _maxArchiveBytes) {
          throw const FormatException('Model archive exceeds the size limit');
        }
        bytes.addAll(chunk);
        final denominator = declaredLength ?? _maxArchiveBytes;
        _downloadProgress = (bytes.length / denominator).clamp(0.0, 0.90);
        yield _downloadProgress;
      }

      yield 0.92;
      final archive = ZipDecoder().decodeBytes(bytes);
      if (archive.length > _maxArchiveEntries) {
        throw const FormatException('Model archive contains too many entries');
      }

      // Validate every destination and the total expanded size before writing
      // any file. This blocks ZIP Slip and oversized expansion payloads.
      final validatedFiles = <(String, List<int>)>[];
      var expandedBytes = 0;
      for (final file in archive) {
        if (!file.isFile) continue;
        final relativePath = safeArchiveRelativePath(file.name);
        if (relativePath == null) {
          throw FormatException('Unsafe path in model archive: ${file.name}');
        }
        final data = file.content as List<int>;
        expandedBytes += data.length;
        if (expandedBytes > _maxExpandedBytes) {
          throw const FormatException('Expanded model archive exceeds the size limit');
        }
        validatedFiles.add((relativePath, data));
      }

      final targetDir = await modelsDirectory;
      for (final entry in validatedFiles) {
        final outFile = File(
          '${targetDir.path}${Platform.pathSeparator}${entry.$1.replaceAll('/', Platform.pathSeparator)}',
        );
        outFile.parent.createSync(recursive: true);
        await outFile.writeAsBytes(entry.$2, flush: true);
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

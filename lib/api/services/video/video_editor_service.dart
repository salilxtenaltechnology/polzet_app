import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Native video processing helper for CreateFlicks editing operations.
class VideoEditorService {
  VideoEditorService._();

  static const MethodChannel _channel = MethodChannel(
    'com.polzet_app/video_editor',
  );

  /// Extracts a lightweight JPEG thumbnail from the first frame of [inputFile].
  static Future<Uint8List?> extractVideoThumbnail(File inputFile) async {
    try {
      final result = await _channel.invokeMethod<Uint8List>(
        'extractVideoThumbnail',
        {'inputPath': inputFile.path},
      );
      return result;
    } on PlatformException catch (e) {
      debugPrint('PlatformException extracting thumbnail: ${e.message}');
    } catch (e) {
      debugPrint('Error extracting thumbnail: $e');
    }
    return null;
  }

  /// Rotates [inputFile] clockwise by [quarterTurns] * 90 degrees, center-crops
  /// to [targetAspectRatio], and/or applies a 4x5 [colorMatrix] filter,
  /// returning the exported [File] or null on failure.
  static Future<File?> processVideo(
    File inputFile, {
    int quarterTurns = 0,
    double? targetAspectRatio,
    List<double>? colorMatrix,
  }) async {
    final normalizedTurns = ((quarterTurns % 4) + 4) % 4;
    final bool hasAspectCrop =
        targetAspectRatio != null && targetAspectRatio > 0;
    final bool hasColorMatrix =
        colorMatrix != null && colorMatrix.length == 20;
    if (normalizedTurns == 0 && !hasAspectCrop && !hasColorMatrix) {
      return inputFile;
    }

    final int degrees = normalizedTurns * 90;
    final String outputPath =
        '${Directory.systemTemp.path}/flick_edited_${DateTime.now().millisecondsSinceEpoch}.mp4';

    try {
      final resultPath = await _channel.invokeMethod<String>('processVideo', {
        'inputPath': inputFile.path,
        'outputPath': outputPath,
        'degrees': degrees,
        if (hasAspectCrop) 'aspectRatio': targetAspectRatio,
        if (hasColorMatrix) 'colorMatrix': colorMatrix,
      });

      if (resultPath != null && resultPath.isNotEmpty) {
        final outputFile = File(resultPath);
        if (await outputFile.exists()) {
          return outputFile;
        }
      }
    } on PlatformException catch (e) {
      debugPrint('PlatformException processing video: ${e.message}');
    } catch (e) {
      debugPrint('Error processing video: $e');
    }
    return null;
  }

  /// Backward-compatible alias for rotation-only calls.
  static Future<File?> rotateVideo(
    File inputFile, {
    required int quarterTurns,
  }) {
    return processVideo(inputFile, quarterTurns: quarterTurns);
  }
}

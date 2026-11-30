import 'dart:io';
import 'dart:isolate';
import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../utils/logger.dart';

/// Service responsible for compressing images while preserving visual quality
/// and original resolution.
class ImageCompressionService {
  ImageCompressionService._();
  static final ImageCompressionService instance = ImageCompressionService._();

  /// Compresses the given [file] with high perceptual quality (default quality 85),
  /// stripping bloat and optimizing encoding without downscaling the resolution.
  ///
  /// Returns a new compressed [File] (typically in temp directory).
  /// If compression fails or produces a larger file, returns the original [file].
  ///
  /// On desktop (where `flutter_image_compress` has no implementation) the
  /// pure-Dart [compressOnDesktop] path is used instead.
  Future<File> compressImage(
    File file, {
    int quality = 85,
    CompressFormat format = CompressFormat.jpeg,
    int maxDimension = 4096,
  }) async {
    if (_isDesktop) {
      return compressOnDesktop(file, quality: quality, maxDimension: maxDimension);
    }
    try {
      final originalLength = await file.length();
      if (originalLength <= 0) return file;

      final tempDir = await getTemporaryDirectory();
      final ext = format == CompressFormat.webp
          ? '.webp'
          : (format == CompressFormat.png ? '.png' : '.jpg');
      final targetPath = p.join(
        tempDir.path,
        'compressed_${DateTime.now().millisecondsSinceEpoch}_${p.basenameWithoutExtension(file.path)}$ext',
      );

      final XFile? compressedXFile =
          await FlutterImageCompress.compressAndGetFile(
        file.absolute.path,
        targetPath,
        quality: quality,
        minWidth: maxDimension,
        minHeight: maxDimension,
        format: format,
        keepExif: false, // Strips bloated EXIF data while preserving correct orientation
        autoCorrectionAngle: true,
      );

      if (compressedXFile == null) {
        AppLogger.warning('Image compression returned null, using original file');
        return file;
      }

      final compressedFile = File(compressedXFile.path);
      final newLength = await compressedFile.length();

      AppLogger.info(
        'Image compressed: ${(originalLength / 1024).toStringAsFixed(1)} KB -> '
        '${(newLength / 1024).toStringAsFixed(1)} KB '
        '(-${((1 - newLength / originalLength) * 100).toStringAsFixed(1)}%)',
      );

      // If for any rare reason compressed size is larger, retain original
      if (newLength >= originalLength) {
        return file;
      }

      return compressedFile;
    } catch (e, stack) {
      AppLogger.error(
        'Failed to compress image, falling back to original: $e',
        error: e,
        stackTrace: stack,
      );
      return file;
    }
  }

  static bool get _isDesktop =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.macOS);

  /// Desktop replacement for the native cropper + compressor.
  ///
  /// Decodes with the pure-Dart `image` package in a background isolate, applies
  /// EXIF orientation, optionally centre-crops to a square (for circular
  /// avatars), downsizes so the longest side is at most [maxDimension], and
  /// re-encodes as JPEG. Returns the original [file] if anything fails.
  Future<File> compressOnDesktop(
    File file, {
    int quality = 85,
    int maxDimension = 2048,
    bool cropSquare = false,
  }) async {
    try {
      final tempDir = await getTemporaryDirectory();
      final targetPath = p.join(
        tempDir.path,
        'compressed_${DateTime.now().millisecondsSinceEpoch}_${p.basenameWithoutExtension(file.path)}.jpg',
      );
      final sourcePath = file.absolute.path;

      final ok = await Isolate.run(
        () => processFileForDesktop(
          sourcePath: sourcePath,
          targetPath: targetPath,
          quality: quality,
          maxDimension: maxDimension,
          cropSquare: cropSquare,
        ),
      );

      if (!ok) {
        AppLogger.warning('Desktop image decode failed, using original file');
        return file;
      }
      final result = File(targetPath);
      AppLogger.info(
        'Desktop image processed: ${((await file.length()) / 1024).toStringAsFixed(1)} KB -> '
        '${((await result.length()) / 1024).toStringAsFixed(1)} KB',
      );
      return result;
    } catch (e, stack) {
      AppLogger.error(
        'Desktop image processing failed, falling back to original: $e',
        error: e,
        stackTrace: stack,
      );
      return file;
    }
  }

  /// Decode [sourcePath], fix orientation, optionally centre-crop to a square,
  /// shrink so the longest side is <= [maxDimension], and write a JPEG to
  /// [targetPath]. Returns `false` if the file can't be decoded.
  @visibleForTesting
  static Future<bool> processFileForDesktop({
    required String sourcePath,
    required String targetPath,
    int quality = 85,
    int maxDimension = 2048,
    bool cropSquare = false,
  }) async {
    img.Image? image;
    try {
      image = await img.decodeImageFile(sourcePath);
    } on Object {
      return false; // unsupported or corrupt file
    }
    if (image == null) return false;
    var out = img.bakeOrientation(image);
    if (cropSquare) {
      final side = out.width < out.height ? out.width : out.height;
      out = img.copyCrop(
        out,
        x: (out.width - side) ~/ 2,
        y: (out.height - side) ~/ 2,
        width: side,
        height: side,
      );
    }
    final longest = out.width > out.height ? out.width : out.height;
    if (longest > maxDimension) {
      out = out.width >= out.height
          ? img.copyResize(out,
              width: maxDimension, interpolation: img.Interpolation.average)
          : img.copyResize(out,
              height: maxDimension, interpolation: img.Interpolation.average);
    }
    await File(targetPath).writeAsBytes(img.encodeJpg(out, quality: quality));
    return true;
  }
}

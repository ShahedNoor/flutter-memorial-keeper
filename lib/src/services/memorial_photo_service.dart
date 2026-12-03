import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../features/memorials/data/models/memorial_model.dart';
import '../utils/utils.dart';
import 'r2_storage_service.dart';

/// Memorial photos that are not in the cloud yet (taken while signed out, or
/// when an upload failed) live in the app's own `photos` folder; sync uploads
/// them once the memorial belongs to a signed-in account.
class MemorialPhotoService {
  MemorialPhotoService._();
  static final MemorialPhotoService instance = MemorialPhotoService._();

  /// True for a photo stored on this device rather than in the cloud.
  static bool isOnDevice(String? path) =>
      path != null && path.isNotEmpty && !path.startsWith('http');

  Future<Directory> _photosDir() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'photos'));
    await dir.create(recursive: true);
    return dir;
  }

  /// Copies [file] (usually in the temp folder, which the system may clear)
  /// into the app's photos folder and returns the new path.
  Future<String> keepOnDevice(File file) async {
    final dir = await _photosDir();
    final dest =
        p.join(dir.path, '${const Uuid().v4()}${p.extension(file.path)}');
    await file.copy(dest);
    return dest;
  }

  /// Uploads every device-only photo of [memorial] to [userId]'s storage and
  /// returns the memorial with cloud URLs in their place. A photo whose file
  /// is gone or whose upload fails keeps its path, so a later sync retries.
  Future<MemorialModel> uploadDevicePhotos(
    String userId,
    MemorialModel memorial,
  ) async {
    Future<String?> upload(String? path, {required bool isGrave}) async {
      if (!isOnDevice(path)) return path;
      final file = File(path!);
      if (!file.existsSync()) return path;
      final result = await R2StorageService.instance.uploadMemorialPhoto(
        userId: userId,
        memorialId: memorial.id,
        file: file,
        isGrave: isGrave,
      );
      return result.fold(
        (failure) {
          AppLogger.warning(
            'Photo upload for memorial ${memorial.id} failed: ${failure.message}',
            category: LogCategory.database,
          );
          return path;
        },
        (uploaded) {
          unawaited(_deleteIfOurs(file));
          return uploaded.publicUrl;
        },
      );
    }

    final profile = await upload(memorial.profilePhotoPath, isGrave: false);
    final grave = await upload(memorial.gravePhotoPath, isGrave: true);
    final memories = <String>[
      for (final path in memorial.memoryPhotoPaths)
        (await upload(path, isGrave: false)) ?? path,
    ];

    final changed = profile != memorial.profilePhotoPath ||
        grave != memorial.gravePhotoPath ||
        memories.join('\n') != memorial.memoryPhotoPaths.join('\n');
    if (!changed) return memorial;

    return MemorialModel.fromEntity(
      memorial.copyWith(
        profilePhotoPath: profile,
        gravePhotoPath: grave,
        memoryPhotoPaths: memories,
      ),
    );
  }

  /// Removes an uploaded file only when it is our own copy in the photos
  /// folder (never a file the user picked from elsewhere).
  Future<void> _deleteIfOurs(File file) async {
    try {
      final dir = await _photosDir();
      if (p.isWithin(dir.path, file.path)) await file.delete();
    } catch (e) {
      AppLogger.warning('Could not remove uploaded photo copy: $e');
    }
  }
}

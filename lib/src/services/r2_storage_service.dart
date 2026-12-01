import 'dart:io';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:fpdart/fpdart.dart';

import '../imports/core_imports.dart';

/// Result object returned by Cloudflare R2 upload operations.
class R2UploadResult {
  const R2UploadResult({
    required this.publicUrl,
    required this.storageKey,
    required this.bytesLength,
    required this.contentType,
  });

  /// The public HTTPS URL to access and render the uploaded object.
  final String publicUrl;

  /// The internal S3 / R2 storage key path (used for deletion and tracking).
  final String storageKey;

  /// Byte size of the uploaded file.
  final int bytesLength;

  /// MIME content type (e.g. image/jpeg, image/png).
  final String contentType;

  @override
  String toString() =>
      'R2UploadResult(publicUrl: $publicUrl, storageKey: $storageKey, size: $bytesLength)';
}

/// Service for managing Cloudflare R2 object storage through the
/// `memorial-keeper-storage` Worker (see `cloudflare/r2-worker/`).
///
/// The app never holds R2 credentials: it sends the user's Firebase ID token,
/// and the Worker only allows writes under `memorialkeeper/users/{uid}/`.
///
/// Multi-project ready:
/// All objects are namespaced by project (default: `memorialkeeper/`), owner user ID,
/// and resource type, ensuring clean multi-tenant isolation within a shared bucket.
class R2StorageService {
  R2StorageService._() {
    _dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 45),
        sendTimeout: const Duration(minutes: 2),
        receiveTimeout: const Duration(seconds: 45),
      ),
    );
  }

  static final R2StorageService instance = R2StorageService._();

  late final Dio _dio;

  /// Project namespace prefix to avoid bucket key collisions across projects.
  static const String projectNamespace = 'memorialkeeper';

  String get _workerUrl {
    final raw = dotenv.maybeGet('R2_WORKER_URL') ?? '';
    if (raw.isEmpty) {
      throw const ServerFailure('Photo storage is not configured (R2_WORKER_URL).');
    }
    return raw.endsWith('/') ? raw.substring(0, raw.length - 1) : raw;
  }

  String get _publicBaseUrl {
    final raw = dotenv.maybeGet('R2_PUBLIC_URL') ?? '';
    return raw.endsWith('/') ? raw.substring(0, raw.length - 1) : raw;
  }

  String _objectUrl(String key) =>
      '$_workerUrl/objects/${key.split('/').map(Uri.encodeComponent).join('/')}';

  Future<Map<String, String>> _authHeaders() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw const ServerFailure('Sign in to upload or delete photos.');
    }
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) {
      throw const ServerFailure('Could not get a sign-in token.');
    }
    return {'Authorization': 'Bearer $token'};
  }

  /// Generates a standardized storage key for a user avatar.
  /// Format: `memorialkeeper/users/{userId}/avatar/profile_{timestamp}.{ext}`
  String generateUserAvatarKey(String userId, String extension) {
    final ext = extension.replaceAll('.', '').toLowerCase();
    final ts = DateTime.now().millisecondsSinceEpoch;
    return '$projectNamespace/users/$userId/avatar/profile_$ts.$ext';
  }

  /// Generates a standardized storage key for a memorial photo.
  /// Format: `memorialkeeper/users/{userId}/memorials/{memorialId}/{person|grave}_{timestamp}.{ext}`
  String generateMemorialPhotoKey({
    required String userId,
    required String memorialId,
    required String extension,
    bool isGrave = false,
  }) {
    final ext = extension.replaceAll('.', '').toLowerCase();
    final ts = DateTime.now().millisecondsSinceEpoch;
    final prefix = isGrave ? 'grave' : 'person';
    return '$projectNamespace/users/$userId/memorials/$memorialId/${prefix}_$ts.$ext';
  }

  /// Extracts the R2 storage key from a full public or S3 URL.
  String? keyFromUrl(String? url) {
    if (url == null || url.trim().isEmpty) return null;
    final trimmed = url.trim();

    // Check public URL prefix
    if (_publicBaseUrl.isNotEmpty && trimmed.startsWith(_publicBaseUrl)) {
      final key = trimmed.substring(_publicBaseUrl.length);
      return key.startsWith('/') ? key.substring(1) : key;
    }

    // If it doesn't look like an HTTP URL, assume it's already a relative storage key
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      return trimmed;
    }

    return null;
  }

  /// High-level method: Uploads a user's profile avatar to R2.
  FutureEither<R2UploadResult> uploadUserProfilePhoto({
    required String userId,
    required File file,
  }) async {
    final ext = _resolveExtension(file.path);
    final key = generateUserAvatarKey(userId, ext);
    final contentType = _resolveContentType(ext);

    return uploadFile(
      key: key,
      file: file,
      contentType: contentType,
      operationName: 'uploadUserProfilePhoto',
    );
  }

  /// High-level method: Uploads a memorial photo (person or grave) to R2.
  FutureEither<R2UploadResult> uploadMemorialPhoto({
    required String userId,
    required String memorialId,
    required File file,
    bool isGrave = false,
  }) async {
    final ext = _resolveExtension(file.path);
    final key = generateMemorialPhotoKey(
      userId: userId,
      memorialId: memorialId,
      extension: ext,
      isGrave: isGrave,
    );
    final contentType = _resolveContentType(ext);

    return uploadFile(
      key: key,
      file: file,
      contentType: contentType,
      operationName: isGrave ? 'uploadGravePhoto' : 'uploadMemorialPhoto',
    );
  }

  /// Uploads a local file to R2 at the specified storage [key].
  FutureEither<R2UploadResult> uploadFile({
    required String key,
    required File file,
    String? contentType,
    String operationName = 'uploadFile',
  }) async {
    return runTask(
      () async {
        final bytes = await file.readAsBytes();
        final mime = contentType ?? _resolveContentType(_resolveExtension(file.path));
        return _performUpload(key: key, bytes: bytes, contentType: mime);
      },
      operation: 'r2.$operationName',
      category: LogCategory.backend,
      context: {'key': key, 'size': file.lengthSync()},
      requiresNetwork: true,
    );
  }

  /// Uploads raw bytes to R2 at the specified storage [key].
  FutureEither<R2UploadResult> uploadBytes({
    required String key,
    required Uint8List bytes,
    required String contentType,
    String operationName = 'uploadBytes',
  }) async {
    return runTask(
      () => _performUpload(key: key, bytes: bytes, contentType: contentType),
      operation: 'r2.$operationName',
      category: LogCategory.backend,
      context: {'key': key, 'size': bytes.length},
      requiresNetwork: true,
    );
  }

  /// Deletes an object from R2 given its storage key or full public URL.
  FutureEither<bool> deleteObject(String keyOrUrl) async {
    final key = keyFromUrl(keyOrUrl);
    if (key == null || key.isEmpty) {
      return right(true);
    }

    return runTask(
      () => _performDelete(key: key),
      operation: 'r2.deleteObject',
      category: LogCategory.backend,
      context: {'key': key},
      requiresNetwork: true,
    );
  }

  /// Deletes every photo stored under the signed-in user's folder.
  /// Used when the user deletes their account.
  FutureEither<int> deleteAllUserFiles() async {
    return runTask(
      () async {
        final response = await _dio.delete<Map<String, dynamic>>(
          '$_workerUrl/users/me',
          options: Options(headers: await _authHeaders()),
        );
        return (response.data?['deleted'] as num?)?.toInt() ?? 0;
      },
      operation: 'r2.deleteAllUserFiles',
      category: LogCategory.backend,
      requiresNetwork: true,
    );
  }

  // ---------------------------------------------------------------------------
  // Worker calls
  // ---------------------------------------------------------------------------

  Future<R2UploadResult> _performUpload({
    required String key,
    required Uint8List bytes,
    required String contentType,
  }) async {
    final response = await _dio.put<void>(
      _objectUrl(key),
      data: Stream.fromIterable([bytes]),
      options: Options(
        headers: {
          ...await _authHeaders(),
          'Content-Type': contentType,
          'Content-Length': bytes.length.toString(),
        },
      ),
    );

    if (response.statusCode != 200 && response.statusCode != 201) {
      throw ServerFailure('Photo upload failed with status ${response.statusCode}');
    }

    return R2UploadResult(
      publicUrl: '$_publicBaseUrl/$key',
      storageKey: key,
      bytesLength: bytes.length,
      contentType: contentType,
    );
  }

  Future<bool> _performDelete({required String key}) async {
    final response = await _dio.delete<void>(
      _objectUrl(key),
      options: Options(headers: await _authHeaders()),
    );
    return response.statusCode == 200 || response.statusCode == 204;
  }

  String _resolveExtension(String path) {
    final dotIdx = path.lastIndexOf('.');
    if (dotIdx != -1 && dotIdx < path.length - 1) {
      return path.substring(dotIdx + 1).toLowerCase();
    }
    return 'jpg';
  }

  String _resolveContentType(String extension) {
    switch (extension.toLowerCase()) {
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'gif':
        return 'image/gif';
      case 'heic':
        return 'image/heic';
      case 'jpg':
      case 'jpeg':
      default:
        return 'image/jpeg';
    }
  }
}

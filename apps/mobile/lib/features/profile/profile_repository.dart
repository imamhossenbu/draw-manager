import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/errors.dart';
import '../session/session_controller.dart';

/// The raw Storage and RPC calls behind [ProfileRepository]; faked in tests.
abstract class ProfileRemote {
  /// The signed-in user's id, or null.
  String? get uid;

  /// Uploads a new object (never overwrites) at [path] in the `avatars` bucket.
  Future<void> upload(String path, Uint8List bytes);

  /// The public URL of [path] in the `avatars` bucket.
  String publicUrl(String path);

  Future<void> remove(String path);

  /// `update_my_profile(p_full_name, p_avatar_url)`.
  Future<void> updateProfile(String fullName, String? avatarUrl);
}

class SupabaseProfileRemote implements ProfileRemote {
  SupabaseProfileRemote(this._c);
  final SupabaseClient _c;

  static const bucket = 'avatars';

  @override
  String? get uid => _c.auth.currentUser?.id;

  @override
  Future<void> upload(String path, Uint8List bytes) => _c.storage
      .from(bucket)
      .uploadBinary(path, bytes, fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: false));

  @override
  String publicUrl(String path) => _c.storage.from(bucket).getPublicUrl(path);

  @override
  Future<void> remove(String path) => _c.storage.from(bucket).remove([path]);

  @override
  Future<void> updateProfile(String fullName, String? avatarUrl) =>
      _c.rpc('update_my_profile', params: {'p_full_name': fullName, 'p_avatar_url': avatarUrl});
}

/// Name and photo changes. Every change reloads the session's profile, so the new name and
/// photo show everywhere at once.
class ProfileRepository {
  ProfileRepository(this._remote, {Future<void> Function()? reloadProfile, DateTime Function()? clock})
      : _reload = reloadProfile,
        _clock = clock ?? DateTime.now;

  final ProfileRemote _remote;
  final Future<void> Function()? _reload;
  final DateTime Function() _clock;

  static const maxName = 60;

  /// The object path inside our bucket for [url], or null when it is not one of the signed-in
  /// user's own objects (an outside URL is never deleted).
  String? ownObjectPath(String? url) {
    final uid = _remote.uid;
    if (url == null || uid == null) return null;
    final prefix = _remote.publicUrl('');
    if (!url.startsWith(prefix)) return null;
    final path = Uri.decodeComponent(url.substring(prefix.length).split(RegExp(r'[?#]')).first);
    return path.startsWith('$uid/') && !path.contains('..') ? path : null;
  }

  Future<void> _deleteQuietly(String? url) async {
    final path = ownObjectPath(url);
    if (path == null) return;
    try {
      await _remote.remove(path);
    } catch (e) {
      debugPrint('old avatar not removed: $e'); // best effort: a stray file is harmless
    }
  }

  /// Saves a new name, keeping the current photo.
  Future<void> saveName(String name, {String? avatarUrl}) async {
    await _remote.updateProfile(name.trim(), avatarUrl);
    await _reload?.call();
  }

  /// Uploads [bytes] as a new photo, points the profile at it, then removes [previousUrl].
  /// Returns the new public URL.
  Future<String> uploadPhoto(Uint8List bytes, {required String fullName, String? previousUrl}) async {
    final uid = _remote.uid ?? (throw const AppException('NOT_AUTH'));
    final path = '$uid/${_clock().millisecondsSinceEpoch}.jpg';
    await _remote.upload(path, bytes);
    final url = _remote.publicUrl(path);
    try {
      await _remote.updateProfile(fullName, url);
    } catch (_) {
      await _deleteQuietly(url); // the profile still points at the old photo
      rethrow;
    }
    if (previousUrl != url) await _deleteQuietly(previousUrl);
    await _reload?.call();
    return url;
  }

  /// Clears the photo, then removes the old object.
  Future<void> removePhoto({required String fullName, String? currentUrl}) async {
    await _remote.updateProfile(fullName, null);
    await _deleteQuietly(currentUrl);
    await _reload?.call();
  }
}

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  final s = ref.watch(sessionProvider);
  return ProfileRepository(SupabaseProfileRemote(s.client), reloadProfile: s.reloadProfile);
});

enum PhotoSource { gallery, camera }

/// Picks one photo, already scaled down (512px, quality 80). Null when the user backs out.
typedef PhotoPicker = Future<Uint8List?> Function(PhotoSource source);

Future<Uint8List?> pickWithImagePicker(PhotoSource source) async {
  final file = await ImagePicker().pickImage(
    source: source == PhotoSource.camera ? ImageSource.camera : ImageSource.gallery,
    maxWidth: 512,
    maxHeight: 512,
    imageQuality: 80,
  );
  return file?.readAsBytes();
}

/// Overridden in tests.
final photoPickerProvider = Provider<PhotoPicker>((_) => pickWithImagePicker);

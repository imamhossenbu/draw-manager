import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors.dart';
import '../../core/fmt.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../session/session_controller.dart';
import 'profile_repository.dart';

/// Null when [value] is a valid full name, else the message key's text.
String? validateFullName(String? value) {
  final v = (value ?? '').trim();
  if (v.isEmpty) return 'profile.nameRequired'.tr();
  if (v.characters.length > ProfileRepository.maxName) return 'profile.nameTooLong'.tr();
  return null;
}

enum _PhotoAction { gallery, camera, remove }

/// The signed-in user's own profile: photo, full name, and the phone (read-only for now).
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: ref.read(myProfileProvider)?.fullName ?? '');

  /// A just-picked photo, shown while it uploads (and after, so the swap to the URL is seamless).
  Uint8List? _preview;
  bool _uploading = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  bool _changed(MyProfile? p) => p != null && _name.text.trim() != p.fullName;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final p = ref.read(myProfileProvider);
    await ref.read(profileRepositoryProvider).saveName(_name.text, avatarUrl: p?.avatarUrl);
    if (!mounted) return;
    _name.text = _name.text.trim();
    showOk(context, 'profile.saved'.tr());
  }

  Future<void> _photoMenu() async {
    if (_uploading) return;
    HapticFeedback.selectionClick();
    final p = ref.read(myProfileProvider);
    final hasPhoto = _preview != null || (p?.avatarUrl ?? '').isNotEmpty;
    final action = await showAppSheet<_PhotoAction>(context, builder: (ctx) => _PhotoSheet(hasPhoto: hasPhoto));
    if (action == null || !mounted) return;
    if (action == _PhotoAction.remove) {
      await _remove();
    } else {
      await _pickAndUpload(action == _PhotoAction.camera ? PhotoSource.camera : PhotoSource.gallery);
    }
  }

  Future<void> _pickAndUpload(PhotoSource source) async {
    Uint8List? bytes;
    try {
      bytes = await ref.read(photoPickerProvider)(source);
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
      return;
    }
    if (bytes == null || !mounted) return;
    final p = ref.read(myProfileProvider);
    final old = _preview;
    setState(() {
      _preview = bytes;
      _uploading = true;
    });
    try {
      await ref
          .read(profileRepositoryProvider)
          .uploadPhoto(bytes, fullName: p?.fullName ?? _name.text.trim(), previousUrl: p?.avatarUrl);
      if (mounted) showOk(context, 'profile.photoSaved'.tr());
    } catch (e) {
      if (mounted) {
        setState(() => _preview = old);
        showError(context, friendlyError(e));
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _remove() async {
    final p = ref.read(myProfileProvider);
    setState(() => _uploading = true);
    try {
      await ref
          .read(profileRepositoryProvider)
          .removePhoto(fullName: p?.fullName ?? _name.text.trim(), currentUrl: p?.avatarUrl);
      if (mounted) {
        setState(() => _preview = null);
        showOk(context, 'profile.photoRemoved'.tr());
      }
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(myProfileProvider);
    final palette = context.palette;
    final bangla = EasyLocalization.of(context)?.locale.languageCode != 'en';
    final phone = p?.phone ?? '';

    return Scaffold(
      appBar: AppTopBar(title: 'profile.title'.tr()),
      body: SafeArea(
        child: StaggerGroup(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: staggered([
              Center(
                child: _AvatarButton(
                  name: p?.fullName ?? _name.text,
                  url: p?.avatarUrl,
                  preview: _preview,
                  busy: _uploading,
                  onTap: _photoMenu,
                ),
              ),
              const SizedBox(height: 28),
              Form(
                key: _form,
                child: AppField(
                  key: const ValueKey('profile-name'),
                  controller: _name,
                  label: 'profile.name'.tr(),
                  hint: 'profile.nameHint'.tr(),
                  validator: validateFullName,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.name],
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(height: 18),
              FieldLabel('profile.phone'.tr()),
              const SizedBox(height: 7),
              InsetBox(
                key: const ValueKey('profile-phone'),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                child: Row(children: [
                  Expanded(
                    child: Text(phone.isEmpty ? '–' : displayPhone(phone, bangla: bangla),
                        style: TextStyle(fontSize: 16, color: palette.muted)),
                  ),
                  Icon(Icons.lock_outline_rounded, size: 18, color: palette.muted),
                ]),
              ),
              const SizedBox(height: 8),
              Text('profile.phoneNote'.tr(), style: TextStyle(fontSize: 13, color: palette.muted, height: 1.5)),
              const SizedBox(height: 28),
              AppButton(
                key: const ValueKey('profile-save'),
                label: 'common.save'.tr(),
                onPressed: _changed(p) && !_uploading ? _save : null,
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The large photo with a camera badge; a loader covers it while a photo uploads.
class _AvatarButton extends StatelessWidget {
  const _AvatarButton({required this.name, this.url, this.preview, required this.busy, required this.onTap});
  final String name;
  final String? url;
  final Uint8List? preview;
  final bool busy;
  final VoidCallback onTap;

  static const size = 112.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      label: 'profile.changePhoto'.tr(),
      excludeSemantics: true,
      child: PressScale(
        builder: (_, pressed) => GestureDetector(
          key: const ValueKey('profile-avatar'),
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          onTapDown: (_) => pressed(true),
          onTapUp: (_) => pressed(false),
          onTapCancel: () => pressed(false),
          child: SizedBox.square(
            dimension: size + 8,
            child: Stack(children: [
              Positioned(
                left: 4,
                top: 4,
                child: UserAvatar(
                  url: url,
                  name: name,
                  size: size,
                  image: preview == null ? null : MemoryImage(preview!),
                ),
              ),
              Positioned(
                left: 4,
                top: 4,
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: busy ? 1 : 0,
                    duration: Motion.of(context).fast,
                    curve: MotionTokens.enter,
                    child: Container(
                      key: const ValueKey('profile-uploading'),
                      width: size,
                      height: size,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: p.barrier),
                      child: busy ? AppLoader(size: 34, color: p.onPrimary) : null,
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 2,
                bottom: 2,
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: p.primary,
                    border: Border.all(color: p.bg, width: 3),
                  ),
                  child: Icon(Icons.photo_camera_rounded, size: 17, color: p.onPrimary),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Gallery / camera / remove photo.
class _PhotoSheet extends StatelessWidget {
  const _PhotoSheet({required this.hasPhoto});
  final bool hasPhoto;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget row(_PhotoAction a, IconData icon, String label, {bool danger = false}) => Pressable(
          key: ValueKey('photo-${a.name}'),
          radius: 14,
          onTap: () {
            HapticFeedback.selectionClick();
            Navigator.of(context).pop(a);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
            child: Row(children: [
              Icon(icon, size: 22, color: danger ? p.danger : p.primary),
              const SizedBox(width: 14),
              Expanded(
                child: Text(label,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: danger ? p.danger : p.text)),
              ),
            ]),
          ),
        );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6, left: 4),
          child: Text('profile.photoTitle'.tr(), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        ),
        row(_PhotoAction.gallery, Icons.photo_library_outlined, 'profile.gallery'.tr()),
        row(_PhotoAction.camera, Icons.photo_camera_outlined, 'profile.camera'.tr()),
        if (hasPhoto) row(_PhotoAction.remove, Icons.delete_outline_rounded, 'profile.removePhoto'.tr(), danger: true),
      ]),
    );
  }
}

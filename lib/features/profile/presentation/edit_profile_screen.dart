import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/utils/validators.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/picker_field.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/presentation/error_banner.dart';
import '../../lookups/lookup_item.dart';
import '../data/profile_repository.dart';

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _session;
  String? _level;
  XFile? _photo;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final p = ref.read(profileProvider).valueOrNull;
    _name = TextEditingController(text: p?.fullName ?? '');
    _phone = TextEditingController(text: p?.phone ?? '');
    _session = TextEditingController(text: p?.academicSession ?? '');
    _level = p?.currentLevel.toString();
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _session.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repo = ref.read(profileRepositoryProvider);
      final avatarPath = _photo == null ? null : await repo.uploadAvatar(_photo!.path);
      await repo.updateMine(
            fullName: _name.text,
            phone: _phone.text,
            level: int.parse(_level!),
            session: _session.text,
            avatarPath: avatarPath,
          );
      ref.invalidate(profileProvider);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Profile updated')));
        context.pop();
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Edit profile')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Form(
            key: _formKey,
            child: Column(
              children: [
                Center(
                  child: Column(children: [
                    _photo != null
                        ? ClipOval(
                            child: Image.file(File(_photo!.path),
                                width: 96, height: 96, fit: BoxFit.cover, cacheWidth: 300),
                          )
                        : UserAvatar(
                            name: _name.text,
                            path: ref.read(profileProvider).valueOrNull?.avatarUrl,
                            radius: 48,
                          ),
                    TextButton.icon(
                      onPressed: _saving
                          ? null
                          : () async {
                              final f = await ImagePicker().pickImage(
                                  source: ImageSource.gallery, maxWidth: 512, imageQuality: 70);
                              if (f != null) setState(() => _photo = f);
                            },
                      icon: const Icon(Icons.add_a_photo_outlined),
                      label: const Text('Change photo'),
                    ),
                  ]),
                ),
                const SizedBox(height: 10),
                AppTextField(
                  controller: _name,
                  label: 'Full name',
                  icon: Icons.person_outline_rounded,
                  textCapitalization: TextCapitalization.words,
                  validator: Validators.fullName,
                ),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _phone,
                  label: 'Phone number',
                  icon: Icons.phone_outlined,
                  keyboardType: TextInputType.phone,
                  validator: Validators.phone,
                ),
                const SizedBox(height: 14),
                PickerField(
                  label: 'Current level',
                  icon: Icons.school_outlined,
                  options: AcademicLevels.items,
                  initialId: _level,
                  validator: (v) => v == null ? 'Select your level' : null,
                  onChanged: (id) => _level = id,
                ),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _session,
                  label: 'Academic session',
                  icon: Icons.event_outlined,
                  hint: 'Format: 2025/2026',
                  textInputAction: TextInputAction.done,
                  validator: Validators.session,
                ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  ErrorBanner(message: _error!),
                ],
                const SizedBox(height: 24),
                PrimaryButton(
                  label: 'Save changes',
                  loading: _saving,
                  onPressed: _save,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

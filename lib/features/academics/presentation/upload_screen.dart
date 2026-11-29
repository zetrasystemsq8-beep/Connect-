import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/picker_field.dart';
import '../../auth/presentation/error_banner.dart';
import '../../lookups/lookup_item.dart';
import '../../profile/data/profile_repository.dart';
import '../data/academics_repository.dart';

const _maxBytes = 10 * 1024 * 1024;

const _mimeByExt = {
  'pdf': 'application/pdf',
  'doc': 'application/msword',
  'docx':
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'ppt': 'application/vnd.ms-powerpoint',
  'pptx':
      'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
};

class UploadScreen extends ConsumerStatefulWidget {
  const UploadScreen({super.key, this.initialKind});

  final String? initialKind;

  @override
  ConsumerState<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends ConsumerState<UploadScreen> {
  static const _kindOptions = [
    LookupItem(id: 'past_question', name: 'Past question'),
    LookupItem(id: 'study_material', name: 'Study material'),
  ];
  static const _semesterOptions = [
    LookupItem(id: 'first', name: 'First semester'),
    LookupItem(id: 'second', name: 'Second semester'),
  ];

  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _code = TextEditingController();
  final _year = TextEditingController();
  late final TextEditingController _department;
  String? _kind;
  String? _level;
  String? _semester;
  PlatformFile? _file;
  bool _uploading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _kind = widget.initialKind;
    _department = TextEditingController(
      text: ref.read(profileProvider).valueOrNull?.departmentName ?? '',
    );
  }

  @override
  void dispose() {
    _title.dispose();
    _code.dispose();
    _year.dispose();
    _department.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: _mimeByExt.keys.toList(),
      withData: false,
    );
    if (res == null || res.files.isEmpty) return;
    final f = res.files.single;
    if (f.size > _maxBytes) {
      setState(() => _error = 'That file is larger than 10 MB. Please choose a smaller one.');
      return;
    }
    setState(() {
      _file = f;
      _error = null;
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final f = _file;
    if (f == null || f.path == null) {
      setState(() => _error = 'Choose a file to upload.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      final ext = (f.extension ?? '').toLowerCase();
      await ref.read(academicsRepositoryProvider).uploadMaterial(
            kind: _kind!,
            title: _title.text,
            courseCode: _code.text,
            localPath: f.path!,
            fileName: f.name,
            fileSize: f.size,
            mimeType: _mimeByExt[ext] ?? 'application/octet-stream',
            level: _level == null ? null : int.parse(_level!),
            semester: _semester,
            examYear: _kind == 'past_question' && _year.text.trim().isNotEmpty
                ? int.parse(_year.text.trim())
                : null,
            department: _department.text,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Uploaded. It will appear once a moderator approves it.'),
        ),
      );
      context.pop();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Upload a resource')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Form(
            key: _formKey,
            child: Column(
              children: [
                PickerField(
                  label: 'Type',
                  icon: Icons.category_outlined,
                  options: _kindOptions,
                  initialId: _kind,
                  validator: (v) => v == null ? 'Select the type' : null,
                  onChanged: (id) => setState(() => _kind = id),
                ),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _title,
                  label: 'Title',
                  icon: Icons.title_rounded,
                  textCapitalization: TextCapitalization.sentences,
                  validator: (v) {
                    final e = Validators.required(v, 'Title');
                    if (e != null) return e;
                    return v!.trim().length < 3 ? 'Title is too short' : null;
                  },
                ),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _code,
                  label: 'Course code',
                  icon: Icons.tag_rounded,
                  textCapitalization: TextCapitalization.characters,
                  validator: (v) => Validators.required(v, 'Course code'),
                ),
                const SizedBox(height: 14),
                PickerField(
                  label: 'Level (optional)',
                  icon: Icons.school_outlined,
                  options: AcademicLevels.items,
                  initialId: _level,
                  onChanged: (id) => _level = id,
                ),
                const SizedBox(height: 14),
                PickerField(
                  label: 'Semester (optional)',
                  icon: Icons.event_note_outlined,
                  options: _semesterOptions,
                  initialId: _semester,
                  onChanged: (id) => _semester = id,
                ),
                if (_kind == 'past_question') ...[
                  const SizedBox(height: 14),
                  AppTextField(
                    controller: _year,
                    label: 'Examination year (optional)',
                    hint: 'Example: 2024',
                    icon: Icons.calendar_today_outlined,
                    keyboardType: TextInputType.number,
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return null;
                      final y = int.tryParse(v.trim());
                      return (y == null || y < 1990 || y > 2100)
                          ? 'Enter a valid year'
                          : null;
                    },
                  ),
                ],
                const SizedBox(height: 14),
                AppTextField(
                  controller: _department,
                  label: 'Department (optional)',
                  icon: Icons.apartment_outlined,
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 18),
                OutlinedButton.icon(
                  onPressed: _uploading ? null : _pickFile,
                  icon: const Icon(Icons.attach_file_rounded),
                  label: Text(
                    _file == null
                        ? 'Choose file (PDF, Word, PowerPoint, image, max 10 MB)'
                        : '${_file!.name} (${(_file!.size / 1024).round()} KB)',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primaryDark,
                    minimumSize: const Size.fromHeight(52),
                    side: const BorderSide(color: AppColors.primary),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Only upload material you are allowed to share. Moderators review every upload before it is visible to others.',
                  style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  ErrorBanner(message: _error!),
                ],
                const SizedBox(height: 22),
                PrimaryButton(
                  label: 'Upload',
                  loading: _uploading,
                  onPressed: _submit,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

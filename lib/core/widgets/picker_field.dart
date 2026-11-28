import 'package:flutter/material.dart';

import '../../features/lookups/lookup_item.dart';
import '../theme/app_colors.dart';

/// A phone-friendly dropdown: tap to open a bottom sheet list.
class PickerField extends StatelessWidget {
  const PickerField({
    super.key,
    required this.label,
    required this.options,
    this.onChanged,
    this.initialId,
    this.validator,
    this.icon,
    this.enabled = true,
    this.helper,
  });

  final String label;
  final List<LookupItem> options;
  final String? initialId;
  final ValueChanged<String>? onChanged;
  final String? Function(String?)? validator;
  final IconData? icon;
  final bool enabled;
  final String? helper;

  @override
  Widget build(BuildContext context) {
    return FormField<String>(
      initialValue: initialId,
      validator: validator,
      enabled: enabled,
      builder: (state) {
        final selected = options.where((o) => o.id == state.value).firstOrNull;
        return InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: enabled
              ? () async {
                  final picked = await _showSheet(context, state.value);
                  if (picked != null) {
                    state.didChange(picked);
                    onChanged?.call(picked);
                  }
                }
              : null,
          child: InputDecorator(
            isEmpty: selected == null,
            decoration: InputDecoration(
              labelText: label,
              helperText: helper,
              errorText: state.errorText,
              enabled: enabled,
              prefixIcon: icon == null
                  ? null
                  : Icon(icon, size: 20, color: AppColors.textSecondary),
              suffixIcon: const Icon(
                Icons.keyboard_arrow_down_rounded,
                color: AppColors.textSecondary,
              ),
            ),
            child: Text(
              selected?.name ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        );
      },
    );
  }

  Future<String?> _showSheet(BuildContext context, String? selectedId) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.7,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: options.length,
                  itemBuilder: (_, i) {
                    final o = options[i];
                    return ListTile(
                      title: Text(o.name),
                      trailing: o.id == selectedId
                          ? const Icon(Icons.check_circle,
                              color: AppColors.primary)
                          : null,
                      onTap: () => Navigator.of(ctx).pop(o.id),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

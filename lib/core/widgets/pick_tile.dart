import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Looks like a text field but opens a date/time picker when tapped.
class PickTile extends StatelessWidget {
  const PickTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String? value;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: InputDecorator(
        isEmpty: value == null,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon, size: 20, color: AppColors.textSecondary),
        ),
        child: Text(value ?? ''),
      ),
    );
  }
}

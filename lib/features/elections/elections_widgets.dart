import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import 'elections_repository.dart';

class StatusChip extends StatelessWidget {
  const StatusChip(this.label, {super.key, this.color = AppColors.primaryDark, this.background = AppColors.surfaceGreen});

  final String label;
  final Color color;
  final Color background;

  factory StatusChip.forStatus(String status, String label) {
    switch (status) {
      case 'voting':
        return StatusChip(label, color: Colors.white, background: AppColors.primary);
      case 'closed':
        return StatusChip(label, color: const Color(0xFF93370D), background: const Color(0xFFFEF0C7));
      case 'cancelled':
        return StatusChip(label, color: AppColors.error, background: const Color(0xFFFEF3F2));
      default:
        return StatusChip(label);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(20)),
      child: Text(label,
          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: color)),
    );
  }
}

class CandidateAvatar extends ConsumerWidget {
  const CandidateAvatar({super.key, required this.path, required this.name, this.radius = 26});

  final String? path;
  final String name;
  final double radius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final initial = name.isEmpty ? '?' : name[0].toUpperCase();
    if (path == null) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: AppColors.surfaceGreen,
        child: Text(initial,
            style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primaryDark)),
      );
    }
    final url = ref.read(electionsRepositoryProvider).photoUrl(path!);
    return ClipOval(
      child: Image.network(
        url,
        width: radius * 2,
        height: radius * 2,
        fit: BoxFit.cover,
        cacheWidth: (radius * 6).round(),
        errorBuilder: (_, __, ___) => CircleAvatar(
          radius: radius,
          backgroundColor: AppColors.surfaceGreen,
          child: Text(initial,
              style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primaryDark)),
        ),
      ),
    );
  }
}

class InfoBanner extends StatelessWidget {
  const InfoBanner(this.text, {super.key, this.icon = Icons.info_outline_rounded, this.warn = false});

  final String text;
  final IconData icon;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: warn ? const Color(0xFFFEF0C7) : AppColors.surfaceGreen,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: warn ? const Color(0xFF93370D) : AppColors.primaryDark),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style: TextStyle(
                    fontSize: 13.5,
                    height: 1.4,
                    color: warn ? const Color(0xFF93370D) : AppColors.primaryDark)),
          ),
        ],
      ),
    );
  }
}

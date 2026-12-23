import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/supabase_providers.dart';
import '../theme/app_colors.dart';

const avatarsBucket = 'connect-avatars';

class UserAvatar extends ConsumerWidget {
  const UserAvatar({super.key, required this.name, this.path, this.radius = 24});

  final String name;
  final String? path;
  final double radius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final initial = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
    final fallback = Container(
      width: radius * 2,
      height: radius * 2,
      alignment: Alignment.center,
      decoration: const BoxDecoration(shape: BoxShape.circle, gradient: AppColors.heroGradient),
      child: Text(initial,
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: radius * 0.85)),
    );
    if (path == null || path!.isEmpty) return fallback;
    final url = ref.read(supabaseClientProvider).storage.from(avatarsBucket).getPublicUrl(path!);
    return ClipOval(
      child: Image.network(
        url,
        width: radius * 2,
        height: radius * 2,
        fit: BoxFit.cover,
        cacheWidth: (radius * 6).round(),
        errorBuilder: (_, __, ___) => fallback,
      ),
    );
  }
}

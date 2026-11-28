import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

class ConnectLogo extends StatelessWidget {
  const ConnectLogo({
    super.key,
    this.light = false,
    this.size = 36,
    this.showWordmark = true,
  });

  final bool light;
  final double size;
  final bool showWordmark;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: light ? Colors.white : AppColors.primary,
            borderRadius: BorderRadius.circular(size * 0.3),
          ),
          child: Text(
            'C',
            style: TextStyle(
              color: light ? AppColors.primary : Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: size * 0.6,
            ),
          ),
        ),
        if (showWordmark) ...[
          const SizedBox(width: 10),
          Text(
            'CONNECT',
            style: TextStyle(
              color: light ? Colors.white : AppColors.primaryDark,
              fontWeight: FontWeight.w800,
              fontSize: size * 0.5,
              letterSpacing: 1.2,
            ),
          ),
        ],
      ],
    );
  }
}

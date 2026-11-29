import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

class ConnectLogo extends StatelessWidget {
  const ConnectLogo({
    super.key,
    this.light = false,
    this.size = 36,
    this.showWordmark = true,
    this.tagline,
  });

  final bool light;
  final double size;
  final bool showWordmark;
  final String? tagline;

  @override
  Widget build(BuildContext context) {
    final textColor = light ? Colors.white : AppColors.primaryDark;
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
              fontSize: size * 0.62,
            ),
          ),
        ),
        if (showWordmark) ...[
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'CONNECT',
                  style: TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.w800,
                    fontSize: size * 0.52,
                    letterSpacing: 1.1,
                    height: 1.1,
                  ),
                ),
                if (tagline != null)
                  Text(
                    tagline!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: textColor,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

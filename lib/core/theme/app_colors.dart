import 'package:flutter/material.dart';

class AppColors {
  static const primary = Color(0xFF008751);
  static const primaryDark = Color(0xFF00623B);
  static const primaryLight = Color(0xFF14A468);
  static const white = Color(0xFFFFFFFF);
  static const background = Color(0xFFF5F8F6);
  static const textSecondary = Color(0xFF667085);
  static const textTertiary = Color(0xFF98A2B3);
  static const surfaceGreen = Color(0xFFE8F5EE);
  static const surfaceAlt = Color(0xFFF0F4F2);
  static const textPrimary = Color(0xFF101828);
  static const border = Color(0xFFE4E7EC);
  static const error = Color(0xFFD92D20);
  static const success = Color(0xFF12B76A);
  static const warning = Color(0xFFF79009);
  static const info = Color(0xFF2E90FA);
  static const accent = Color(0xFFFFC83D);
  static const shadow = Color(0x14101828);
  static const onDarkSoft = Color(0x29FFFFFF);
  static const primaryDisabled = Color(0x99008751);

  static const buttonGradient = LinearGradient(
    colors: [Color(0xFF0A9A5E), Color(0xFF00753F)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );
  static const heroGradient = LinearGradient(
    colors: [Color(0xFF00A862), Color(0xFF00623B)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

class AppRadius {
  static const double field = 16;
  static const double button = 16;
  static const double card = 20;
  static const double sheet = 28;
  static const double pill = 100;
}

class AppShadows {
  static const soft = [
    BoxShadow(color: Color(0x0F101828), blurRadius: 18, offset: Offset(0, 6)),
    BoxShadow(color: Color(0x08101828), blurRadius: 3, offset: Offset(0, 1)),
  ];
  static const lifted = [
    BoxShadow(color: Color(0x1A101828), blurRadius: 28, offset: Offset(0, 12)),
  ];
}

import 'package:flutter/material.dart';

/// All colors used in the app, in one place — for the light and the dark theme.
/// Palette "Forest & Lime": fresh green #40916C for actions, deep forest #1B4332 for text and headers,
/// soft green #E3F4EA tints on a light #F4F8F5 background — font Poppins.
///
/// [dark] is switched by ThemeController (Settings → Appearance); every screen then rebuilds.
class AppColors {
  AppColors._();

  static bool dark = false;
  static Color _c(int light, int night) => Color(dark ? night : light);

  // The four brand colours.
  static Color get mint => _c(0xFFE3F4EA, 0xFF1E3A2D); // soft green tint
  static Color get softGreen => _c(0xFFB7E4C7, 0xFF95D5B2);
  static Color get green => _c(0xFF40916C, 0xFF52B788); // fresh green (main action colour)
  /// Text / title colour (deep forest on light, soft mint on dark).
  static Color get deep => _c(0xFF1B4332, 0xFFD8F3DC);

  /// Dark brand surface for headers, hero cards and dark buttons — dark in both themes.
  static Color get header => _c(0xFF1B4332, 0xFF1F4D3A);

  static Color get primary => deep; // titles, dark text
  static Color get primaryDeep => _c(0xFF0F2A1F, 0xFF0F2A1F); // header gradient end
  static Color get accent => green; // actions, highlights
  static Color get background => _c(0xFFF4F8F5, 0xFF0E1512);
  static Color get card => _c(0xFFFFFFFF, 0xFF18221D);
  static Color get text => _c(0xFF1C2B24, 0xFFE3EDE7);
  static Color get textMuted => _c(0xFF64748B, 0xFF9AA9A1);
  static Color get border => _c(0xFFDDE8E1, 0xFF2A3A32);
  static Color get warning => _c(0xFFF59E0B, 0xFFFBBF24);
  static Color get critical => _c(0xFFDC2626, 0xFFF87171);
  static Color get success => _c(0xFF059669, 0xFF34D399); // stays green: "good / normal"

  // Light tints used behind icons and banners (deep translucent tints in the dark theme).
  static Color get accentTint => mint;
  static Color get primaryTint => _c(0xFFE8F0EB, 0xFF1C2A23);
  static Color get warningTint => _c(0xFFFEF3C7, 0xFF3A2E12);
  static Color get criticalTint => _c(0xFFFEE2E2, 0xFF3B1A1A);

  // One gentle colour per health module (strong, tint).
  static Color get diagnosis => green;
  static Color get diagnosisTint => mint;
  static Color get mind => _c(0xFF7C6BD9, 0xFFA99BF0);
  static Color get mindTint => _c(0xFFEFECFB, 0xFF26223D);
  static Color get medicine => _c(0xFFE29A2D, 0xFFF0B45A);
  static Color get medicineTint => _c(0xFFFCF1DF, 0xFF3A2C16);
  static Color get records => _c(0xFF2563EB, 0xFF7AA7FF);
  static Color get recordsTint => _c(0xFFE8F0FE, 0xFF1A2540);

  /// Soft shadow tinted with the deep brand colour, so cards feel lifted, not dirty.
  static List<BoxShadow> get softShadow => dark
      ? const [BoxShadow(color: Color(0x33000000), blurRadius: 16, offset: Offset(0, 6))]
      : const [
          BoxShadow(color: Color(0x141B4332), blurRadius: 24, offset: Offset(0, 8)),
          BoxShadow(color: Color(0x0A1B4332), blurRadius: 4, offset: Offset(0, 1)),
        ];
}

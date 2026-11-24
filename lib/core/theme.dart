import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

enum ChatThemePreset {
  whatsAppDark,
  neonCyberpunk,
  sunsetCoral,
  deepOcean,
  forest,
  graphite,
  roseQuartz,
  lavender,
}

class ChatThemeColors {
  final Color background;
  final Color surface;
  final Color surfaceVariant;
  final Color primary;
  final Color sentBubble;
  final Color receivedBubble;
  final Color onSurface;
  final Color subtitle;
  final Color outline;
  final Color divider;
  final String name;
  final Color lightBackground;
  final Color lightSurface;
  final Color lightSurfaceVariant;
  final Color lightSurfaceContainer;
  final Color lightPrimary;
  final Color lightSentBubble;
  final Color lightReceivedBubble;

  const ChatThemeColors({
    required this.background,
    required this.surface,
    required this.surfaceVariant,
    required this.primary,
    required this.sentBubble,
    required this.receivedBubble,
    this.onSurface = const Color(0xFFF0EFEB),
    this.subtitle = const Color(0xFFB0AEA8),
    this.outline = const Color(0xFF2A2A2C),
    this.divider = const Color(0xFF222224),
    required this.name,
    required this.lightBackground,
    required this.lightSurface,
    required this.lightSurfaceVariant,
    required this.lightSurfaceContainer,
    required this.lightPrimary,
    required this.lightSentBubble,
    required this.lightReceivedBubble,
  });

  static const Map<ChatThemePreset, ChatThemeColors> presets = {
    ChatThemePreset.whatsAppDark: ChatThemeColors(
      name: 'Lamma',
      background: Color(0xFF15171C),
      surface: Color(0xFF20222A),
      surfaceVariant: Color(0xFF2D303A),
      primary: Color(0xFF7C86B2),
      sentBubble: Color(0xFF363D58),
      receivedBubble: Color(0xFF272A32),
      lightBackground: Color(0xFFF5F1E9),
      lightSurface: Color(0xFFFFFEFB),
      lightSurfaceVariant: Color(0xFFECE8E0),
      lightSurfaceContainer: Color(0xFFF8F6F1),
      lightPrimary: Color(0xFF7C86B2),
      lightSentBubble: Color(0xFFE4E7F2),
      lightReceivedBubble: Color(0xFFFFFEFC),
    ),
    ChatThemePreset.neonCyberpunk: ChatThemeColors(
      name: 'Harbor',
      background: Color(0xFF12191B),
      surface: Color(0xFF1E2A2D),
      surfaceVariant: Color(0xFF2B3A3E),
      primary: Color(0xFF9BC4D1),
      sentBubble: Color(0xFF354F56),
      receivedBubble: Color(0xFF253236),
      lightBackground: Color(0xFFF1F5F3),
      lightSurface: Color(0xFFFDFEFC),
      lightSurfaceVariant: Color(0xFFE4EBE8),
      lightSurfaceContainer: Color(0xFFF7F9F7),
      lightPrimary: Color(0xFF658D96),
      lightSentBubble: Color(0xFFDCEAE7),
      lightReceivedBubble: Color(0xFFFDFEFC),
    ),
    ChatThemePreset.sunsetCoral: ChatThemeColors(
      name: 'Terracotta',
      background: Color(0xFF1A1411),
      surface: Color(0xFF261D18),
      surfaceVariant: Color(0xFF352720),
      primary: Color(0xFFE7AA7B),
      sentBubble: Color(0xFF543A2A),
      receivedBubble: Color(0xFF30241E),
      lightBackground: Color(0xFFF6F0EA),
      lightSurface: Color(0xFFFFFDFC),
      lightSurfaceVariant: Color(0xFFEDE3D9),
      lightSurfaceContainer: Color(0xFFFAF6F1),
      lightPrimary: Color(0xFFA97656),
      lightSentBubble: Color(0xFFF0E2D7),
      lightReceivedBubble: Color(0xFFFFFDFC),
    ),
    ChatThemePreset.deepOcean: ChatThemeColors(
      name: 'Tide',
      background: Color(0xFF10191D),
      surface: Color(0xFF19272C),
      surfaceVariant: Color(0xFF273A40),
      primary: Color(0xFF8EC7D0),
      sentBubble: Color(0xFF31505A),
      receivedBubble: Color(0xFF223238),
      lightBackground: Color(0xFFEEF4F5),
      lightSurface: Color(0xFFFCFEFF),
      lightSurfaceVariant: Color(0xFFE0EAED),
      lightSurfaceContainer: Color(0xFFF5F9FA),
      lightPrimary: Color(0xFF638F9B),
      lightSentBubble: Color(0xFFDCE9EC),
      lightReceivedBubble: Color(0xFFFCFEFF),
    ),
    ChatThemePreset.forest: ChatThemeColors(
      name: 'Sage',
      background: Color(0xFF121A13),
      surface: Color(0xFF202A21),
      surfaceVariant: Color(0xFF2D392E),
      primary: Color(0xFFB4D39C),
      sentBubble: Color(0xFF40543B),
      receivedBubble: Color(0xFF252F27),
      lightBackground: Color(0xFFF1F4EE),
      lightSurface: Color(0xFFFCFEFB),
      lightSurfaceVariant: Color(0xFFE4EAE0),
      lightSurfaceContainer: Color(0xFFF7F9F4),
      lightPrimary: Color(0xFF718C69),
      lightSentBubble: Color(0xFFE0E9DC),
      lightReceivedBubble: Color(0xFFFCFEFB),
    ),
    ChatThemePreset.graphite: ChatThemeColors(
      name: 'Graphite',
      background: Color(0xFF14161A),
      surface: Color(0xFF22252B),
      surfaceVariant: Color(0xFF30343C),
      primary: Color(0xFFD7BE92),
      sentBubble: Color(0xFF504531),
      receivedBubble: Color(0xFF292D33),
      lightBackground: Color(0xFFF2F1EE),
      lightSurface: Color(0xFFFDFCFA),
      lightSurfaceVariant: Color(0xFFE8E6E0),
      lightSurfaceContainer: Color(0xFFF8F7F3),
      lightPrimary: Color(0xFF8E7A54),
      lightSentBubble: Color(0xFFEAE5D8),
      lightReceivedBubble: Color(0xFFFDFCFA),
    ),
    ChatThemePreset.roseQuartz: ChatThemeColors(
      name: 'Rosewood',
      background: Color(0xFF1B1317),
      surface: Color(0xFF281D22),
      surfaceVariant: Color(0xFF39282F),
      primary: Color(0xFFDCA0B0),
      sentBubble: Color(0xFF51343F),
      receivedBubble: Color(0xFF30242A),
      lightBackground: Color(0xFFF7F0F2),
      lightSurface: Color(0xFFFFFCFD),
      lightSurfaceVariant: Color(0xFFEFE2E6),
      lightSurfaceContainer: Color(0xFFFAF6F7),
      lightPrimary: Color(0xFFA47481),
      lightSentBubble: Color(0xFFF0E1E6),
      lightReceivedBubble: Color(0xFFFFFCFD),
    ),
    ChatThemePreset.lavender: ChatThemeColors(
      name: 'Wens',
      background: Color(0xFF1B1913),
      surface: Color(0xFF29251A),
      surfaceVariant: Color(0xFF3A3425),
      primary: Color(0xFFB8B8DC),
      sentBubble: Color(0xFF414157),
      receivedBubble: Color(0xFF302D38),
      lightBackground: Color(0xFFF2F1F6),
      lightSurface: Color(0xFFFDFCFF),
      lightSurfaceVariant: Color(0xFFE7E5EF),
      lightSurfaceContainer: Color(0xFFF8F7FB),
      lightPrimary: Color(0xFF8585AE),
      lightSentBubble: Color(0xFFE5E4F0),
      lightReceivedBubble: Color(0xFFFDFCFF),
    ),
  };
}

class AppPalette extends ThemeExtension<AppPalette> {
  final Color background;
  final Color surface;
  final Color surfaceVariant;
  final Color surfaceContainer;
  final Color primary;
  final Color primaryContainer;
  final Color onPrimary;
  final Color onSurface;
  final Color onSurfaceVariant;
  final Color subtitle;
  final Color error;
  final Color onError;
  final Color outline;
  final Color divider;
  final Color sentBubble;
  final Color receivedBubble;
  final Color unreadBadge;
  final Color onlineDot;
  final Color shimmerBase;
  final Color shimmerHighlight;

  const AppPalette({
    required this.background,
    required this.surface,
    required this.surfaceVariant,
    required this.surfaceContainer,
    required this.primary,
    required this.primaryContainer,
    required this.onPrimary,
    required this.onSurface,
    required this.onSurfaceVariant,
    required this.subtitle,
    required this.error,
    required this.onError,
    required this.outline,
    required this.divider,
    required this.sentBubble,
    required this.receivedBubble,
    required this.unreadBadge,
    required this.onlineDot,
    required this.shimmerBase,
    required this.shimmerHighlight,
  });

  static AppPalette of(BuildContext context) =>
      Theme.of(context).extension<AppPalette>()!;

  factory AppPalette.forMode({
    required bool isDarkMode,
    required ChatThemeColors themeColors,
    required Color accent,
  }) {
    if (isDarkMode) {
      return AppPalette(
        background: themeColors.background,
        surface: themeColors.surface,
        surfaceVariant: themeColors.surfaceVariant,
        surfaceContainer: Color.lerp(
          themeColors.background,
          themeColors.surface,
          0.35,
        )!,
        primary: accent,
        primaryContainer: accent.withValues(alpha: 0.24),
        onPrimary: const Color(0xFF171821),
        onSurface: themeColors.onSurface,
        onSurfaceVariant: Color.lerp(
          themeColors.onSurface,
          themeColors.subtitle,
          0.35,
        )!,
        subtitle: themeColors.subtitle,
        error: const Color(0xFFE3A0A0),
        onError: const Color(0xFF251516),
        outline: themeColors.outline,
        divider: themeColors.divider,
        sentBubble: Color.alphaBlend(
          accent.withValues(alpha: 0.18),
          themeColors.sentBubble,
        ),
        receivedBubble: themeColors.receivedBubble,
        unreadBadge: accent,
        onlineDot: const Color(0xFF85B69A),
        shimmerBase: themeColors.surfaceVariant,
        shimmerHighlight: Color.lerp(
          themeColors.surfaceVariant,
          themeColors.onSurface,
          0.08,
        )!,
      );
    }

    return AppPalette(
      background: themeColors.lightBackground,
      surface: themeColors.lightSurface,
      surfaceVariant: themeColors.lightSurfaceVariant,
      surfaceContainer: themeColors.lightSurfaceContainer,
      primary: accent,
      primaryContainer: accent.withValues(alpha: 0.15),
      onPrimary: const Color(0xFF303247),
      onSurface: const Color(0xFF30313A),
      onSurfaceVariant: const Color(0xFF53545F),
      subtitle: const Color(0xFF686974),
      error: const Color(0xFFAD4F55),
      onError: const Color(0xFFFFFFFF),
      outline: const Color(0xFFD7D3CC),
      divider: const Color(0xFFE6E2DB),
      sentBubble: themeColors.lightSentBubble,
      receivedBubble: themeColors.lightReceivedBubble,
      unreadBadge: accent,
      onlineDot: const Color(0xFF477A5B),
      shimmerBase: themeColors.lightSurfaceVariant,
      shimmerHighlight: themeColors.lightSurfaceContainer,
    );
  }

  @override
  AppPalette copyWith({
    Color? background,
    Color? surface,
    Color? surfaceVariant,
    Color? surfaceContainer,
    Color? primary,
    Color? primaryContainer,
    Color? onPrimary,
    Color? onSurface,
    Color? onSurfaceVariant,
    Color? subtitle,
    Color? error,
    Color? onError,
    Color? outline,
    Color? divider,
    Color? sentBubble,
    Color? receivedBubble,
    Color? unreadBadge,
    Color? onlineDot,
    Color? shimmerBase,
    Color? shimmerHighlight,
  }) {
    return AppPalette(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceVariant: surfaceVariant ?? this.surfaceVariant,
      surfaceContainer: surfaceContainer ?? this.surfaceContainer,
      primary: primary ?? this.primary,
      primaryContainer: primaryContainer ?? this.primaryContainer,
      onPrimary: onPrimary ?? this.onPrimary,
      onSurface: onSurface ?? this.onSurface,
      onSurfaceVariant: onSurfaceVariant ?? this.onSurfaceVariant,
      subtitle: subtitle ?? this.subtitle,
      error: error ?? this.error,
      onError: onError ?? this.onError,
      outline: outline ?? this.outline,
      divider: divider ?? this.divider,
      sentBubble: sentBubble ?? this.sentBubble,
      receivedBubble: receivedBubble ?? this.receivedBubble,
      unreadBadge: unreadBadge ?? this.unreadBadge,
      onlineDot: onlineDot ?? this.onlineDot,
      shimmerBase: shimmerBase ?? this.shimmerBase,
      shimmerHighlight: shimmerHighlight ?? this.shimmerHighlight,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceVariant: Color.lerp(surfaceVariant, other.surfaceVariant, t)!,
      surfaceContainer: Color.lerp(
        surfaceContainer,
        other.surfaceContainer,
        t,
      )!,
      primary: Color.lerp(primary, other.primary, t)!,
      primaryContainer: Color.lerp(
        primaryContainer,
        other.primaryContainer,
        t,
      )!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      onSurface: Color.lerp(onSurface, other.onSurface, t)!,
      onSurfaceVariant: Color.lerp(
        onSurfaceVariant,
        other.onSurfaceVariant,
        t,
      )!,
      subtitle: Color.lerp(subtitle, other.subtitle, t)!,
      error: Color.lerp(error, other.error, t)!,
      onError: Color.lerp(onError, other.onError, t)!,
      outline: Color.lerp(outline, other.outline, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      sentBubble: Color.lerp(sentBubble, other.sentBubble, t)!,
      receivedBubble: Color.lerp(receivedBubble, other.receivedBubble, t)!,
      unreadBadge: Color.lerp(unreadBadge, other.unreadBadge, t)!,
      onlineDot: Color.lerp(onlineDot, other.onlineDot, t)!,
      shimmerBase: Color.lerp(shimmerBase, other.shimmerBase, t)!,
      shimmerHighlight: Color.lerp(
        shimmerHighlight,
        other.shimmerHighlight,
        t,
      )!,
    );
  }
}

ThemeData buildAppTheme(
  ChatThemePreset preset, {
  Color? accentOverride,
  bool isDarkMode = false,
}) {
  final ChatThemeColors themeColors =
      ChatThemeColors.presets[preset] ??
      ChatThemeColors.presets[ChatThemePreset.whatsAppDark]!;
  final Color accent =
      accentOverride ??
      (isDarkMode ? themeColors.primary : themeColors.lightPrimary);
  final AppPalette palette = AppPalette.forMode(
    isDarkMode: isDarkMode,
    themeColors: themeColors,
    accent: accent,
  );
  final ColorScheme colorScheme = (isDarkMode
      ? ColorScheme.dark(
          primary: palette.primary,
          onPrimary: palette.onPrimary,
          primaryContainer: palette.primaryContainer,
          onPrimaryContainer: palette.onSurface,
          secondary: palette.primary,
          onSecondary: palette.onPrimary,
          surface: palette.surface,
          onSurface: palette.onSurface,
          onSurfaceVariant: palette.onSurfaceVariant,
          error: palette.error,
          onError: palette.onError,
          outline: palette.outline,
          surfaceContainerHighest: palette.surfaceVariant,
        )
      : ColorScheme.light(
          primary: palette.primary,
          onPrimary: palette.onPrimary,
          primaryContainer: palette.primaryContainer,
          onPrimaryContainer: palette.onSurface,
          secondary: palette.primary,
          onSecondary: palette.onPrimary,
          surface: palette.surface,
          onSurface: palette.onSurface,
          onSurfaceVariant: palette.onSurfaceVariant,
          error: palette.error,
          onError: palette.onError,
          outline: palette.outline,
          surfaceContainerHighest: palette.surfaceVariant,
        ));
  final TextTheme textTheme =
      GoogleFonts.interTextTheme(
            (isDarkMode ? ThemeData.dark() : ThemeData.light()).textTheme,
          )
          .apply(bodyColor: palette.onSurface, displayColor: palette.onSurface)
          .copyWith(
            headlineLarge: GoogleFonts.outfit(
              fontSize: 28,
              fontWeight: FontWeight.w700,
              color: palette.onSurface,
            ),
            headlineMedium: GoogleFonts.outfit(
              fontSize: 22,
              fontWeight: FontWeight.w600,
              color: palette.onSurface,
            ),
            titleLarge: GoogleFonts.outfit(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: palette.onSurface,
            ),
            titleMedium: GoogleFonts.inter(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: palette.onSurface,
            ),
            titleSmall: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: palette.onSurface,
            ),
            bodyLarge: GoogleFonts.inter(
              fontSize: 16,
              fontWeight: FontWeight.w400,
              color: palette.onSurface,
            ),
            bodyMedium: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w400,
              color: palette.onSurface,
            ),
            bodySmall: GoogleFonts.inter(
              fontSize: 12,
              fontWeight: FontWeight.w400,
              color: palette.subtitle,
            ),
            labelLarge: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: palette.onPrimary,
            ),
          );

  return ThemeData(
    brightness: isDarkMode ? Brightness.dark : Brightness.light,
    scaffoldBackgroundColor: palette.background,
    colorScheme: colorScheme,
    extensions: <ThemeExtension<dynamic>>[palette],
    textTheme: textTheme,
    useMaterial3: true,
    appBarTheme: AppBarTheme(
      backgroundColor: palette.surface,
      foregroundColor: palette.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: GoogleFonts.outfit(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        color: palette.onSurface,
      ),
      iconTheme: IconThemeData(color: palette.onSurface),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: palette.primary.withValues(alpha: 0.18),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        return GoogleFonts.inter(
          fontSize: 12,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w600
              : FontWeight.w400,
          color: states.contains(WidgetState.selected)
              ? palette.primary
              : palette.subtitle,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        return IconThemeData(
          color: states.contains(WidgetState.selected)
              ? palette.primary
              : palette.subtitle,
          size: 24,
        );
      }),
    ),
    cardTheme: CardThemeData(
      color: palette.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      margin: EdgeInsets.zero,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: palette.surfaceVariant,
      hintStyle: GoogleFonts.inter(fontSize: 14, color: palette.subtitle),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: palette.primary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: palette.error, width: 1.5),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: palette.error, width: 1.5),
      ),
      errorStyle: GoogleFonts.inter(fontSize: 12, color: palette.error),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: palette.primary,
        foregroundColor: palette.onPrimary,
        disabledBackgroundColor: palette.primary.withValues(alpha: 0.3),
        disabledForegroundColor: palette.onPrimary.withValues(alpha: 0.5),
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        textStyle: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: palette.primary,
        textStyle: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: palette.primary,
        side: BorderSide(color: palette.outline, width: 1),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        textStyle: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: palette.primary,
      foregroundColor: palette.onPrimary,
      elevation: 2,
      shape: const CircleBorder(),
    ),
    dividerTheme: DividerThemeData(
      color: palette.divider,
      thickness: 0.5,
      space: 0,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: palette.surfaceVariant,
      contentTextStyle: GoogleFonts.inter(
        fontSize: 14,
        color: palette.onSurface,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      behavior: SnackBarBehavior.floating,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: palette.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: palette.surfaceVariant,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titleTextStyle: GoogleFonts.outfit(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        color: palette.onSurface,
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? palette.primary
            : palette.subtitle,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? palette.primary.withValues(alpha: 0.35)
            : palette.surfaceVariant,
      ),
    ),
  );
}

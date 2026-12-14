import 'package:flutter/material.dart';

/// How the floating button and chat panel look. Without one, the copilot follows the
/// app's own `ThemeData.colorScheme`.
@immutable
class CopilotTheme {
  const CopilotTheme({
    required this.accent,
    this.onAccent = Colors.white,
    this.surface = Colors.white,
    this.text = const Color(0xFF1D2330),
    this.mutedText = const Color(0xFF667085),
    this.subtle = const Color(0xFFF2F4F7),
    this.border = const Color(0xFFD0D5DD),
    this.error = const Color(0xFFD64545),
    this.speaking = const Color(0xFF3B6FD8),
    this.shadow = const Color(0x55000000),
    this.panelRadius = 20,
    this.launcherSize = 52,
    this.launcherIcon = Icons.auto_awesome,
    this.launcherInset = const Offset(16, 160),
  });

  /// From the app's colours: primary for actions, surface tones for the panel.
  factory CopilotTheme.fromColorScheme(ColorScheme scheme) => CopilotTheme(
        accent: scheme.primary,
        onAccent: scheme.onPrimary,
        surface: scheme.surface,
        text: scheme.onSurface,
        mutedText: scheme.onSurfaceVariant,
        subtle: scheme.surfaceContainerHighest,
        border: scheme.outlineVariant,
        error: scheme.error,
        speaking: scheme.tertiary,
        shadow: scheme.shadow.withValues(alpha: 0.33),
      );

  /// Send button, the user's messages, the launcher.
  final Color accent;

  /// Text and icons on [accent].
  final Color onAccent;

  /// Panel background.
  final Color surface;
  final Color text;
  final Color mutedText;

  /// The copilot's messages, the text box, dividers.
  final Color subtle;
  final Color border;

  /// Problems, and the mic while listening.
  final Color error;

  /// The mic while the copilot speaks.
  final Color speaking;
  final Color shadow;

  final double panelRadius;
  final double launcherSize;
  final IconData launcherIcon;

  /// Where the launcher starts: distance from the bottom-right corner.
  final Offset launcherInset;

  CopilotTheme copyWith({
    Color? accent,
    Color? onAccent,
    Color? surface,
    Color? text,
    Color? mutedText,
    Color? subtle,
    Color? border,
    Color? error,
    Color? speaking,
    Color? shadow,
    double? panelRadius,
    double? launcherSize,
    IconData? launcherIcon,
    Offset? launcherInset,
  }) =>
      CopilotTheme(
        accent: accent ?? this.accent,
        onAccent: onAccent ?? this.onAccent,
        surface: surface ?? this.surface,
        text: text ?? this.text,
        mutedText: mutedText ?? this.mutedText,
        subtle: subtle ?? this.subtle,
        border: border ?? this.border,
        error: error ?? this.error,
        speaking: speaking ?? this.speaking,
        shadow: shadow ?? this.shadow,
        panelRadius: panelRadius ?? this.panelRadius,
        launcherSize: launcherSize ?? this.launcherSize,
        launcherIcon: launcherIcon ?? this.launcherIcon,
        launcherInset: launcherInset ?? this.launcherInset,
      );
}

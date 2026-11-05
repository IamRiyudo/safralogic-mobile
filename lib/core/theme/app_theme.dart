import 'package:flutter/material.dart';

import 'app_colors.dart';

class AppTheme {
  const AppTheme._();

  static ThemeData light() {
    const scheme = ColorScheme(
      brightness: Brightness.light,
      primary: AppColors.marca,
      onPrimary: Colors.white,
      primaryContainer: AppColors.marcaClara,
      onPrimaryContainer: AppColors.marcaEscura,
      secondary: AppColors.marcaEscura,
      onSecondary: Colors.white,
      error: AppColors.erro,
      onError: Colors.white,
      errorContainer: AppColors.erroClaro,
      onErrorContainer: AppColors.erro,
      surface: AppColors.cartao,
      onSurface: AppColors.texto,
      onSurfaceVariant: AppColors.textoSecundario,
      outline: AppColors.bordaDeCampo,
      outlineVariant: AppColors.divisoria,
      surfaceContainerLowest: AppColors.cartao,
      surfaceContainerLow: AppColors.fundo,
      surfaceContainer: AppColors.apoio,
    );

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: 'Inter',
      scaffoldBackgroundColor: AppColors.fundo,
      // Alvos de toque de pelo menos 48 px: o agrônomo usa o app no campo.
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
    );

    return base.copyWith(
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.moldura,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          side: const BorderSide(color: AppColors.bordaDeCampo),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.cartao,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.divisoria),
        ),
      ),
      dividerTheme: const DividerThemeData(color: AppColors.divisoria),
    );
  }
}

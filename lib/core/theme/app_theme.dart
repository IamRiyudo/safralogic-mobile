import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';
import 'app_radii.dart';

/// Tema do app com os valores do sistema web (`index.css`, `DESIGN.md`).
class AppTheme {
  const AppTheme._();

  static const _font = 'Inter';

  /// Estilo com altura em pixels (o Flutter pede multiplicador: px / tamanho).
  static TextStyle _style(
    double size,
    double lineHeight,
    FontWeight weight, {
    double letterSpacing = 0,
  }) {
    return TextStyle(
      fontFamily: _font,
      fontSize: size,
      height: lineHeight / size,
      fontWeight: weight,
      letterSpacing: letterSpacing,
    );
  }

  /// Escala de texto do web mapeada nos 15 slots do Material 3. Só os quatro
  /// tamanhos maiores têm espaçamento (negativo, em pixels lógicos); o resto é 0,
  /// em vez dos 0,1 a 0,5 px que o Material injeta por padrão.
  static TextTheme textTheme() {
    final number = _style(40, 40, FontWeight.w600, letterSpacing: -1.2); // text-numero
    final title = _style(28, 34, FontWeight.w600, letterSpacing: -0.616); // text-titulo
    final section = _style(20, 28, FontWeight.w600, letterSpacing: -0.24); // text-secao
    final highlight = _style(17, 24, FontWeight.w600, letterSpacing: -0.085); // text-destaque
    final legend = _style(12, 16, FontWeight.w500); // text-legenda
    return TextTheme(
      displayLarge: number,
      displayMedium: number,
      displaySmall: number,
      headlineLarge: title,
      headlineMedium: title,
      headlineSmall: section,
      titleLarge: highlight,
      titleMedium: _style(15, 24, FontWeight.w500), // título de linha
      titleSmall: _style(13, 18, FontWeight.w500),
      bodyLarge: _style(15, 24, FontWeight.w400), // text-corpo
      bodyMedium: _style(14, 20, FontWeight.w400), // text-sm
      bodySmall: _style(13, 18, FontWeight.w400), // text-meta
      labelLarge: _style(14, 20, FontWeight.w500),
      labelMedium: legend,
      labelSmall: legend,
    );
  }

  static RoundedRectangleBorder _shape(double radius, {BorderSide side = BorderSide.none}) =>
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius), side: side);

  static OutlineInputBorder _fieldBorder(Color color, [double width = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.field),
        borderSide: BorderSide(color: color, width: width),
      );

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
      surfaceTint: Colors.transparent,
      surfaceContainerLowest: AppColors.cartao,
      surfaceContainerLow: AppColors.fundo,
      surfaceContainer: AppColors.apoio,
    );

    final texts = textTheme().apply(
      displayColor: AppColors.texto,
      bodyColor: AppColors.texto,
    );

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: _font,
      textTheme: texts,
      scaffoldBackgroundColor: AppColors.fundo,
      // Alvos de toque de pelo menos 48 px: o agrônomo usa o app no campo.
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
    );

    return base.copyWith(
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.moldura,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: 64,
        titleTextStyle: texts.titleLarge?.copyWith(color: Colors.white),
        iconTheme: const IconThemeData(color: Colors.white, size: 20),
        systemOverlayStyle: SystemUiOverlayStyle.light.copyWith(
          statusBarColor: Colors.transparent,
        ),
      ),
      // Botão principal do web: `lg`, 48 px, text-base, font-medium.
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          padding: const EdgeInsets.symmetric(horizontal: 24),
          elevation: 0,
          backgroundColor: AppColors.marca,
          foregroundColor: Colors.white,
          // O web deixa o desabilitado em 50% de opacidade, sem trocar a cor.
          disabledBackgroundColor: AppColors.marca.withValues(alpha: 0.5),
          disabledForegroundColor: Colors.white,
          textStyle: _style(16, 24, FontWeight.w500),
          shape: _shape(AppRadii.button),
        ),
      ),
      // Botão secundário `md`: 44 px no celular, text-sm, borda de campo.
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(44),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          foregroundColor: AppColors.texto,
          backgroundColor: AppColors.cartao,
          side: const BorderSide(color: AppColors.bordaDeCampo),
          textStyle: _style(14, 20, FontWeight.w500),
          shape: _shape(AppRadii.button),
        ),
      ),
      // Botão só de texto, sem borda nem fundo, não parece clicável (antipadrão 26):
      // o `TextButton` ganha a forma do secundário do web, com borda e fundo.
      // Link dentro de frase ou botão só de ícone não passam por aqui.
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          foregroundColor: AppColors.texto,
          backgroundColor: AppColors.cartao,
          side: const BorderSide(color: AppColors.bordaDeCampo),
          textStyle: _style(14, 20, FontWeight.w500),
          shape: _shape(AppRadii.button),
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.cartao,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: _shape(AppRadii.surface, side: const BorderSide(color: AppColors.divisoria)),
      ),
      dividerTheme: const DividerThemeData(color: AppColors.divisoria, thickness: 1, space: 1),
      // Campo do web: 44 px (12 + linha de 20 + 12), borda de 1 px, raio 10.
      // `contentPadding` vertical 10 fecha os 44 px com a linha de 24 px do
      // `bodyLarge`; o `AppTextField` usa 16 px no toque e padding 12.
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.cartao,
        isCollapsed: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        hintStyle: texts.bodyLarge?.copyWith(color: AppColors.textoSecundario),
        errorStyle: _style(13, 18, FontWeight.w500).copyWith(color: AppColors.erroForte),
        border: _fieldBorder(AppColors.bordaDeCampo),
        enabledBorder: _fieldBorder(AppColors.bordaDeCampo),
        focusedBorder: _fieldBorder(AppColors.marca),
        disabledBorder: _fieldBorder(AppColors.divisoria),
        errorBorder: _fieldBorder(AppColors.erro),
        focusedErrorBorder: _fieldBorder(AppColors.erro),
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: AppColors.marca,
        selectionColor: AppColors.selecao,
        selectionHandleColor: AppColors.marca,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.marca,
        linearTrackColor: AppColors.apoio,
      ),
      // Aviso: Sonner do web, embaixo, fundo de cartão, borda e raio 16.
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.cartao,
        contentTextStyle: texts.bodyLarge,
        actionTextColor: AppColors.marca,
        elevation: 8,
        insetPadding: const EdgeInsets.all(16),
        shape: _shape(AppRadii.surface, side: const BorderSide(color: AppColors.divisoria)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.cartao,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        barrierColor: AppColors.scrim,
        insetPadding: const EdgeInsets.all(16),
        titleTextStyle: texts.titleLarge,
        contentTextStyle: texts.bodyLarge?.copyWith(color: AppColors.textoSecundario),
        shape: _shape(AppRadii.modal),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.cartao,
        modalBackgroundColor: AppColors.cartao,
        modalBarrierColor: AppColors.scrimFolha,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        showDragHandle: false,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.modal)),
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: AppColors.cartao,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: AppColors.marca,
        headerForegroundColor: Colors.white,
        shape: _shape(AppRadii.modal),
      ),
      // Barra inferior na moldura verde do web: item ativo em `#1d5640`, ícone
      // claro, raio 8 e ícone de traço único (a cor, não o desenho, marca o ativo).
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.moldura,
        surfaceTintColor: Colors.transparent,
        indicatorColor: AppColors.molduraSelecionado,
        indicatorShape: _shape(AppRadii.button),
        elevation: 0,
        height: 64,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final active = states.contains(WidgetState.selected);
          return _style(12, 16, FontWeight.w500).copyWith(
            color: active ? Colors.white : AppColors.molduraTextoSecundario,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final active = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 20,
            color: active ? AppColors.marcaSobreEscuro : AppColors.molduraTextoSecundario,
          );
        }),
      ),
    );
  }
}

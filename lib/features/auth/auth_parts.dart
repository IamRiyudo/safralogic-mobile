import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import 'brand_mark.dart';

/// Peças das telas de entrada, com as medidas do sistema web.

/// Troca de tela sobre o mesmo fundo: um fade curto, sem deslizar.
Route<T> authRoute<T>(Widget page) {
  return PageRouteBuilder<T>(
    transitionDuration: const Duration(milliseconds: 180),
    reverseTransitionDuration: const Duration(milliseconds: 120),
    pageBuilder: (_, _, _) => page,
    transitionsBuilder: (context, animation, _, child) {
      if (MediaQuery.disableAnimationsOf(context)) return child;
      return FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
        child: child,
      );
    },
  );
}

/// Barra de status sem a faixa cinza do Android e barra de gestos na cor da
/// tela, para o fundo ir de ponta a ponta.
SystemUiOverlayStyle authOverlayStyle(Color bottomBar) {
  return SystemUiOverlayStyle.light.copyWith(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: bottomBar,
    systemNavigationBarIconBrightness: Brightness.light,
  );
}

/// Rola o conteúdo acima do teclado sem redimensionar o fundo da tela.
class AuthScroll extends StatelessWidget {
  const AuthScroll({super.key, required this.padding, required this.child});

  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.only(bottom: keyboard),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: IntrinsicHeight(
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

/// Margens do web, sem encostar na barra de status nem na de gestos.
EdgeInsets authPagePadding(BuildContext context) {
  final safe = MediaQuery.paddingOf(context);
  return EdgeInsets.fromLTRB(
    24,
    safe.top + 16 > 40 ? safe.top + 16 : 40,
    24,
    safe.bottom + 16 > 40 ? safe.bottom + 16 : 40,
  );
}

/// Recuperar, redefinir e definir senha: fundo verde da moldura, sem foto,
/// como o `PaginaPublica` do web.
class AuthFormPage extends StatelessWidget {
  const AuthFormPage({
    super.key,
    required this.title,
    this.subtitle,
    required this.child,
  });

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: authOverlayStyle(AppColors.moldura),
      child: Scaffold(
        backgroundColor: AppColors.moldura,
        resizeToAvoidBottomInset: false,
        body: AuthScroll(
          padding: authPagePadding(context),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(height: 44, child: BrandMark()),
              const SizedBox(height: 32),
              AuthCard(title: title, subtitle: subtitle, child: child),
              const SizedBox(height: 32),
              const AuthFooter(color: AppColors.molduraTextoSecundario),
            ],
          ),
        ),
      ),
    );
  }
}

class AuthCard extends StatelessWidget {
  const AuthCard({
    super.key,
    required this.title,
    this.subtitle,
    required this.child,
  });

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final support = subtitle;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.fundo,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.divisoria),
        boxShadow: const [
          BoxShadow(
            color: Color(0x40000000),
            blurRadius: 50,
            offset: Offset(0, 25),
            spreadRadius: -12,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: AppColors.texto,
              fontSize: 20,
              fontWeight: FontWeight.w600,
              height: 28 / 20,
              letterSpacing: -0.24,
            ),
          ),
          if (support != null) ...[
            const SizedBox(height: 4),
            Text(
              support,
              style: const TextStyle(
                color: AppColors.textoSecundario,
                fontSize: 15,
                height: 24 / 15,
                letterSpacing: 0,
              ),
            ),
          ],
          const SizedBox(height: 24),
          child,
        ],
      ),
    );
  }
}

class AuthFooter extends StatelessWidget {
  const AuthFooter({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Text(
      '© ${DateTime.now().year} SafraLogic',
      style: TextStyle(
        color: color,
        fontSize: 13,
        height: 18 / 13,
        letterSpacing: 0,
      ),
    );
  }
}

enum AuthAlertKind { error, success }

/// Aviso dentro do cartão, sempre com ícone e texto, nunca só com cor.
class AuthAlert extends StatelessWidget {
  const AuthAlert({
    super.key,
    required this.message,
    this.kind = AuthAlertKind.error,
    this.icon,
  });

  final String message;
  final AuthAlertKind kind;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final isError = kind == AuthAlertKind.error;
    final color = isError ? AppColors.erro : AppColors.sucesso;
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isError ? AppColors.erroClaro : AppColors.marcaClara,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Icon(
                icon ??
                    (isError ? LucideIcons.triangleAlert : LucideIcons.circleCheck),
                color: color,
                size: 16,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: color,
                  fontSize: 15,
                  height: 24 / 15,
                  letterSpacing: 0,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Rótulo acima do campo, campo de 44 px com anel de foco e erro embaixo.
class AuthField extends StatefulWidget {
  const AuthField({
    super.key,
    required this.label,
    required this.controller,
    required this.validator,
    this.icon,
    this.obscure = false,
    this.keyboardType,
    this.textInputAction = TextInputAction.next,
    this.autofillHints,
    this.inputFormatters,
    this.onSubmitted,
    this.autofocus = false,
  });

  final String label;
  final TextEditingController controller;
  final String? Function(String value) validator;
  final IconData? icon;
  final bool obscure;
  final TextInputType? keyboardType;
  final TextInputAction textInputAction;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;

  @override
  State<AuthField> createState() => _AuthFieldState();
}

class _AuthFieldState extends State<AuthField> {
  final _focus = FocusNode();
  bool _reveal = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChange);
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _onFocusChange() => setState(() {});

  @override
  Widget build(BuildContext context) {
    return FormField<String>(
      validator: (_) => widget.validator(widget.controller.text),
      builder: (field) {
        final hasError = field.hasError;
        final borderColor = hasError
            ? AppColors.erro
            : _focus.hasFocus
                ? AppColors.marca
                : AppColors.bordaDeCampo;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.label,
              style: const TextStyle(
                color: AppColors.texto,
                fontSize: 14,
                fontWeight: FontWeight.w500,
                height: 17 / 14,
                letterSpacing: 0,
              ),
            ),
            const SizedBox(height: 3),
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                boxShadow: _focus.hasFocus
                    ? [
                        BoxShadow(
                          color: (hasError ? AppColors.erro : AppColors.marca)
                              .withValues(alpha: 0.2),
                          spreadRadius: 4,
                        ),
                      ]
                    : null,
              ),
              child: _input(field, borderColor),
            ),
            if (hasError) ...[
              const SizedBox(height: 8),
              Text(
                field.errorText!,
                style: const TextStyle(
                  color: AppColors.erro,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  height: 18 / 13,
                  letterSpacing: 0,
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _input(FormFieldState<String> field, Color borderColor) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: borderColor),
    );
    final icon = widget.icon;
    return TextField(
      controller: widget.controller,
      focusNode: _focus,
      autofocus: widget.autofocus,
      obscureText: widget.obscure && !_reveal,
      keyboardType: widget.keyboardType,
      textInputAction: widget.textInputAction,
      autofillHints: widget.autofillHints,
      inputFormatters: widget.inputFormatters,
      autocorrect: false,
      enableSuggestions: false,
      textCapitalization: TextCapitalization.none,
      textAlignVertical: TextAlignVertical.center,
      style: const TextStyle(
        color: AppColors.texto,
        fontSize: 16,
        height: 1.25,
        letterSpacing: 0,
      ),
      onChanged: (value) {
        field.didChange(value);
        // Depois do primeiro erro, o aviso acompanha o que a pessoa digita.
        if (field.hasError) field.validate();
      },
      onSubmitted: widget.onSubmitted,
      decoration: InputDecoration(
        // 12 + linha de 20 + 12 = 44 px, com ou sem ícone.
        contentPadding: EdgeInsets.fromLTRB(icon == null ? 12 : 0, 12, 12, 12),
        filled: true,
        fillColor: AppColors.cartao,
        isCollapsed: true,
        border: border,
        enabledBorder: border,
        focusedBorder: border,
        prefixIconConstraints: const BoxConstraints.tightFor(width: 36, height: 44),
        prefixIcon: icon == null
            ? null
            : Icon(icon, size: 16, color: AppColors.textoSecundario),
        suffixIconConstraints: const BoxConstraints.tightFor(width: 44, height: 44),
        suffixIcon: widget.obscure ? _revealButton() : null,
      ),
    );
  }

  Widget _revealButton() {
    return IconButton(
      onPressed: () => setState(() => _reveal = !_reveal),
      tooltip: _reveal ? 'Ocultar senha' : 'Mostrar senha',
      padding: EdgeInsets.zero,
      iconSize: 16,
      color: AppColors.textoSecundario,
      icon: Icon(_reveal ? LucideIcons.eyeOff : LucideIcons.eye),
    );
  }
}

class AuthSubmitButton extends StatelessWidget {
  const AuthSubmitButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final trailing = icon;
    return SizedBox(
      height: 48,
      child: FilledButton(
        onPressed: loading ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.marca,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppColors.marca.withValues(alpha: 0.7),
          disabledForegroundColor: Colors.white,
          minimumSize: const Size.fromHeight(48),
          padding: const EdgeInsets.symmetric(horizontal: 24),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 16,
            fontWeight: FontWeight.w500,
            height: 24 / 16,
            letterSpacing: 0,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (loading) ...[
              const SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 8),
            ],
            Text(label),
            if (trailing != null) ...[
              const SizedBox(width: 8),
              Icon(trailing, size: 16),
            ],
          ],
        ),
      ),
    );
  }
}

/// Link de 44 px de altura, para o dedo acertar.
class AuthLink extends StatelessWidget {
  const AuthLink({
    super.key,
    required this.label,
    required this.onPressed,
    this.color = AppColors.marca,
    this.weight = FontWeight.w600,
  });

  final String label;
  final VoidCallback? onPressed;
  final Color color;
  final FontWeight weight;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: color,
        minimumSize: const Size(0, 44),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        textStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 13,
          fontWeight: weight,
          height: 18 / 13,
          letterSpacing: 0,
        ),
      ),
      child: Text(label),
    );
  }
}

/// Texto do erro de um pedido que não foi aceito.
const authOfflineMessage =
    'Sem conexão com o servidor. Confira a internet e tente de novo.';
const authTooManyAttemptsMessage =
    'Muitas tentativas seguidas. Espere um minuto e tente de novo.';
const authGenericMessage = 'Não foi possível concluir. Tente de novo.';

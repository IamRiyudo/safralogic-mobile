import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_radii.dart';

enum AlertKind { error, success, warning, info }

/// Aviso dentro da tela (`ErroDoServidor` e alertas inline do web): fundo
/// claro do estado, texto forte, filete a 20%, sempre com ícone e texto, nunca
/// só cor. Erro não vai em SnackBar: fica aqui, no corpo da tela.
/// [actionLabel] e [onAction] juntos mostram o botão "Tentar de novo" e afins.
class AppAlert extends StatelessWidget {
  const AppAlert({
    super.key,
    required this.message,
    this.kind = AlertKind.error,
    this.icon,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final AlertKind kind;

  /// Troca o ícone padrão do estado (Lucide).
  final IconData? icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  ({Color fg, Color bg, Color base, IconData icon}) get _look => switch (kind) {
        AlertKind.error => (
            fg: AppColors.erroForte,
            bg: AppColors.erroClaro,
            base: AppColors.erro,
            icon: LucideIcons.triangleAlert,
          ),
        AlertKind.success => (
            fg: AppColors.sucessoForte,
            bg: AppColors.sucessoClaro,
            base: AppColors.sucesso,
            icon: LucideIcons.circleCheck,
          ),
        AlertKind.warning => (
            fg: AppColors.alertaForte,
            bg: AppColors.alertaClaro,
            base: AppColors.alerta,
            icon: LucideIcons.triangleAlert,
          ),
        AlertKind.info => (
            fg: AppColors.texto,
            bg: AppColors.apoio60,
            base: AppColors.bordaDeCampo,
            icon: LucideIcons.info,
          ),
      };

  @override
  Widget build(BuildContext context) {
    final look = _look;
    final action = actionLabel;
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: look.bg,
          borderRadius: BorderRadius.circular(AppRadii.field),
          border: Border.all(color: look.base.withValues(alpha: 0.2)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Icon(icon ?? look.icon, color: look.fg, size: 16),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    message,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: look.fg),
                  ),
                  if (action != null && onAction != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: OutlinedButton(
                        onPressed: onAction,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                          foregroundColor: look.fg,
                          backgroundColor: AppColors.cartao,
                          side: BorderSide(color: look.base),
                        ),
                        child: Text(action),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tela ou bloco sem dado (`Aviso` do web): ícone num círculo cinza de 48 px,
/// título, texto de apoio e a próxima ação. Centralizado de propósito, pois é
/// um estado curto. Para um "nada para hoje" de uma linha, use só um [Text].
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? message;

  /// Botão da próxima ação, quando existir.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final text = message;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 56),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 448),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(color: AppColors.apoio, shape: BoxShape.circle),
                child: Icon(icon, size: 24, color: AppColors.textoSecundario),
              ),
              const SizedBox(height: 16),
              Text(title, style: texts.titleLarge, textAlign: TextAlign.center),
              if (text != null) ...[
                const SizedBox(height: 4),
                Text(
                  text,
                  style: texts.bodyLarge?.copyWith(color: AppColors.textoSecundario),
                  textAlign: TextAlign.center,
                ),
              ],
              if (action != null) ...[const SizedBox(height: 20), action!],
            ],
          ),
        ),
      ),
    );
  }
}

/// [AppAlert] de erro do servidor dentro de um formulário rolável: ao aparecer
/// (ou mudar a mensagem), leva a tela até ele. Sem isso, com o botão Salvar
/// embaixo ou o teclado aberto, o erro nasce fora da área visível e a pessoa
/// acha que nada aconteceu. Sem rolagem acima, não faz nada.
class FormErrorAlert extends StatefulWidget {
  const FormErrorAlert({super.key, required this.message, this.actionLabel, this.onAction});

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  State<FormErrorAlert> createState() => _FormErrorAlertState();
}

class _FormErrorAlertState extends State<FormErrorAlert> {
  @override
  void initState() {
    super.initState();
    _reveal();
  }

  @override
  void didUpdateWidget(FormErrorAlert old) {
    super.didUpdateWidget(old);
    if (old.message != widget.message) _reveal();
  }

  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Scrollable.ensureVisible(
        context,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        alignment: 0.1,
      );
    });
  }

  @override
  Widget build(BuildContext context) =>
      AppAlert(message: widget.message, actionLabel: widget.actionLabel, onAction: widget.onAction);
}

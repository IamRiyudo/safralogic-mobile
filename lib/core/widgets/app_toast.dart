import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';

enum ToastKind { success, error, warning }

/// Aviso rápido que confirma uma ação ("Produtor salvo"), o `toast` do Sonner
/// no web (`Avisos.tsx`: base da tela, 4 s, um por vez).
///
/// Sempre ícone Lucide e texto, nunca só cor. Vive no `ScaffoldMessenger` raiz
/// do `MaterialApp`, então sobrevive ao `Navigator.pop` da tela que o pediu e
/// aparece na tela de baixo. Flutuante, fica acima da barra inferior e do
/// botão de ação da tela. [description] é o nome do registro, como no Sonner. Uma mensagem nova troca a anterior na hora, sem fila;
/// deslizar para o lado dispensa; leitor de tela anuncia ("Sucesso: ...").
///
/// Erro de formulário continua inline, junto do campo (`AppAlert`). Toast de
/// erro é só para falha de ação que não tem lugar na tela.
void showToast(
  BuildContext context,
  String message, {
  ToastKind kind = ToastKind.success,
  String? description,
}) =>
    AppToast.of(context).show(message, kind: kind, description: description);

/// Guarda o messenger raiz e a preferência de movimento antes de um `await`:
/// depois de `Navigator.pop` o `context` da tela já não vale.
///
/// ```dart
/// final toast = AppToast.of(context);
/// await repository.save();
/// toast.show('Produtor salvo');
/// navigator.pop();
/// ```
class AppToast {
  const AppToast._(this._messenger, this._reduceMotion);

  factory AppToast.of(BuildContext context) => AppToast._(
        ScaffoldMessenger.of(context),
        MediaQuery.disableAnimationsOf(context),
      );

  final ScaffoldMessengerState _messenger;
  final bool _reduceMotion;

  /// Mesmo tempo do Sonner.
  static const duration = Duration(seconds: 4);

  void show(String message, {ToastKind kind = ToastKind.success, String? description}) {
    final look = _look(kind);
    final texts = Theme.of(_messenger.context).textTheme;
    _messenger
      // Troca a mensagem atual na hora: sem fila, sem esperar a saída.
      ..clearSnackBars()
      ..removeCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: duration,
          dismissDirection: DismissDirection.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          content: Semantics(
            container: true,
            label: '${look.spoken}: $message${description == null ? '' : ', $description'}',
            child: ExcludeSemantics(
              child: Row(
                children: [
                  Icon(look.icon, size: 20, color: look.color),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(message),
                        if (description != null && description.isNotEmpty)
                          Text(
                            description,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: texts.bodyMedium?.copyWith(color: AppColors.textoSecundario),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        snackBarAnimationStyle: _reduceMotion ? AnimationStyle.noAnimation : null,
      );
  }

  static ({IconData icon, Color color, String spoken}) _look(ToastKind kind) => switch (kind) {
        ToastKind.success => (icon: LucideIcons.circleCheck, color: AppColors.sucesso, spoken: 'Sucesso'),
        ToastKind.error => (icon: LucideIcons.circleX, color: AppColors.erro, spoken: 'Erro'),
        ToastKind.warning => (icon: LucideIcons.triangleAlert, color: AppColors.alerta, spoken: 'Aviso'),
      };
}

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radii.dart';
import 'assistant_models.dart';
import 'markdown_text.dart';
import 'sse_parser.dart';
import 'tool_info.dart';
import 'widgets/choice_buttons.dart';
import 'widgets/pending_action_card.dart';

/// Indicador de andamento: gira, ou fica parado quando a pessoa pede menos movimento.
class _Busy extends StatelessWidget {
  const _Busy();

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return const Icon(
        LucideIcons.loader,
        size: 16,
        color: AppColors.textoSecundario,
      );
    }
    return const SizedBox(
      width: 16,
      height: 16,
      child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.marca),
    );
  }
}

/// Cartão de uma ferramenta que o assistente está usando ou usou.
class ToolCard extends StatelessWidget {
  const ToolCard({super.key, required this.tool});

  final ToolUse tool;

  @override
  Widget build(BuildContext context) {
    final label = tool.label ?? defaultToolLabel;
    final texts = Theme.of(context).textTheme;
    final status = switch (tool.state) {
      ToolState.running => tool.loading ?? defaultToolLoading,
      ToolState.done => 'Concluído',
      ToolState.failed => 'Falhou',
    };
    return Semantics(
      container: true,
      label: '$label: $status',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.cartao,
          borderRadius: BorderRadius.circular(AppRadii.button),
          border: Border.all(
            color: tool.state == ToolState.failed
                ? AppColors.erro
                : AppColors.divisoria,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: AppColors.apoio,
                borderRadius: BorderRadius.circular(AppRadii.button),
              ),
              child: Icon(
                toolIcon(tool.icon),
                size: 16,
                color: AppColors.textoSecundario,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: texts.labelLarge,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    status,
                    style: texts.bodySmall?.copyWith(
                      color: AppColors.textoSecundario,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            switch (tool.state) {
              ToolState.running => const _Busy(),
              ToolState.done => const Icon(
                LucideIcons.check,
                size: 16,
                color: AppColors.sucesso,
              ),
              ToolState.failed => const Icon(
                LucideIcons.x,
                size: 16,
                color: AppColors.erro,
              ),
            },
          ],
        ),
      ),
    );
  }
}

/// Balão de uma mensagem. A pergunta da pessoa é texto puro; a resposta passa
/// pelo markdown simples. [showError] fica falso quando o erro já aparece no
/// aviso embaixo da conversa.
class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    this.showError = true,
    this.choicesState = ChoicesState.closed,
    this.onDecide,
    this.onExpire,
    this.onChoose,
  });

  final ChatMessage message;
  final bool showError;

  /// Em que pé estão os botões de escolha desta resposta.
  final ChoicesState choicesState;

  /// Confirmar, Descartar ou Desfazer no cartão desta resposta.
  final void Function(ActionDecision decision, String? document)? onDecide;

  /// O prazo do cartão passou.
  final VoidCallback? onExpire;

  /// O toque numa escolha: leva o pedido inteiro como a próxima pergunta.
  final void Function(String value)? onChoose;

  @override
  Widget build(BuildContext context) {
    final isUser = message.role == ChatRole.user;
    final texts = Theme.of(context).textTheme;
    final tools = groupTools(message.tools);
    final error = showError ? message.error : null;
    if (!isUser &&
        message.text.isEmpty &&
        tools.isEmpty &&
        message.action == null &&
        message.choices.isEmpty &&
        !message.interrupted &&
        error == null) {
      return const SizedBox.shrink();
    }
    // Só a fala da pessoa é balão: a resposta ocupa a largura toda, para listas e
    // tabelas respirarem, e não vira um bloco cinza.
    final maxWidth = isUser
        ? MediaQuery.sizeOf(context).width * 0.85
        : double.infinity;
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Container(
          padding: isUser
              ? const EdgeInsets.symmetric(horizontal: 14, vertical: 10)
              : EdgeInsets.zero,
          decoration: isUser
              ? BoxDecoration(
                  color: AppColors.marca,
                  borderRadius: BorderRadius.circular(AppRadii.field),
                )
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (message.attachmentName != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        LucideIcons.paperclip,
                        size: 14,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          message.attachmentName!,
                          overflow: TextOverflow.ellipsis,
                          style: texts.bodySmall?.copyWith(color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
              if (isUser)
                if (message.text.isNotEmpty)
                  Text(
                    message.text,
                    style: texts.bodyLarge?.copyWith(color: Colors.white),
                  )
                else
                  const SizedBox.shrink()
              else ...[
                if (tools.isNotEmpty)
                  Padding(
                    padding: EdgeInsets.only(
                      bottom: message.text.isEmpty ? 0 : 8,
                    ),
                    child: Column(
                      children: [
                        for (final t in tools)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: ToolCard(tool: t),
                          ),
                      ],
                    ),
                  ),
                // Com opções, o texto vira a pergunta no cabeçalho da caixa.
                if (message.text.isNotEmpty && message.choices.isEmpty)
                  MarkdownText(message.text),
                if (message.action != null)
                  Padding(
                    padding: EdgeInsets.only(top: message.text.isEmpty ? 0 : 8),
                    child: PendingActionCard(
                      card: message.action!,
                      onDecide: onDecide ?? (_, _) {},
                      onExpire: onExpire ?? () {},
                    ),
                  ),
                if (message.choices.isNotEmpty)
                  ChoiceButtons(
                    choices: message.choices,
                    state: choicesState,
                    onChoose: onChoose ?? (_) {},
                    question: message.text.isEmpty
                        ? null
                        : MarkdownText(message.text),
                  ),
              ],
              if (message.interrupted)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Resposta interrompida.',
                    style: texts.bodySmall?.copyWith(
                      color: AppColors.textoSecundario,
                    ),
                  ),
                ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    error,
                    style: texts.bodySmall?.copyWith(
                      color: AppColors.erroForte,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Pensando…" enquanto a resposta ainda não trouxe nada.
class ThinkingIndicator extends StatelessWidget {
  const ThinkingIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Row(
        children: [
          const _Busy(),
          const SizedBox(width: 8),
          Text(
            'Pensando…',
            style: Theme.of(context).textTheme.bodyLarge
                ?.copyWith(color: AppColors.textoSecundario),
          ),
        ],
      ),
    );
  }
}

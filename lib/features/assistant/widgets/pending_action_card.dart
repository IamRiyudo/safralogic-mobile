import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radii.dart';
import '../../../core/widgets/form_parts.dart';
import '../assistant_links.dart';
import '../assistant_models.dart';
import '../sse_parser.dart';

/// Uma linha do resumo: "Campo: valor" ou "Campo: antes → depois" (`interpretarLinhaResumo` do web).
class SummaryLine {
  const SummaryLine(this.label, this.value, [this.before]);

  final String label;
  final String value;
  final String? before;
}

const _changeSeparator = ' → ';

/// Linha sem rótulo vira valor sozinho: a tela nunca descarta o que o servidor mandou.
SummaryLine parseSummaryLine(String line) {
  final cut = line.indexOf(': ');
  if (cut <= 0) return SummaryLine('', line.trim());
  final label = line.substring(0, cut).trim();
  final rest = line.substring(cut + 2).trim();
  final arrow = rest.indexOf(_changeSeparator);
  if (arrow < 0) return SummaryLine(label, rest);
  final before = rest.substring(0, arrow).trim();
  return SummaryLine(
    label,
    rest.substring(arrow + _changeSeparator.length).trim(),
    before.isEmpty ? null : before,
  );
}

const _titles = {
  PendingActionType.create: 'Novo cadastro',
  PendingActionType.update: 'Alteração de cadastro',
  PendingActionType.schedule: 'Novo agendamento',
  PendingActionType.reschedule: 'Remarcação',
};

const _typeIcons = {
  PendingActionType.create: LucideIcons.plus,
  PendingActionType.update: LucideIcons.pencil,
  PendingActionType.schedule: LucideIcons.calendarPlus,
  PendingActionType.reschedule: LucideIcons.calendarClock,
};

/// Estado em texto e ícone; a cor só reforça (tokens fortes, piso AA).
({String text, IconData icon, Color color}) _stateLook(PendingActionState s) =>
    switch (s) {
      PendingActionState.waiting || PendingActionState.sending => (
        text: 'Ainda não foi salvo',
        icon: LucideIcons.clock,
        color: AppColors.textoSecundario,
      ),
      PendingActionState.saved => (
        text: 'Salvo',
        icon: LucideIcons.check,
        color: AppColors.sucessoForte,
      ),
      PendingActionState.undone => (
        text: 'Desfeito',
        icon: LucideIcons.undo2,
        color: AppColors.textoSecundario,
      ),
      PendingActionState.cancelled => (
        text: 'Descartado',
        icon: LucideIcons.x,
        color: AppColors.textoSecundario,
      ),
      PendingActionState.expired => (
        text: 'Venceu',
        icon: LucideIcons.clock,
        color: AppColors.textoSecundario,
      ),
      PendingActionState.superseded => (
        text: 'Substituída',
        icon: LucideIcons.x,
        color: AppColors.textoSecundario,
      ),
      PendingActionState.failed => (
        text: 'Não salvou',
        icon: LucideIcons.triangleAlert,
        color: AppColors.erroForte,
      ),
    };

const _defaultTexts = {
  PendingActionState.cancelled: 'Nada foi gravado.',
  PendingActionState.undone:
      'Alteração desfeita. O registro voltou ao que era.',
  PendingActionState.expired: 'Este pedido venceu. Peça de novo ao assistente.',
  PendingActionState.superseded: 'Substituída por um pedido mais novo.',
  PendingActionState.failed: 'Não foi possível salvar.',
};

/// "14:10" no fuso do aparelho.
String deadlineClock(DateTime at) {
  final local = at.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.hour)}:${two(local.minute)}';
}

/// Cartão de Confirmar do assistente: o que vai mudar, Confirmar e Descartar,
/// e depois do salvo o Desfazer. Trava enquanto envia (não confirma duas vezes)
/// e vence na tela quando o prazo passa, sem esperar o 404 do servidor.
class PendingActionCard extends StatefulWidget {
  const PendingActionCard({
    super.key,
    required this.card,
    required this.onDecide,
    required this.onExpire,
  });

  final ActionCard card;

  /// [document] só vem no Confirmar do cartão que pede o CPF/CNPJ.
  final void Function(ActionDecision decision, String? document) onDecide;
  final VoidCallback onExpire;

  @override
  State<PendingActionCard> createState() => _PendingActionCardState();
}

class _PendingActionCardState extends State<PendingActionCard> {
  Timer? _expiry;

  // O CPF/CNPJ é digitado aqui e vai direto ao servidor no Confirmar: não
  // passa pelo assistente nem fica no histórico da conversa.
  final _document = TextEditingController();

  bool get _documentComplete {
    final digits = _document.text.replaceAll(RegExp(r'\D'), '').length;
    return digits == 11 || digits == 14;
  }

  @override
  void initState() {
    super.initState();
    _document.addListener(_onDocumentChanged);
    _arm();
  }

  void _onDocumentChanged() => setState(() {});

  void _decide(ActionDecision decision) {
    final needsDocument =
        decision == ActionDecision.confirm && widget.card.action.needsDocument;
    widget.onDecide(decision, needsDocument ? _document.text : null);
  }

  @override
  void didUpdateWidget(PendingActionCard old) {
    super.didUpdateWidget(old);
    _arm();
  }

  void _arm() {
    _expiry?.cancel();
    _expiry = null;
    if (widget.card.state != PendingActionState.waiting) return;
    final left = widget.card.action.expiresAt.difference(DateTime.now());
    if (left <= Duration.zero) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onExpire();
      });
      return;
    }
    _expiry = Timer(left, widget.onExpire);
  }

  @override
  void dispose() {
    _expiry?.cancel();
    _document.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.card;
    final texts = Theme.of(context).textTheme;
    final look = _stateLook(card.state);
    final title = _titles[card.action.type]!;
    final inactive = !card.isOpen && !card.isSaved;
    final fallback = _defaultTexts[card.state];
    // Descartado tem frase fixa (a do servidor repete o selo). Desfeito mostra o
    // que o servidor diz que voltou ("Operação voltou para 13/11 às 07:00."):
    // só o selo deixava a pessoa sem saber o que aconteceu.
    final message = card.state == PendingActionState.cancelled
        ? fallback
        : (card.message ?? (inactive ? fallback : null));
    final withError =
        card.state == PendingActionState.failed ||
        (card.state == PendingActionState.waiting && card.message != null);
    final sending = card.state == PendingActionState.sending;

    return Semantics(
      container: true,
      label: title,
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: AppColors.cartao,
          borderRadius: BorderRadius.circular(AppRadii.button),
          border: Border.all(color: AppColors.divisoria),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 4,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _typeIcons[card.action.type],
                        size: 16,
                        color: AppColors.textoSecundario,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          title,
                          style: texts.labelLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Semantics(
                    liveRegion: true,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(look.icon, size: 14, color: look.color),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            look.text,
                            style: texts.bodySmall?.copyWith(
                              color: look.color,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.divisoria),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Column(
                children: [
                  for (final line in card.action.summary.map(parseSummaryLine))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: _SummaryRow(line: line, muted: inactive),
                    ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.divisoria),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (message != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          message,
                          style: texts.bodyMedium?.copyWith(
                            color: withError
                                ? AppColors.erroForte
                                : (inactive
                                      ? AppColors.textoSecundario
                                      : AppColors.texto),
                          ),
                        ),
                      ),
                    ),
                  if (card.isOpen) ..._openActions(card, sending),
                  if (card.isSaved) ..._savedActions(card, sending),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Abrir (a tela do registro) e Desfazer, um grupo só, larguras iguais.
  List<Widget> _savedActions(ActionCard card, bool sending) {
    final open = pageForLink(card.link);
    final buttons = [
      if (open != null)
        _ActionButton(
          label: 'Abrir',
          primary: true,
          onPressed: sending
              ? null
              : () =>
                    Navigator.of(context)
                        .push(MaterialPageRoute<void>(builder: open)),
        ),
      if (card.undoId != null)
        _ActionButton(
          label: 'Desfazer',
          icon: LucideIcons.undo2,
          busy: sending,
          onPressed: sending ? null : () => _decide(ActionDecision.undo),
        ),
    ];
    if (buttons.isEmpty) return const [];
    return [
      Row(
        children: [
          for (var i = 0; i < buttons.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: buttons[i]),
          ],
        ],
      ),
    ];
  }

  List<Widget> _openActions(ActionCard card, bool sending) {
    final retry =
        card.message != null && card.state == PendingActionState.waiting;
    final needsDocument = card.action.needsDocument;
    final blocked = needsDocument && !_documentComplete;
    final hint = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: AppColors.textoSecundario);
    return [
      if (needsDocument) ...[
        const FieldLabel('CPF ou CNPJ'),
        AppTextField(
          controller: _document,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          enabled: !sending,
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 12),
          child: Text(
            'Vai direto ao sistema, sem passar pelo assistente.',
            style: hint,
          ),
        ),
      ],
      Row(
        children: [
          Expanded(
            child: _ActionButton(
              label: retry ? 'Tentar de novo' : 'Confirmar',
              primary: true,
              busy: sending && card.deciding == ActionDecision.confirm,
              onPressed: sending || blocked
                  ? null
                  : () => _decide(ActionDecision.confirm),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _ActionButton(
              label: 'Descartar',
              busy: sending && card.deciding == ActionDecision.cancel,
              onPressed: sending ? null : () => _decide(ActionDecision.cancel),
            ),
          ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(
          'vale até ${deadlineClock(card.action.expiresAt)}',
          style: hint,
        ),
      ),
    ];
  }
}

/// Botão com forma (cheio ou com borda), 44 px, raio 8. Em linha, os botões
/// ocupam a mesma largura (antipadrões 26 e 27).
class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.onPressed,
    this.primary = false,
    this.busy = false,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool primary;
  final bool busy;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadii.button),
    );
    final child = busy
        ? SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: primary ? Colors.white : AppColors.marca,
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16),
                const SizedBox(width: 6),
              ],
              Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
            ],
          );
    final size = const Size.fromHeight(44);
    final semantic = busy ? '$label, enviando' : label;
    return Semantics(
      label: semantic,
      button: true,
      enabled: onPressed != null,
      excludeSemantics: true,
      onTap: onPressed,
      child: primary
          ? FilledButton(
              onPressed: onPressed,
              style: FilledButton.styleFrom(
                minimumSize: size,
                backgroundColor: AppColors.marca,
                disabledBackgroundColor: AppColors.marca.withValues(alpha: 0.6),
                disabledForegroundColor: Colors.white,
                shape: shape,
              ),
              child: child,
            )
          : OutlinedButton(
              onPressed: onPressed,
              style: OutlinedButton.styleFrom(
                minimumSize: size,
                foregroundColor: AppColors.texto,
                side: const BorderSide(color: AppColors.bordaDeCampo),
                shape: shape,
              ),
              child: child,
            ),
    );
  }
}

/// Rótulo numa coluna fixa e o valor ao lado; abaixo de 288 px de largura o
/// rótulo sobe para cima do valor, em vez de espremer.
class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.line, required this.muted});

  final SummaryLine line;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final valueColor = muted ? AppColors.textoSecundario : AppColors.texto;
    final value = line.before == null
        ? Text(line.value, style: texts.bodyMedium?.copyWith(color: valueColor))
        : Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: line.before,
                  style: const TextStyle(
                    color: AppColors.textoSecundario,
                    decoration: TextDecoration.lineThrough,
                  ),
                ),
                const WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6),
                    child: Icon(
                      LucideIcons.arrowRight,
                      size: 14,
                      color: AppColors.textoSecundario,
                    ),
                  ),
                ),
                TextSpan(
                  text: line.value,
                  style: TextStyle(
                    color: valueColor,
                    fontWeight: muted ? FontWeight.w400 : FontWeight.w600,
                  ),
                ),
              ],
            ),
            style: texts.bodyMedium,
          );
    final spoken = line.before == null
        ? '${line.label}: ${line.value}'
        : '${line.label}: de ${line.before} para ${line.value}';
    return Semantics(
      container: true,
      label: line.label.isEmpty && line.before == null ? line.value : spoken,
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, box) {
          if (line.label.isEmpty) {
            return SizedBox(width: double.infinity, child: value);
          }
          final label = Text(
            line.label,
            style: texts.bodySmall?.copyWith(color: AppColors.textoSecundario),
          );
          if (box.maxWidth < 288) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [label, const SizedBox(height: 2), value],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 104, child: label),
              Expanded(child: value),
            ],
          );
        },
      ),
    );
  }
}

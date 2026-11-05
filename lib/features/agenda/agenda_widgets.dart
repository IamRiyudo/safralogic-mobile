import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/status_badge.dart';
import '../../core/widgets/surface.dart';
import 'agenda_controller.dart';
import 'models.dart';
import 'operation_style.dart';

const _weekdays = [
  'Segunda',
  'Terça',
  'Quarta',
  'Quinta',
  'Sexta',
  'Sábado',
  'Domingo',
];
const _months = [
  'janeiro',
  'fevereiro',
  'março',
  'abril',
  'maio',
  'junho',
  'julho',
  'agosto',
  'setembro',
  'outubro',
  'novembro',
  'dezembro',
];

/// "Quinta-feira, 5 de novembro de 2026" (`dataPorExtenso` do web).
String fullDateLabel(DateTime d) {
  final weekday = _weekdays[d.weekday - 1];
  final name = d.weekday <= 5 ? '$weekday-feira' : weekday;
  return '$name, ${d.day} de ${_months[d.month - 1]} de ${d.year}';
}

/// "Terça, 6 de outubro": o dia como o agrônomo fala (`rotuloDoDia` do web).
String dayHeading(DateTime d) =>
    '${_weekdays[d.weekday - 1]}, ${d.day} de ${_months[d.month - 1]}';

/// "dd/MM", usado no lugar da hora quando a operação está atrasada.
String shortDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

String pluralize(int n, String one, String many) => n == 1 ? one : many;

/// Aviso de que os dados vêm do aparelho ou de que a atualização falhou, com
/// "Tentar de novo". Atualizando e atualizado não ocupam lugar: o web só
/// avisa quando algo deu errado, e o puxar-para-atualizar já mostra o andamento.
class SyncBanner extends StatelessWidget {
  const SyncBanner({super.key, required this.agenda});

  final AgendaController agenda;

  @override
  Widget build(BuildContext context) {
    final synced = agenda.snapshot?.syncedAt;
    final when = synced == null ? '' : ' de ${formatDateTime(synced)}';
    final (kind, icon, text) = switch (agenda.sync) {
      SyncState.offline => (
        AlertKind.warning,
        LucideIcons.cloudOff,
        agenda.hasData
            ? 'Sem sinal. Mostrando dados salvos$when.'
            : 'Sem sinal e sem dados salvos ainda.',
      ),
      SyncState.error => (
        AlertKind.error,
        LucideIcons.triangleAlert,
        agenda.hasData
            ? 'Não foi possível atualizar. Mostrando dados salvos$when.'
            : 'Não foi possível carregar a agenda.',
      ),
      SyncState.syncing || SyncState.idle => (null, null, null),
    };
    if (kind == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: AppAlert(
        kind: kind,
        icon: icon,
        message: text!,
        actionLabel: 'Tentar de novo',
        onAction: agenda.refresh,
      ),
    );
  }
}

/// Título solto de bloco, mantido para telas que ainda não usam [SectionBlock].
/// Prefira [SectionBlock] com uma [Surface].
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.count});

  final String title;
  final int? count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 32, bottom: 8),
      child: Text.rich(
        TextSpan(
          text: title,
          children: [
            if (count != null)
              TextSpan(
                text: '  $count',
                style: const TextStyle(
                  fontWeight: FontWeight.w400,
                  color: AppColors.textoSecundario,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
          ],
        ),
        style: Theme.of(context).textTheme.headlineSmall,
      ),
    );
  }
}

/// Frase de vazio de uma linha ("Nada para hoje."), `text-corpo` cinza.
/// Dentro de uma [Surface], com respiro de 16 px.
class EmptyHint extends StatelessWidget {
  const EmptyHint(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          text,
          style: Theme.of(context).textTheme.bodyLarge
              ?.copyWith(color: AppColors.textoSecundario),
        ),
      ),
    );
  }
}

/// Selo de prazo da operação pendente (`SeloPrazo` do web): "Atrasada há N
/// dias" em vermelho forte, "Hoje" em âmbar. Operação futura não leva selo.
class DeadlineBadge extends StatelessWidget {
  const DeadlineBadge({super.key, required this.date, required this.today});

  final DateTime date;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final days = dateOnly(today).difference(dateOnly(date)).inDays;
    if (days < 0) return const SizedBox.shrink();
    return days == 0
        ? const StatusBadge('Hoje', tone: BadgeTone.warning)
        : StatusBadge(
            'Atrasada há $days ${pluralize(days, 'dia', 'dias')}',
            tone: BadgeTone.danger,
          );
  }
}

/// Linha de operação (`Linha` de `AgendaOperacoes.tsx`): hora (ou dia, se
/// atrasada) numa coluna de 44 px, ponto da categoria de 10 px, tipo em cima e
/// talhão embaixo, selo de prazo ou "Concluída" abaixo. Vai dentro de uma [Surface].
class OperationRow extends StatelessWidget {
  const OperationRow({
    super.key,
    required this.operation,
    required this.place,
    required this.today,
    this.showDeadline = true,
    this.onTap,
  });

  final Operation operation;

  /// Talhão, e a fazenda depois de vírgula quando couber.
  final String place;
  final DateTime today;

  /// Selo de prazo; desligado na lista agrupada por dia, onde o dia já é o título.
  final bool showDeadline;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final secondary = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: AppColors.textoSecundario,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final late =
        operation.pending && dateOnly(operation.date).isBefore(dateOnly(today));
    final when = late
        ? shortDate(operation.date)
        : (shortTime(operation.time) ?? '–');
    final hasDeadline = !dateOnly(operation.date).isAfter(dateOnly(today));
    final Widget? meta = !operation.pending
        ? const StatusBadge('Concluída', tone: BadgeTone.success)
        : showDeadline && hasDeadline
        ? DeadlineBadge(date: operation.date, today: today)
        : null;
    return ListRow(
      title: operation.type.label,
      subtitle: place,
      leading: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Largura mínima de 44: com fonte grande a data/hora cresce em vez de quebrar.
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 44),
            child: Text(when, style: secondary, maxLines: 1, softWrap: false),
          ),
          const SizedBox(width: 12),
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: operation.type.color,
              shape: BoxShape.circle,
            ),
          ),
        ],
      ),
      meta: meta,
      onTap: onTap,
    );
  }
}

/// Linha de visita: ícone cinza de 16 px, título, talhão, situação escrita
/// em selo e o dia ao lado. Vai dentro de uma [Surface].
class VisitRow extends StatelessWidget {
  const VisitRow({
    super.key,
    required this.visit,
    required this.place,
    this.onTap,
  });

  final Visit visit;
  final String place;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final secondary = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: AppColors.textoSecundario);
    return ListRow(
      title: visit.title,
      subtitle: place,
      leading: const Icon(
        LucideIcons.clipboardList,
        size: 16,
        color: AppColors.textoSecundario,
      ),
      meta: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          StatusBadge(
            visit.open ? 'Em aberto' : 'Finalizada',
            tone: visit.open ? BadgeTone.warning : BadgeTone.success,
          ),
          Text(relativeDay(visit.date), style: secondary),
        ],
      ),
      onTap: onTap,
    );
  }
}

/// Compatibilidade com telas que ainda não migraram: a linha de operação
/// dentro da própria [Surface], para nunca ficar solta no fundo.
class OperationTile extends StatelessWidget {
  const OperationTile({
    super.key,
    required this.operation,
    required this.subtitle,
    this.onTap,
    this.showDay = false,
  });

  final Operation operation;
  final String subtitle;
  final VoidCallback? onTap;
  final bool showDay;

  @override
  Widget build(BuildContext context) {
    return Surface(
      child: OperationRow(
        operation: operation,
        place: subtitle,
        today: DateTime.now(),
        showDeadline: showDay,
        onTap: onTap,
      ),
    );
  }
}

/// Compatibilidade, como [OperationTile]: a linha de visita numa [Surface].
class VisitTile extends StatelessWidget {
  const VisitTile({
    super.key,
    required this.visit,
    required this.subtitle,
    this.onTap,
  });

  final Visit visit;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Surface(
      child: VisitRow(visit: visit, place: subtitle, onTap: onTap),
    );
  }
}

/// Faixa de resumo da agenda (`Indicador` do web): "Para hoje" grande em
/// cima, e embaixo três células com os outros números. "Atrasadas" fica em
/// vermelho forte quando há atraso. Sem dado ainda, o número é "–".
class AgendaSummary extends StatelessWidget {
  const AgendaSummary({
    super.key,
    required this.forToday,
    required this.next7Days,
    required this.overdue,
    required this.pending,
  });

  final int? forToday;
  final int? next7Days;
  final int? overdue;
  final int? pending;

  String _n(int? v) => v?.toString() ?? '–';

  @override
  Widget build(BuildContext context) {
    final late = overdue ?? 0;
    return Surface(
      child: Semantics(
        container: true,
        label: 'Resumo da agenda',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: _Indicator(
                label: 'Para hoje',
                value: _n(forToday),
                support: late > 0
                    ? '${pluralize(forToday ?? 0, 'operação', 'operações')}, '
                        '$late ${pluralize(late, 'atrasada', 'atrasadas')}'
                    : pluralize(forToday ?? 0, 'operação', 'operações'),
                large: true,
              ),
            ),
            const Divider(),
            _OtherNumbers(indicators: [
              (label: 'Próximos 7 dias', value: _n(next7Days), support: pluralize(next7Days ?? 0, 'operação', 'operações'), danger: false),
              (label: 'Atrasadas', value: _n(overdue), support: late > 0 ? 'precisam remarcar' : 'tudo em dia', danger: late > 0),
              (label: 'A fazer', value: _n(pending), support: 'no total', danger: false),
            ]),
          ],
        ),
      ),
    );
  }
}

typedef _IndicatorData = ({String label, String value, String support, bool danger});

/// Os três números de baixo do resumo: lado a lado enquanto a palavra mais
/// larga cabe na coluna; com a fonte grande do sistema, um embaixo do outro,
/// para nenhuma palavra quebrar no meio.
class _OtherNumbers extends StatelessWidget {
  const _OtherNumbers({required this.indicators});

  final List<_IndicatorData> indicators;

  /// Folga lateral da célula ([_Cell]) e filete entre as colunas.
  static const _cellPadding = 32.0;
  static const _divider = 1.0;

  bool _fitsSideBySide(BuildContext context, double width) {
    final texts = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    final column = (width - _divider * (indicators.length - 1)) / indicators.length - _cellPadding;
    double widest(String text, TextStyle? style) {
      var max = 0.0;
      for (final word in text.split(' ')) {
        final painter = TextPainter(
          text: TextSpan(text: word, style: style),
          textScaler: scaler,
          textDirection: TextDirection.ltr,
        )..layout();
        if (painter.width > max) max = painter.width;
      }
      return max;
    }

    for (final i in indicators) {
      final widths = [
        widest(i.label, texts.bodySmall?.copyWith(fontWeight: FontWeight.w500)),
        widest(i.value, texts.headlineMedium),
        widest(i.support, texts.bodySmall),
      ];
      if (widths.any((w) => w > column)) return false;
    }
    return true;
  }

  Widget _indicator(_IndicatorData i) =>
      _Indicator(label: i.label, value: i.value, support: i.support, danger: i.danger);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!_fitsSideBySide(context, constraints.maxWidth)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < indicators.length; i++) ...[
                if (i > 0) const Divider(),
                _Cell(child: _indicator(indicators[i])),
              ],
            ],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < indicators.length; i++) ...[
                if (i > 0) const VerticalDivider(),
                Expanded(child: _Cell(child: _indicator(indicators[i]))),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
    child: child,
  );
}

class _Indicator extends StatelessWidget {
  const _Indicator({
    required this.label,
    required this.value,
    required this.support,
    this.large = false,
    this.danger = false,
  });

  final String label;
  final String value;
  final String support;
  final bool large;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final labelStyle = texts.bodySmall?.copyWith(
      color: danger ? AppColors.erroForte : AppColors.textoSecundario,
      fontWeight: danger ? FontWeight.w500 : FontWeight.w400,
    );
    final valueStyle = (large ? texts.displaySmall : texts.headlineMedium)
        ?.copyWith(
          color: danger ? AppColors.erroForte : AppColors.texto,
          fontFeatures: const [FontFeature.tabularFigures()],
        );
    return Semantics(
      container: true,
      label: '$label: $value, $support',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: labelStyle),
            const SizedBox(height: 4),
            Text(value, style: valueStyle),
            const SizedBox(height: 4),
            Text(
              support,
              style: texts.bodySmall?.copyWith(
                color: AppColors.textoSecundario,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

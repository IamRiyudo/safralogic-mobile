import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radii.dart';
import '../agenda/models.dart';
import 'operations_service.dart';

/// Risco climático da operação (`PainelRiscoClimatico.tsx`): só informa, nunca
/// bloqueia o salvamento. Consulta quando talhão, tipo e data estão escolhidos
/// e descarta a resposta que chega fora de ordem.
class WeatherRiskPanel extends StatefulWidget {
  const WeatherRiskPanel({
    super.key,
    required this.service,
    required this.fieldId,
    required this.type,
    required this.date,
  });

  final OperationsService service;
  final int? fieldId;
  final OperationType type;
  final DateTime? date;

  @override
  State<WeatherRiskPanel> createState() => _WeatherRiskPanelState();
}

class _WeatherRiskPanelState extends State<WeatherRiskPanel> {
  WeatherRisk? _risk;
  bool _loading = false;
  bool _failed = false;
  int _token = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(WeatherRiskPanel old) {
    super.didUpdateWidget(old);
    if (old.fieldId != widget.fieldId ||
        old.type != widget.type ||
        old.date != widget.date) {
      _load();
    }
  }

  Future<void> _load() async {
    final field = widget.fieldId;
    final date = widget.date;
    final token = ++_token;
    if (field == null || date == null) {
      setState(() {
        _risk = null;
        _loading = false;
        _failed = false;
      });
      return;
    }
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final risk = await widget.service.assessRisk(
        fieldId: field,
        type: widget.type,
        date: date,
      );
      if (!mounted || token != _token) return;
      setState(() {
        _risk = risk;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || token != _token) return;
      setState(() {
        _risk = null;
        _loading = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.fieldId == null || widget.date == null) return const SizedBox.shrink();
    final texts = Theme.of(context).textTheme;
    final risk = _risk;

    Widget line(IconData icon, Color color, String text) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 14, color: color),
        ),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: texts.bodySmall?.copyWith(color: color))),
      ],
    );

    final lines = <Widget>[];
    if (_loading && risk == null) {
      lines.add(line(LucideIcons.loader, AppColors.textoSecundario, 'Consultando a previsão para esta data...'));
    } else if (_failed) {
      lines.add(line(LucideIcons.cloudOff, AppColors.textoSecundario, 'Não foi possível consultar a previsão agora. Você pode salvar mesmo assim.'));
    } else if (risk != null) {
      if (risk.availability != ForecastAvailability.available) {
        lines.add(line(LucideIcons.cloudOff, AppColors.textoSecundario, localizeDates(risk.reason ?? 'Sem previsão para esta data.')));
      } else if (risk.safe) {
        lines.add(line(LucideIcons.circleCheck, AppColors.sucessoForte, 'Condições favoráveis para esta operação.'));
      } else {
        for (final r in risk.risks) {
          lines.add(r.high
              ? line(LucideIcons.triangleAlert, AppColors.erroForte, 'Risco alto: ${localizeDates(r.message)}')
              : line(LucideIcons.circleAlert, AppColors.alertaForte, 'Risco médio: ${localizeDates(r.message)}'));
        }
      }
      final f = risk.forecast;
      final fetched = risk.fetchedAt;
      if (fetched != null) {
        lines.add(Text(
          'Previsão baixada em ${formatDateTime(fetched)}.',
          style: texts.bodySmall?.copyWith(color: AppColors.textoSecundario),
        ));
      }
      if (f != null) {
        lines.add(Text(
          'Vento ${formatNumber(f.windKmh)} km/h, chuva ${formatNumber(f.rainMm)} mm, '
          'umidade ${formatNumber(f.humidityPercent)}%, '
          '${formatNumber(f.minC)} a ${formatNumber(f.maxC)} °C',
          style: texts.bodySmall?.copyWith(
            color: AppColors.textoSecundario,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ));
      }
    }
    if (lines.isEmpty) return const SizedBox.shrink();

    return Semantics(
      liveRegion: true,
      container: true,
      label: 'Risco climático',
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.apoio60,
          borderRadius: BorderRadius.circular(AppRadii.field),
          border: Border.all(color: AppColors.divisoria),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < lines.length; i++) ...[
              if (i > 0) const SizedBox(height: 6),
              lines[i],
            ],
          ],
        ),
      ),
    );
  }
}

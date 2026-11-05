import 'package:flutter/material.dart';

import 'package:dio/dio.dart';

import '../../app_scope.dart';
import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../field/field_page.dart';
import 'detail_widgets.dart';
import 'models.dart';
import 'operation_style.dart';

class OperationDetailPage extends StatefulWidget {
  const OperationDetailPage({super.key, required this.operation, this.showFieldButton = true});

  final Operation operation;
  final bool showFieldButton;

  @override
  State<OperationDetailPage> createState() => _OperationDetailPageState();
}

class _OperationDetailPageState extends State<OperationDetailPage> {
  bool _salvando = false;

  /// Concluir e reabrir precisam de conexão: o servidor confere as regras
  /// (por exemplo, não concluir duas vezes) e a agenda é atualizada em seguida.
  Future<void> _mudarSituacao({required bool concluir}) async {
    final o = widget.operation;
    final confirmou = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(concluir ? 'Concluir ${o.type.label.toLowerCase()}?' : 'Reabrir operação?'),
        content: Text(concluir
            ? 'A operação será marcada como concluída e sairá da agenda.'
            : 'A operação volta a ficar pendente na agenda.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(concluir ? 'Concluir' : 'Reabrir'),
          ),
        ],
      ),
    );
    if (confirmou != true || !mounted) return;

    final scope = AppScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _salvando = true);
    try {
      await scope.api.dio.put<dynamic>('/operations/${o.id}/${concluir ? 'finalize' : 'reopen'}');
      await scope.agenda.refresh();
      messenger.showSnackBar(SnackBar(
        content: Text(concluir ? 'Operação concluída.' : 'Operação reaberta.'),
      ));
      if (mounted) Navigator.of(context).pop();
    } on DioException catch (e) {
      final msg = isNetworkError(e)
          ? 'Sem conexão. Para concluir ou reabrir uma operação é preciso estar com internet.'
          : 'O servidor não aceitou a mudança (erro ${e.response?.statusCode ?? '-'}).';
      messenger.showSnackBar(SnackBar(content: Text(msg)));
      if (mounted) setState(() => _salvando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final agenda = AppScope.of(context).agenda;
    final o = widget.operation;
    final field = agenda.field(o.fieldId);
    final farm = field == null ? null : agenda.farm(field.farmId);
    final showFieldButton = widget.showFieldButton;

    return Scaffold(
      appBar: AppBar(title: Text(o.type.label)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: o.type.color.withValues(alpha: 0.12),
                foregroundColor: o.type.color,
                child: Icon(o.type.icon),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(o.type.label,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
                    Text(o.pending ? 'Pendente' : 'Concluída'),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          DetailCard(children: [
            DetailRow('Data', '${relativeDay(o.date)} (${formatDate(o.date)})'),
            DetailRow('Hora', shortTime(o.time)),
            DetailRow('Talhão', field?.identification),
            DetailRow('Fazenda', farm?.name),
            DetailRow('Área', o.area == null ? null : '${formatNumber(o.area)} ha'),
            DetailRow('Produto', o.productDescription),
            DetailRow('Dosagem', o.dosage),
            DetailRow('Equipamento', o.equipment),
            DetailRow('Operador', o.operator),
            DetailRow('Variedade', o.cropVariety),
            DetailRow('Estimativa', o.estimatedYield == null ? null : '${formatNumber(o.estimatedYield)} sc/ha'),
            DetailRow('Umidade do grão', o.grainMoisture == null ? null : '${formatNumber(o.grainMoisture)}%'),
            DetailRow('Destino', o.destination),
          ]),
          const SizedBox(height: 16),
          if (o.pending)
            FilledButton.icon(
              onPressed: _salvando ? null : () => _mudarSituacao(concluir: true),
              icon: const Icon(Icons.check_circle_outline),
              label: Text(_salvando ? 'Salvando...' : 'Concluir operação'),
            )
          else
            OutlinedButton.icon(
              onPressed: _salvando ? null : () => _mudarSituacao(concluir: false),
              icon: const Icon(Icons.undo),
              label: Text(_salvando ? 'Salvando...' : 'Reabrir operação'),
            ),
          if (showFieldButton && field != null) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => FieldPage(fieldId: field.id),
              )),
              icon: const Icon(Icons.map_outlined),
              label: const Text('Abrir ficha do talhão'),
            ),
          ],
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radii.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/form_parts.dart';
import '../agenda/models.dart';
import '../common/error_text.dart';
import 'operations_service.dart';
import 'weather_risk_panel.dart';

/// "Reagendar": no celular, o arrastar do calendário do web vira uma folha com
/// data e hora. Usa o PATCH `/reschedule`, que muda só quando a operação
/// acontece. Devolve `true` quando o servidor aceitou.
Future<bool> showRescheduleSheet(BuildContext context, Operation operation) async {
  final done = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.cartao,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.modal)),
    ),
    builder: (_) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: _RescheduleBody(operation: operation),
    ),
  );
  return done ?? false;
}

class _RescheduleBody extends StatefulWidget {
  const _RescheduleBody({required this.operation});
  final Operation operation;

  @override
  State<_RescheduleBody> createState() => _RescheduleBodyState();
}

class _RescheduleBodyState extends State<_RescheduleBody> {
  late DateTime _date = dateOnly(widget.operation.date);
  late String _time = shortTime(widget.operation.time) ?? '07:00';
  bool _saving = false;
  String? _error;

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3, 12, 31),
    );
    if (d != null) setState(() => _date = dateOnly(d));
  }

  Future<void> _pickTime() async {
    final p = _time.split(':');
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1])),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (t != null) {
      setState(() => _time = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
    }
  }

  bool get _unchanged =>
      _date == dateOnly(widget.operation.date) && _time == (shortTime(widget.operation.time) ?? '');

  Future<void> _save() async {
    final scope = AppScope.of(context);
    final navigator = Navigator.of(context);
    final toast = AppToast.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await OperationsService(scope.local, scope.api.dio).reschedule(widget.operation.id, _date, _time);
      toast.show('Operação reagendada', description: widget.operation.type.label);
      navigator.pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = errorText(e, 'Não foi possível reagendar a operação.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final op = widget.operation;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text('Reagendar ${op.type.label.toLowerCase()}', style: texts.titleLarge)),
            const SizedBox(height: 4),
            Text(
              'Marcada para ${formatDate(op.date)}, ${shortTime(op.time) ?? 'sem hora'}.',
              style: texts.bodySmall?.copyWith(color: AppColors.textoSecundario),
            ),
            const SizedBox(height: 20),
            const FieldLabel('Nova data'),
            FieldBox(text: formatDate(_date), icon: LucideIcons.calendar, onTap: _pickDate),
            const SizedBox(height: 20),
            const FieldLabel('Novo horário'),
            FieldBox(text: _time, icon: LucideIcons.clock, onTap: _pickTime),
            const SizedBox(height: 16),
            WeatherRiskPanel(
              service: OperationsService(AppScope.of(context).local, AppScope.of(context).api.dio),
              fieldId: op.fieldId,
              type: op.type,
              date: _date,
            ),
            if (_error != null) ...[
              const SizedBox(height: 16),
              AppAlert(message: _error!, actionLabel: 'Tentar de novo', onAction: _saving ? null : _save),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _saving || _unchanged ? null : _save,
              child: _saving
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Reagendar'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _saving ? null : () => Navigator.of(context).pop(false),
              child: const Text('Cancelar'),
            ),
          ],
        ),
      ),
    );
  }
}

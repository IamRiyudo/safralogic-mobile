import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/area_limits.dart';
import '../../core/format.dart';
import '../../core/sync/engine/sync_coordinator.dart';
import '../../core/uuid.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/form_parts.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/surface.dart';
import '../agenda/models.dart';
import '../agenda/operation_style.dart';
import '../common/error_text.dart';
import '../cycles/decimal_input.dart';
import 'operation_draft.dart';
import 'operations_service.dart';
import 'option_sheet.dart';
import 'weather_risk_panel.dart';

/// Agendar ou editar uma operação, no padrão de seções numeradas com resumo e
/// "Faltam N itens" (`OperacaoFormDialog.tsx` do web). Cada tipo mostra só os
/// campos dele: colheita pede variedade, estimativa, umidade e destino; os
/// demais pedem produto e dosagem.
///
/// Sem [operation] cria; com [operation] edita (o talhão não muda). A criação
/// sai com `clientRequestId` gerado uma vez por formulário: grava no aparelho e
/// sobe depois, e reenviar não duplica.
class OperationFormPage extends StatefulWidget {
  const OperationFormPage({super.key, this.operation, this.fieldId, this.initialDate});

  final Operation? operation;

  /// Talhão já escolhido (aberto da ficha do talhão).
  final int? fieldId;

  /// Dia já preenchido (o dia tocado no calendário).
  final DateTime? initialDate;

  @override
  State<OperationFormPage> createState() => _OperationFormPageState();
}

class _OperationFormPageState extends State<OperationFormPage> {
  final _form = GlobalKey<FormState>();
  final _fieldKey = GlobalKey();
  final _whenKey = GlobalKey();
  final _area = TextEditingController();
  final _equipment = TextEditingController();
  final _operator = TextEditingController();
  final _product = TextEditingController();
  final _dosage = TextEditingController();
  final _variety = TextEditingController();
  final _yield = TextEditingController();
  final _moisture = TextEditingController();
  final _destination = TextEditingController();
  final _cost = TextEditingController();

  /// Uma chave por formulário: o reenvio depois de falha de rede é o mesmo pedido.
  final String _requestId = newUuid();

  OperationType _type = OperationType.planting;
  int? _farmId;
  int? _fieldId;
  DateTime? _date;
  String? _time;
  bool _started = false;
  String _initialArea = '';
  bool _attempted = false;
  bool _saving = false;
  bool _canLeave = false;
  String? _error;

  bool get _editing => widget.operation != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final op = widget.operation;
    final agenda = AppScope.of(context).agenda;
    if (op != null) {
      _type = op.type;
      _fieldId = op.fieldId;
      _date = dateOnly(op.date);
      _time = shortTime(op.time);
      _area.text = _asText(op.area);
      _equipment.text = op.equipment ?? '';
      _operator.text = op.operator ?? '';
      _product.text = op.productDescription ?? '';
      _dosage.text = op.dosage ?? '';
      _variety.text = op.cropVariety ?? '';
      _yield.text = _asText(op.estimatedYield);
      _moisture.text = _asText(op.grainMoisture);
      _destination.text = op.destination ?? '';
      _cost.text = decimalText(op.cost, 2);
    } else {
      _fieldId = widget.fieldId;
      _date = widget.initialDate == null ? null : dateOnly(widget.initialDate!);
    }
    final field = _fieldId == null ? null : agenda.field(_fieldId!);
    _farmId = field?.farmId;
    if (field != null && !_editing && _area.text.isEmpty) {
      // Sugestão: a área do talhão inteiro (continua editável).
      _area.text = _asText(field.area);
    }
    _initialArea = _area.text;
  }

  @override
  void dispose() {
    for (final c in [_area, _equipment, _operator, _product, _dosage, _variety, _yield, _moisture, _destination, _cost]) {
      c.dispose();
    }
    super.dispose();
  }

  static String _asText(double? v) =>
      v == null ? '' : formatNumber(v).replaceAll('.', '');

  static double? _parse(String v) {
    final t = v.trim().replaceAll(',', '.');
    return t.isEmpty ? null : double.tryParse(t);
  }

  Field? get _field => _fieldId == null ? null : AppScope.of(context).agenda.field(_fieldId!);

  List<String> get _missing => [
    if (_fieldId == null) 'o talhão',
    if (_date == null) 'a data',
    if (_time == null) 'o horário',
    if ((_parse(_area.text) ?? 0) <= 0) 'a área',
  ];

  /// Algo foi mexido: sair pede confirmação (o "oQueSePerde" do web).
  bool get _changed => _editing ? _dirtyEdit : _dirtyCreate;

  bool get _dirtyCreate =>
      _type != OperationType.planting ||
      _fieldId != widget.fieldId ||
      _date != (widget.initialDate == null ? null : dateOnly(widget.initialDate!)) ||
      _time != null ||
      _area.text != _initialArea ||
      [_equipment, _operator, _product, _dosage, _variety, _yield, _moisture, _destination, _cost]
          .any((c) => c.text.trim().isNotEmpty);

  bool get _dirtyEdit {
    final o = widget.operation!;
    return _type != o.type ||
        _date != dateOnly(o.date) ||
        _time != shortTime(o.time) ||
        _parse(_area.text) != o.area ||
        _equipment.text.trim() != (o.equipment ?? '') ||
        _operator.text.trim() != (o.operator ?? '') ||
        _product.text.trim() != (o.productDescription ?? '') ||
        _dosage.text.trim() != (o.dosage ?? '') ||
        _variety.text.trim() != (o.cropVariety ?? '') ||
        _parse(_yield.text) != o.estimatedYield ||
        _parse(_moisture.text) != o.grainMoisture ||
        _destination.text.trim() != (o.destination ?? '') ||
        readCost(_cost.text).value != o.cost;
  }

  void _touch() => setState(() {});

  Future<void> _pickFarm() async {
    final farms = AppScope.of(context).agenda.snapshot?.farms ?? const <Farm>[];
    final id = await showOptionSheet<int>(
      context,
      title: 'Fazenda',
      selected: _farmId,
      emptyMessage: 'Nenhuma fazenda cadastrada neste aparelho.',
      options: [
        for (final f in farms)
          SheetOption(value: f.id, title: f.name, subtitle: f.place.isEmpty ? null : f.place, icon: LucideIcons.house),
      ],
    );
    if (id == null || id == _farmId) return;
    setState(() {
      _farmId = id;
      _fieldId = null;
    });
  }

  Future<void> _pickField() async {
    final agenda = AppScope.of(context).agenda;
    final fields = (agenda.snapshot?.fields ?? const <Field>[]).where((f) => f.farmId == _farmId).toList();
    final id = await showOptionSheet<int>(
      context,
      title: 'Talhão',
      selected: _fieldId,
      emptyMessage: 'Esta fazenda ainda não tem talhão cadastrado.',
      options: [
        for (final f in fields)
          SheetOption(
            value: f.id,
            title: f.identification,
            subtitle: f.area == null ? null : '${formatNumber(f.area)} ha',
            icon: LucideIcons.landPlot,
          ),
      ],
    );
    if (id == null) return;
    setState(() {
      _fieldId = id;
      final area = agenda.field(id)?.area;
      if (_area.text.trim().isEmpty && area != null) _area.text = _asText(area);
    });
  }

  Future<void> _pickType() async {
    final t = await showOptionSheet<OperationType>(
      context,
      title: 'Tipo de operação',
      selected: _type,
      options: [
        for (final t in OperationType.values) SheetOption(value: t, title: t.label, icon: t.icon),
      ],
    );
    if (t != null) setState(() => _type = t);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final initial = _date ?? dateOnly(now);
    final d = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3, 12, 31),
    );
    if (d != null) setState(() => _date = dateOnly(d));
  }

  Future<void> _pickTime() async {
    final parts = (_time ?? '07:00').split(':');
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (t != null) {
      setState(() => _time = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
    }
  }

  String? _areaError(String v) {
    final n = _parse(v);
    if (n == null) return 'Digite a área da operação em hectares.';
    if (n <= 0) return 'A área precisa ser maior que zero.';
    if (n > maxAreaHectares) return maxAreaMessage;
    final limit = _field?.area;
    if (limit != null && n > limit) {
      return 'A área supera a do talhão (${formatNumber(limit)} ha).';
    }
    return null;
  }

  String? _optionalNumber(String v, {double? max}) {
    if (v.trim().isEmpty) return null;
    final n = _parse(v);
    if (n == null || n < 0) return 'Digite um número válido.';
    if (max != null && n > max) return 'O valor máximo é ${formatNumber(max)}.';
    return null;
  }

  void _scrollTo(GlobalKey key) {
    final target = key.currentContext;
    if (target != null) Scrollable.ensureVisible(target, duration: Duration.zero, alignment: 0.1);
  }

  Future<void> _save() async {
    setState(() => _attempted = true);
    final invalid = _form.currentState!.validateGranularly();
    if (_fieldId == null) return _scrollTo(_fieldKey);
    if (_date == null || _time == null) return _scrollTo(_whenKey);
    if (invalid.isNotEmpty) {
      // Leva a tela até o primeiro campo com erro, na ordem do formulário.
      Scrollable.ensureVisible(invalid.first.context, duration: Duration.zero, alignment: 0.1);
      return;
    }

    final scope = AppScope.of(context);
    final toast = AppToast.of(context);
    final navigator = Navigator.of(context);
    final draft = OperationDraft(
      fieldId: _fieldId!,
      cycleId: widget.operation?.cycleId,
      type: _type,
      date: _date!,
      time: _time!,
      area: _parse(_area.text)!,
      equipment: _equipment.text,
      operator: _operator.text,
      productDescription: _product.text,
      dosage: _dosage.text,
      cropVariety: _variety.text,
      estimatedYield: _parse(_yield.text),
      grainMoisture: _parse(_moisture.text),
      destination: _destination.text,
      cost: readCost(_cost.text).value,
      clearCost: readCost(_cost.text).isEmpty && widget.operation?.cost != null,
    );
    setState(() {
      _saving = true;
      _error = null;
    });
    final service = OperationsService(scope.local, scope.api.dio);
    try {
      if (_editing) {
        await service.update(widget.operation!.id, draft);
      } else {
        await service.create(draft, clientRequestId: _requestId);
      }
      if (scope.coordinator?.activity == SyncActivity.offline) {
        toast.show('Salvo no aparelho, será enviado quando houver sinal.', kind: ToastKind.warning);
      } else {
        toast.show(_editing ? 'Operação salva' : 'Operação agendada', description: _type.label);
      }
      _canLeave = true;
      navigator.pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = errorText(e, 'Não foi possível salvar a operação. Tente de novo.');
      });
    }
  }

  /// Sem sinal: grava o mesmo pedido (com a chave do formulário) na fila.
  Future<void> _askLeave() async {
    final leave = await showConfirmDialog(
      context,
      title: _editing ? 'Descartar as alterações?' : 'Descartar a operação?',
      message: _editing ? 'As alterações não salvas serão perdidas.' : 'O que você preencheu será perdido.',
      confirmLabel: 'Descartar',
      cancelLabel: 'Continuar editando',
      destructive: true,
    );
    if (!leave || !mounted) return;
    setState(() => _canLeave = true);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return PopScope(
      canPop: _canLeave || _saving || !_changed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _askLeave();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(_editing ? 'Editar operação' : 'Agendar operação')),
        body: Column(
          children: [
            Expanded(
              child: Form(
                key: _form,
                // Rolagem sem construção sob demanda: num ListView, o campo fora
                // da tela sai da árvore e o Form deixa de validá-lo.
                child: SingleChildScrollView(
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _typeAndField(),
                      const SizedBox(height: 24),
                      _when(),
                      const SizedBox(height: 24),
                      _execution(),
                      const SizedBox(height: 24),
                      _costSection(),
                      const SizedBox(height: 24),
                      _summary(),
                    ],
                  ),
                ),
              ),
            ),
            _footer(keyboard),
          ],
        ),
      ),
    );
  }

  Widget _body(List<Widget> children) => Padding(
    padding: const EdgeInsets.all(20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(height: 20),
          children[i],
        ],
      ],
    ),
  );

  Widget _labeled(String label, Widget child, {bool optional = false, String? error}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      FieldLabel(label, optional: optional),
      child,
      if (error != null) _InlineError(error),
    ],
  );

  Widget _typeAndField() {
    final agenda = AppScope.of(context).agenda;
    final farm = _farmId == null ? null : agenda.farm(_farmId!);
    final field = _field;
    final lockedField = _editing || widget.fieldId != null;
    final noField = _attempted && _fieldId == null;
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FormSection(number: 1, title: 'Tipo e talhão', description: 'Onde a operação acontece e o que será feito.'),
          _body([
            KeyedSubtree(
              key: _fieldKey,
              child: lockedField
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        DetailLine(label: 'Fazenda', value: farm?.name ?? 'Não encontrada neste aparelho'),
                        DetailLine(label: 'Talhão', value: field?.identification ?? 'Não encontrado neste aparelho'),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _labeled(
                          'Fazenda',
                          FieldBox(
                            text: farm?.name ?? 'Selecione a fazenda',
                            placeholder: farm == null,
                            icon: LucideIcons.chevronDown,
                            onTap: _pickFarm,
                          ),
                          error: noField && _farmId == null ? 'Escolha a fazenda e o talhão.' : null,
                        ),
                        const SizedBox(height: 20),
                        _labeled(
                          'Talhão',
                          FieldBox(
                            text: field?.identification ??
                                (_farmId == null ? 'Escolha a fazenda antes' : 'Selecione o talhão'),
                            placeholder: field == null,
                            icon: LucideIcons.chevronDown,
                            onTap: _farmId == null ? () {} : _pickField,
                          ),
                          error: noField && _farmId != null ? 'Escolha o talhão.' : null,
                        ),
                      ],
                    ),
            ),
            _labeled(
              'Tipo',
              FieldBox(text: _type.label, icon: LucideIcons.chevronDown, onTap: _pickType),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _when() {
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FormSection(number: 2, title: 'Quando', description: 'Dia e hora previstos; o risco do clima aparece conforme a escolha.'),
          _body([
            Column(
              key: _whenKey,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _labeled(
                  'Data',
                  FieldBox(
                    text: _date == null ? 'Escolha a data' : formatDate(_date!),
                    placeholder: _date == null,
                    icon: LucideIcons.calendar,
                    onTap: _pickDate,
                  ),
                  error: _attempted && _date == null ? 'Escolha a data da operação.' : null,
                ),
                const SizedBox(height: 20),
                _labeled(
                  'Horário',
                  FieldBox(
                    text: _time ?? 'Escolha o horário',
                    placeholder: _time == null,
                    icon: LucideIcons.clock,
                    onTap: _pickTime,
                  ),
                  error: _attempted && _time == null ? 'Escolha o horário da operação.' : null,
                ),
              ],
            ),
            WeatherRiskPanel(
              service: OperationsService(AppScope.of(context).local, AppScope.of(context).api.dio),
              fieldId: _fieldId,
              type: _type,
              date: _date,
            ),
          ]),
        ],
      ),
    );
  }

  Widget _text(String label, TextEditingController c, {bool optional = true, bool number = false, String? Function(String)? validator}) =>
      _labeled(
        label,
        AppTextField(
          controller: c,
          textCapitalization: number ? TextCapitalization.none : TextCapitalization.sentences,
          keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : null,
          inputFormatters: number ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))] : null,
          onChanged: (_) => _touch(),
          validator: validator,
        ),
        optional: optional,
      );

  Widget _execution() {
    final harvest = _type == OperationType.harvesting;
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FormSection(number: 3, title: 'Execução', description: 'Área, quem executa e o que será aplicado ou colhido.'),
          _body([
            _text('Área (ha)', _area, optional: false, number: true, validator: _areaError),
            _text('Equipamento', _equipment),
            _text('Operador', _operator),
            if (harvest) ...[
              _text('Variedade da cultura', _variety),
              _text('Estimativa (sc/ha)', _yield, number: true, validator: _optionalNumber),
              _text('Umidade dos grãos (%)', _moisture, number: true, validator: (v) => _optionalNumber(v, max: 100)),
              _text('Destino ou armazém', _destination),
            ] else ...[
              _text('Produto', _product),
              _text('Dosagem', _dosage),
            ],
          ]),
        ],
      ),
    );
  }

  /// Seção 4, opcional: o custo em reais ("1.234,50"). Em branco é "sem custo",
  /// nunca zero (`CampoCusto` do web, mesma dica e mesmo limite do servidor).
  Widget _costSection() {
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FormSection(
            number: 4,
            title: 'Custo',
            description: 'Quanto a operação custou, para fechar o custo da safra.',
          ),
          _body([
            _labeled(
              'Custo da operação (R\$)',
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppTextField(
                    controller: _cost,
                    hint: '0,00',
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                    onChanged: (_) => _touch(),
                    validator: (v) => readCost(v).error,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Serviço, combustível, mão de obra e máquina. Os insumos do estoque com preço entram sozinhos ao finalizar.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textoSecundario),
                  ),
                ],
              ),
              optional: true,
            ),
          ]),
        ],
      ),
    );
  }

  Widget _summary() {
    final agenda = AppScope.of(context).agenda;
    final farm = _farmId == null ? null : agenda.farm(_farmId!);
    final field = _field;
    final area = _parse(_area.text);
    final when = [
      if (_date != null) formatDate(_date!),
      if (_time != null) 'às $_time',
    ].join(' ');
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SurfaceTitle('Resumo da operação'),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DetailLine(label: 'Tipo', value: _type.label),
                DetailLine(
                  label: 'Talhão',
                  value: field == null
                      ? 'Escolha a fazenda e o talhão'
                      : [farm?.name, field.identification].whereType<String>().join(', '),
                ),
                DetailLine(label: 'Data e horário', value: when.isEmpty ? 'Escolha a data e o horário' : when),
                DetailLine(
                  label: 'Área',
                  value: area == null || area <= 0 ? 'Digite a área em hectares' : '${formatNumber(area)} ha',
                ),
                DetailLine(
                  label: 'Depois de salvar',
                  value: _editing
                      ? 'As mudanças valem na agenda e no talhão.'
                      : 'A operação entra na agenda e no talhão como pendente.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _footer(bool keyboard) {
    final texts = Theme.of(context).textTheme;
    final missing = _missing;
    final what = _editing ? 'salvar a operação' : 'agendar a operação';
    final text = missingStatus(missing, what);
    return Material(
      color: AppColors.cartao,
      shape: const Border(top: BorderSide(color: AppColors.divisoria)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, keyboard ? 8 : 12, 20, keyboard ? 8 : 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // O erro de salvar fica junto do botão que o causou, sempre à vista.
              if (_error != null) ...[
                AppAlert(
                  message: _error!,
                  actionLabel: 'Tentar de novo',
                  onAction: _saving ? null : _save,
                ),
                const SizedBox(height: 12),
              ],
              Semantics(
                liveRegion: true,
                child: Text(
                  text,
                  style: texts.bodySmall?.copyWith(
                    color: missing.isEmpty ? AppColors.sucessoForte : AppColors.textoSecundario,
                    fontWeight: missing.isEmpty ? FontWeight.w500 : FontWeight.w400,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('Salvar operação'),
              ),
              if (!keyboard) ...[
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: _saving ? null : () => Navigator.of(context).maybePop(),
                  child: const Text('Cancelar'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Erro de campo que não é texto digitado (fazenda, data, hora), no mesmo
/// desenho do [AppTextField]: ícone, vermelho forte e anunciado por leitor de tela.
class _InlineError extends StatelessWidget {
  const _InlineError(this.message);
  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Semantics(
        liveRegion: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Icon(LucideIcons.circleAlert, size: 14, color: AppColors.erroForte),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.erroForte,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

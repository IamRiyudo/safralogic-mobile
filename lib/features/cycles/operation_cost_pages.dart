import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/form_parts.dart';
import '../../core/widgets/surface.dart';
import '../agenda/models.dart';
import '../common/error_text.dart';
import '../registers/register_form_layout.dart';
import 'cycle_models.dart';
import 'decimal_input.dart';
import 'operation_cost_repository.dart';

const _costHint =
    'Serviço, combustível, mão de obra e máquina. Os insumos do estoque com preço entram sozinhos ao finalizar.';

/// Custo de uma operação (`CampoCusto` do web): em reais, "1.234,50". Em branco é
/// "sem custo", nunca zero. Devolve `true` ao fechar quando salvou.
class OperationCostFormPage extends StatefulWidget {
  const OperationCostFormPage({
    super.key,
    required this.operationId,
    required this.title,
    this.currentCost,
    this.repository,
  });

  final int operationId;

  /// Nome da operação ("Adubação"), mostrado no aviso de salvo.
  final String title;
  final double? currentCost;
  final OperationCostRepository? repository;

  @override
  State<OperationCostFormPage> createState() => _OperationCostFormPageState();
}

class _OperationCostFormPageState extends State<OperationCostFormPage> {
  final _form = GlobalKey<FormState>();
  late final _initial = decimalText(widget.currentCost, 2);
  late final _cost = TextEditingController(text: _initial);
  bool _saving = false;
  bool _saved = false;
  String? _error;

  @override
  void dispose() {
    _cost.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = widget.repository ?? OperationCostRepository(AppScope.of(context).local);
    final toast = AppToast.of(context);
    final navigator = Navigator.of(context);
    try {
      await repo.update(widget.operationId, readCost(_cost.text).value);
      if (!mounted) return;
      setState(() => _saved = true);
      toast.show('Custo salvo', description: widget.title);
      navigator.pop(true);
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = errorText(e, 'Não foi possível salvar o custo.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return RegisterFormLayout(
      title: 'Custo da operação',
      formKey: _form,
      missingItems: [if (widget.currentCost == null && _cost.text.trim().isEmpty) 'o custo'],
      purpose: 'salvar o custo',
      saveLabel: 'Salvar custo',
      onSave: _save,
      saving: _saving,
      dirty: !_saved && _cost.text != _initial,
      discardWhat: 'o custo digitado',
      error: _error,
      sections: [
        RegisterSection(
          number: 1,
          title: 'Custo',
          description: widget.title,
          children: [
            labeled(
              'Custo da operação (R\$)',
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppTextField(
                    controller: _cost,
                    hint: '0,00',
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    textInputAction: TextInputAction.done,
                    onChanged: (_) => setState(() {}),
                    validator: (v) => readCost(v).error,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _costHint,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textoSecundario),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// As operações da safra que ainda estão sem custo, cada uma com o seu campo e o
/// seu botão (`InformarCustoDialog` do web). A linha salva sai da lista. Funciona
/// sem sinal: lê e grava no aparelho.
class OperationCostListPage extends StatefulWidget {
  const OperationCostListPage({super.key, required this.cycle, this.repository});

  final Cycle cycle;
  final OperationCostRepository? repository;

  @override
  State<OperationCostListPage> createState() => _OperationCostListPageState();
}

class _OperationCostListPageState extends State<OperationCostListPage> {
  OperationCostRepository? _repo;
  List<Map<String, dynamic>>? _items;
  Object? _loadError;

  OperationCostRepository get _repository =>
      _repo ??= widget.repository ?? OperationCostRepository(AppScope.of(context).local);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_items == null && _loadError == null) _load();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final list = await _repository.withoutCost(fieldId: widget.cycle.fieldId, cycleId: widget.cycle.id);
      if (!mounted) return;
      setState(() => _items = list);
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() => _loadError = e);
    }
  }

  void _removed(int id) => setState(() => _items = _items!.where((o) => o['id'] != id).toList());

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final texts = Theme.of(context).textTheme;
    final Widget body;
    if (_loadError != null) {
      body = AppAlert(
        message: errorText(_loadError!, 'Não deu para carregar as operações sem custo.'),
        actionLabel: 'Tentar de novo',
        onAction: _load,
      );
    } else if (items == null) {
      body = const Surface(
        padding: EdgeInsets.all(16),
        child: Column(children: [Skeleton(height: 48), SizedBox(height: 12), Skeleton(height: 48)]),
      );
    } else if (items.isEmpty) {
      body = Surface(
        child: EmptyState(
          icon: LucideIcons.circleCheck,
          title: 'Todas as operações têm custo.',
          action: OutlinedButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Voltar ao resultado da safra'),
          ),
        ),
      );
    } else {
      body = Surface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SurfaceTitle('Operações sem custo'),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Digite o que cada operação custou em reais: serviço, combustível, mão de obra e máquina. '
                'Os insumos baixados do estoque com preço já entram sozinhos, não digite de novo.',
                style: texts.bodyMedium?.copyWith(color: AppColors.textoSecundario),
              ),
            ),
            for (final o in items)
              _CostRow(
                key: ValueKey(o['id']),
                operation: o,
                repository: _repository,
                onSaved: () => _removed(o['id'] as int),
              ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Informar custo das operações')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [body]),
    );
  }
}

class _CostRow extends StatefulWidget {
  const _CostRow({super.key, required this.operation, required this.repository, required this.onSaved});

  final Map<String, dynamic> operation;
  final OperationCostRepository repository;
  final VoidCallback onSaved;

  @override
  State<_CostRow> createState() => _CostRowState();
}

class _CostRowState extends State<_CostRow> {
  final _form = GlobalKey<FormState>();
  final _cost = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _cost.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final toast = AppToast.of(context);
    try {
      await widget.repository.update(widget.operation['id'] as int, readCost(_cost.text).value);
      toast.show('Custo salvo');
      widget.onSaved();
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = errorText(e, 'Não foi possível salvar o custo.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final o = widget.operation;
    final type = OperationType.parse(o['type']);
    final date = DateTime.tryParse('${o['date']}');
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.divisoria))),
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(type.label, style: texts.titleMedium),
            if (date != null)
              Text(formatDate(date), style: texts.bodySmall?.copyWith(color: AppColors.textoSecundario)),
            const SizedBox(height: 12),
            const FieldLabel('Custo da operação (R\$)'),
            AppTextField(
              controller: _cost,
              hint: '0,00',
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textInputAction: TextInputAction.done,
              validator: (v) {
                final r = readCost(v);
                return r.isEmpty ? 'Digite o custo em reais.' : r.error;
              },
            ),
            if (_error != null) FieldErrorText(_error!),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Salvar custo'),
            ),
          ],
        ),
      ),
    );
  }
}

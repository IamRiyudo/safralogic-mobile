import 'package:flutter/material.dart';

import '../../core/widgets/form_parts.dart';
import '../calculator/calculator_inputs.dart' show parseDecimal;
import '../common/error_text.dart';
import '../registers/register_form_layout.dart';
import 'stock_controller.dart';
import 'stock_models.dart';

/// Ajustar estoque (`AjusteDialog` do web): leva o saldo ao valor contado e a
/// diferença vira um lançamento com o motivo. Só online. Devolve `true` ao gravar.
class StockAdjustmentPage extends StatefulWidget {
  const StockAdjustmentPage({
    super.key,
    required this.item,
    required this.controller,
  });

  final StockItem item;
  final StockItemController controller;

  @override
  State<StockAdjustmentPage> createState() => _StockAdjustmentPageState();
}

class _StockAdjustmentPageState extends State<StockAdjustmentPage> {
  final _form = GlobalKey<FormState>();
  final _counted = TextEditingController();
  final _reason = TextEditingController();
  bool _saving = false;
  bool _saved = false;
  String? _error;

  String get _unit => widget.item.unit.label;

  @override
  void dispose() {
    _counted.dispose();
    _reason.dispose();
    super.dispose();
  }

  double? get _countedValue {
    final v = parseDecimal(_counted.text);
    return v == null || v < 0 ? null : v;
  }

  double? get _difference =>
      _countedValue == null ? null : _countedValue! - widget.item.balance;

  bool get _same => _difference != null && _difference!.abs() < 0.0005;

  List<String> get _missing => [
    if (_countedValue == null || _same) 'o saldo contado',
    if (_reason.text.trim().isEmpty) 'o motivo',
  ];

  String get _hint {
    final d = _difference;
    if (d == null || _same) {
      return 'O que você contou no depósito, não a diferença.';
    }
    return 'O estoque ${d > 0 ? 'ganha' : 'perde'} ${formatQuantity(d.abs())} $_unit.';
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.controller.adjust(
        countedBalance: _countedValue!,
        reason: _reason.text,
      );
      if (!mounted) return;
      setState(() => _saved = true);
      Navigator.of(context).pop(true);
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = errorText(e, 'Não foi possível ajustar o estoque.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return RegisterFormLayout(
      title: 'Ajustar estoque',
      formKey: _form,
      missingItems: _missing,
      purpose: 'registrar o ajuste',
      saveLabel: 'Registrar ajuste',
      onSave: _save,
      saving: _saving,
      dirty: !_saved && (_counted.text.isNotEmpty || _reason.text.isNotEmpty),
      discardWhat: 'o ajuste',
      error: _error,
      sections: [
        RegisterSection(
          number: 1,
          title: 'Quanto você contou',
          description: 'O saldo contado no depósito; a diferença para o sistema vira um lançamento.',
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                labeled(
                  'Saldo contado ($_unit)',
                  AppTextField(
                    key: const ValueKey('adjust-counted'),
                    controller: _counted,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) => setState(() {}),
                    validator: (v) {
                      if (_countedValue == null) {
                        return 'Digite o saldo contado, como 120 ou 12,5.';
                      }
                      if (_same) {
                        return 'O saldo contado é igual ao saldo do estoque; não há o que ajustar.';
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(height: 8),
                Text(_hint, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ],
        ),
        RegisterSection(
          number: 2,
          title: 'Por que ajustar',
          description:
              'O motivo fica no extrato do insumo, junto da diferença.',
          children: [
            labeled(
              'Motivo',
              AppTextField(
                key: const ValueKey('adjust-reason'),
                controller: _reason,
                onChanged: (_) => setState(() {}),
                validator: (v) =>
                    v.trim().isEmpty ? 'Diga o motivo do ajuste.' : null,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

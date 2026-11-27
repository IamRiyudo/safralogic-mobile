import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/format.dart';
import '../../core/widgets/form_parts.dart';
import '../calculator/calculator_inputs.dart' show parseDecimal;
import '../common/error_text.dart';
import '../registers/register_form_layout.dart';
import 'stock_controller.dart';
import 'stock_models.dart';

/// Registrar entrada (`EntradaDialog` do web): soma ao saldo e refaz o custo médio
/// ponderado. Só online: sem sinal, o erro diz isso e nada é gravado. Devolve
/// `true` ao fechar depois de gravar.
class StockEntryPage extends StatefulWidget {
  const StockEntryPage({
    super.key,
    required this.item,
    required this.controller,
  });

  final StockItem item;
  final StockItemController controller;

  @override
  State<StockEntryPage> createState() => _StockEntryPageState();
}

class _StockEntryPageState extends State<StockEntryPage> {
  final _form = GlobalKey<FormState>();
  final _quantity = TextEditingController();
  final _price = TextEditingController();
  final _note = TextEditingController();
  DateTime _date = dateOnly(DateTime.now());
  bool _saving = false;
  bool _saved = false;
  String? _error;

  String get _unit => widget.item.unit.label;

  @override
  void dispose() {
    _quantity.dispose();
    _price.dispose();
    _note.dispose();
    super.dispose();
  }

  double? get _quantityValue {
    final v = parseDecimal(_quantity.text);
    return v == null || v <= 0 ? null : v;
  }

  double? get _priceValue {
    final v = parseDecimal(_price.text);
    return v == null || v < 0 ? null : v;
  }

  bool get _dateOk => !_date.isAfter(dateOnly(DateTime.now()));

  List<String> get _missing => [
    if (_quantityValue == null) 'a quantidade',
    if (_priceValue == null) 'o preço',
    if (!_dateOk) 'a data',
  ];

  Future<void> _pickDate() async {
    final today = dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _date.isAfter(today) ? today : _date,
      firstDate: DateTime(today.year - 5),
      lastDate: today,
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate() || !_dateOk) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.controller.registerEntry(
        quantity: _quantityValue!,
        unitCost: _priceValue!,
        date: _date,
        note: _note.text,
      );
      if (!mounted) return;
      setState(() => _saved = true);
      Navigator.of(context).pop(true);
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = errorText(e, 'Não foi possível registrar a entrada.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return RegisterFormLayout(
      title: 'Registrar entrada',
      formKey: _form,
      missingItems: _missing,
      purpose: 'registrar a entrada',
      saveLabel: 'Registrar entrada',
      onSave: _save,
      saving: _saving,
      dirty:
          !_saved &&
          (_quantity.text.isNotEmpty ||
              _price.text.isNotEmpty ||
              _note.text.isNotEmpty),
      discardWhat: 'a entrada',
      error: _error,
      sections: [
        RegisterSection(
          number: 1,
          title: 'O que entrou',
          description: 'Quanto chegou e quanto custou cada unidade; o custo médio do insumo é refeito com isso.',
          children: [
            labeled(
              'Quantidade ($_unit)',
              AppTextField(
                key: const ValueKey('entry-quantity'),
                controller: _quantity,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() {}),
                validator: (v) => _quantityValue == null
                    ? 'Digite a quantidade comprada.'
                    : null,
              ),
            ),
            labeled(
              'Preço de cada $_unit (R\$)',
              AppTextField(
                key: const ValueKey('entry-price'),
                controller: _price,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() {}),
                validator: (v) => _priceValue == null
                    ? 'Digite o preço de cada $_unit.'
                    : null,
              ),
            ),
          ],
        ),
        RegisterSection(
          number: 2,
          title: 'Quando comprou',
          description: 'A data da compra, até hoje.',
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const FieldLabel('Data da compra'),
                FieldBox(
                  text: formatDate(_date),
                  icon: LucideIcons.calendar,
                  onTap: _pickDate,
                ),
                if (!_dateOk)
                  const FieldErrorText('Escolha a data da compra, até hoje.'),
              ],
            ),
          ],
        ),
        RegisterSection(
          number: 3,
          title: 'Alguma observação',
          description: 'Nota fiscal, fornecedor ou qualquer detalhe que ajude a lembrar.',
          optional: true,
          children: [
            labeled(
              'Observação',
              AppTextField(
                key: const ValueKey('entry-note'),
                controller: _note,
                onChanged: (_) => setState(() {}),
                validator: (v) =>
                    v.length > 255 ? 'Use no máximo 255 caracteres.' : null,
              ),
              optional: true,
            ),
          ],
        ),
      ],
    );
  }
}

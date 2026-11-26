import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/form_parts.dart';
import '../common/error_text.dart';
import '../registers/register_form_layout.dart';
import 'cycle_models.dart';
import 'cycles_repository.dart';
import 'decimal_input.dart';

/// Preço esperado da saca, digitado antes da colheita para dar o ponto de
/// equilíbrio da safra em andamento (`PrecoEsperadoDialog` do web). Com preço
/// já informado, dá para corrigir ou apagar; apagar é salvar em branco.
/// Devolve `true` ao fechar quando salvou.
class ExpectedPricePage extends StatefulWidget {
  const ExpectedPricePage({super.key, required this.cycle, this.repository});

  final Cycle cycle;
  final CyclesRepository? repository;

  @override
  State<ExpectedPricePage> createState() => _ExpectedPricePageState();
}

class _ExpectedPricePageState extends State<ExpectedPricePage> {
  final _form = GlobalKey<FormState>();
  late final _initial = decimalText(widget.cycle.expectedSalePricePerBag, 2);
  late final _price = TextEditingController(text: _initial);

  bool _saving = false;
  bool _saved = false;
  String? _error;

  double? get _current => widget.cycle.expectedSalePricePerBag;

  @override
  void dispose() {
    _price.dispose();
    super.dispose();
  }

  Future<void> _save(double? price) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = widget.repository ?? CyclesRepository(AppScope.of(context).local);
    final toast = AppToast.of(context);
    final navigator = Navigator.of(context);
    try {
      await repo.changeExpectedPrice(widget.cycle.id, price);
      if (!mounted) return;
      setState(() => _saved = true);
      toast.show(price == null ? 'Preço esperado apagado' : 'Preço esperado salvo', description: widget.cycle.name);
      navigator.pop(true);
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = errorText(e, 'Não foi possível salvar o preço esperado. Tente de novo.');
      });
    }
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    _save(readExpectedPrice(_price.text).value);
  }

  @override
  Widget build(BuildContext context) {
    final current = _current;
    final texts = Theme.of(context).textTheme;
    return RegisterFormLayout(
      title: current != null ? 'Alterar preço esperado' : 'Informar preço esperado',
      formKey: _form,
      missingItems: [if (current == null && _price.text.trim().isEmpty) 'o preço'],
      purpose: 'salvar o preço',
      saveLabel: 'Salvar preço',
      onSave: _submit,
      saving: _saving,
      dirty: !_saved && _price.text != _initial,
      discardWhat: 'o preço digitado',
      error: _error,
      sections: [
        RegisterSection(
          number: 1,
          title: 'Preço esperado',
          description: widget.cycle.name,
          children: [
            labeled(
              'Preço esperado da saca (R\$)',
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppTextField(
                    controller: _price,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    textInputAction: TextInputAction.done,
                    onChanged: (_) => setState(() {}),
                    validator: (v) => readExpectedPrice(v).error,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Dá o ponto de equilíbrio antes da colheita. Com a colheita lançada, vale o preço dela.',
                    style: texts.bodySmall?.copyWith(color: AppColors.textoSecundario),
                  ),
                ],
              ),
            ),
            if (current != null) ...[
              Text('Preço informado hoje: ${formatMoney(current)}', style: texts.bodyMedium),
              OutlinedButton(
                onPressed: _saving ? null : () => _save(null),
                child: const Text('Apagar preço esperado'),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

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

/// Lançar ou corrigir a colheita da safra (`ColheitaFormDialog` do web): sacas,
/// área colhida e preço da saca. Grava no aparelho e sobe depois. Devolve `true`
/// ao fechar quando salvou.
class HarvestFormPage extends StatefulWidget {
  const HarvestFormPage({super.key, required this.cycle, this.fieldArea, this.repository});

  final Cycle cycle;

  /// Área do talhão em hectares: a colheita não pode passar dela (o servidor também confere).
  final double? fieldArea;
  final CyclesRepository? repository;

  @override
  State<HarvestFormPage> createState() => _HarvestFormPageState();
}

class _HarvestFormPageState extends State<HarvestFormPage> {
  final _form = GlobalKey<FormState>();
  late final _initialBags = decimalText(widget.cycle.harvestedBags, 2);
  late final _initialArea = decimalText(widget.cycle.harvestedAreaHectares, 4);
  late final _initialPrice = decimalText(widget.cycle.salePricePerBag, 2);
  late final _bags = TextEditingController(text: _initialBags);
  late final _area = TextEditingController(text: _initialArea);
  late final _price = TextEditingController(text: _initialPrice);

  bool _saving = false;
  bool _saved = false;
  String? _error;

  bool get _correcting => widget.cycle.harvestedBags != null;

  @override
  void dispose() {
    _bags.dispose();
    _area.dispose();
    _price.dispose();
    super.dispose();
  }

  bool get _dirty =>
      !_saved && (_bags.text != _initialBags || _area.text != _initialArea || _price.text != _initialPrice);

  List<String> get _missing => [if (readHarvestBags(_bags.text).value == null) 'as sacas colhidas'];

  String? _bagsError(String v) {
    final r = readHarvestBags(v);
    return r.isEmpty ? 'Informe as sacas colhidas.' : r.error;
  }

  String? _areaError(String v) {
    final r = readHarvestArea(v);
    final area = r.value;
    final field = widget.fieldArea;
    if (area != null && field != null && area > field) {
      return 'A área colhida não pode ser maior que a do talhão (${formatNumber(field)} ha).';
    }
    return r.error;
  }

  String? _priceError(String v) => readSalePrice(v).error;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = widget.repository ?? CyclesRepository(AppScope.of(context).local);
    final toast = AppToast.of(context);
    final navigator = Navigator.of(context);
    try {
      await repo.recordHarvest(
        widget.cycle.id,
        bags: readHarvestBags(_bags.text).value!,
        areaHectares: readHarvestArea(_area.text).value,
        salePricePerBag: readSalePrice(_price.text).value,
      );
      if (!mounted) return;
      setState(() => _saved = true);
      toast.show('Colheita salva', description: widget.cycle.name);
      navigator.pop(true);
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = errorText(e, 'Não foi possível salvar a colheita.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    const decimal = TextInputType.numberWithOptions(decimal: true);
    return RegisterFormLayout(
      title: _correcting ? 'Corrigir colheita' : 'Lançar colheita',
      formKey: _form,
      missingItems: _missing,
      purpose: _correcting ? 'salvar a correção' : 'lançar a colheita',
      saveLabel: 'Salvar colheita',
      onSave: _save,
      saving: _saving,
      dirty: _dirty,
      discardWhat: 'a colheita',
      error: _error,
      sections: [
        RegisterSection(
          number: 1,
          title: 'Colheita',
          description: 'Quanto saiu do talhão e de que parte dele. É a base do resultado da safra.',
          children: [
            labeled(
              'Sacas colhidas',
              AppTextField(
                controller: _bags,
                keyboardType: decimal,
                textInputAction: TextInputAction.next,
                onChanged: (_) => setState(() {}),
                validator: _bagsError,
              ),
            ),
            labeled(
              'Área colhida (ha)',
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppTextField(
                    controller: _area,
                    keyboardType: decimal,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => setState(() {}),
                    validator: _areaError,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Vazio usa a área do talhão.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textoSecundario),
                  ),
                ],
              ),
              optional: true,
            ),
          ],
        ),
        RegisterSection(
          number: 2,
          title: 'Venda',
          description: 'O preço da saca, para calcular a receita e o lucro da safra.',
          optional: true,
          children: [
            labeled(
              'Preço da saca (R\$)',
              AppTextField(
                controller: _price,
                keyboardType: decimal,
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() {}),
                validator: _priceError,
              ),
              optional: true,
            ),
          ],
        ),
      ],
    );
  }
}

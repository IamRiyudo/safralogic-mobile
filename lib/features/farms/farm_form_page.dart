import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/form_parts.dart';
import '../common/error_text.dart';
import '../producers/producer_models.dart';
import '../producers/producers_repository.dart';
import '../registers/entity_picker_page.dart';
import '../registers/register_form_layout.dart';
import 'farm_models.dart';
import 'farms_repository.dart';

/// Cadastrar ou editar fazenda (`FazendaFormDialog` do web). [fixedProducer]
/// trava o dono quando a tela abre pela ficha do produtor; na edição o dono
/// nunca troca. Devolve a [FarmDetails] salva ao fechar.
class FarmFormPage extends StatefulWidget {
  const FarmFormPage({super.key, this.farm, this.fixedProducer, this.farms, this.producers});

  final FarmDetails? farm;
  final Producer? fixedProducer;
  final FarmsRepository? farms;
  final ProducersRepository? producers;

  @override
  State<FarmFormPage> createState() => _FarmFormPageState();
}

class _FarmFormPageState extends State<FarmFormPage> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.farm?.name);
  late final _city = TextEditingController(text: widget.farm?.city);
  late final _state = TextEditingController(text: widget.farm?.state);
  late Producer? _producer = widget.fixedProducer;

  bool _saving = false;
  bool _saved = false;
  bool _tried = false;
  String? _error;

  bool get _editing => widget.farm != null;
  bool get _needsProducer => !_editing && widget.fixedProducer == null;

  @override
  void dispose() {
    _name.dispose();
    _city.dispose();
    _state.dispose();
    super.dispose();
  }

  bool get _stateOk => RegExp(r'^[A-Za-z]{2}$').hasMatch(_state.text.trim());

  bool get _dirty =>
      !_saved &&
      (_name.text.trim() != (widget.farm?.name ?? '') ||
          _city.text.trim() != (widget.farm?.city ?? '') ||
          _state.text.trim() != (widget.farm?.state ?? '') ||
          (_needsProducer && _producer != null));

  List<String> get _missing => [
        if (_needsProducer && _producer == null) 'o produtor',
        if (_name.text.trim().length < 2) 'o nome',
        if (_city.text.trim().length < 2) 'a cidade',
        if (!_stateOk) 'a UF',
      ];

  Future<void> _pickProducer() async {
    final repo = widget.producers ?? ProducersRepository(dio: AppScope.of(context).api.dio);
    final picked = await Navigator.of(context).push<Producer>(
      MaterialPageRoute(
        builder: (_) => EntityPickerPage<Producer>(
          title: 'Escolher produtor',
          searchLabel: 'Buscar produtor',
          noun: 'produtores',
          emptyMessage: 'Cadastre o produtor primeiro; a fazenda pertence a ele.',
          loaderFor: (q) => repo.loader(query: q),
          titleOf: (p) => p.name,
          subtitleOf: (p) => p.email,
        ),
      ),
    );
    if (picked != null) setState(() => _producer = picked);
  }

  Future<void> _save() async {
    setState(() => _tried = true);
    final valid = _form.currentState!.validate();
    if (!valid || (_needsProducer && _producer == null)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = widget.farms ?? FarmsRepository(dio: AppScope.of(context).api.dio);
    final toast = AppToast.of(context);
    try {
      final saved = await repo.save(
        id: widget.farm?.id,
        name: _name.text,
        city: _city.text,
        state: _state.text,
        producerId: _producer?.id,
      );
      if (!mounted) return;
      setState(() => _saved = true);
      toast.show('Fazenda salva', description: saved.name);
      Navigator.of(context).pop(saved);
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = errorText(e, 'Não foi possível salvar a fazenda.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return RegisterFormLayout(
      title: _editing ? 'Editar fazenda' : 'Cadastrar fazenda',
      formKey: _form,
      missingItems: _missing,
      purpose: 'salvar a fazenda',
      saveLabel: 'Salvar fazenda',
      onSave: _save,
      saving: _saving,
      dirty: _dirty,
      discardWhat: _editing ? 'as alterações' : 'o cadastro',
      error: _error,
      sections: [
        RegisterSection(
          number: 1,
          title: 'Produtor e nome',
          description: 'O dono da fazenda e o nome com que ela aparece nas listas e nos relatórios.',
          children: [
            if (_needsProducer) _producerField(),
            labeled(
              'Nome',
              AppTextField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                onChanged: (_) => setState(() {}),
                validator: (v) {
                  final t = v.trim();
                  if (t.length < 2) return 'Digite o nome da fazenda (pelo menos 2 letras).';
                  if (t.length > 100) return 'Use no máximo 100 caracteres.';
                  return null;
                },
              ),
            ),
          ],
        ),
        RegisterSection(
          number: 2,
          title: 'Onde fica',
          description: 'Cidade e estado onde a fazenda fica, para localizá-la na lista e nos relatórios.',
          children: [
            labeled(
              'Cidade',
              AppTextField(
                controller: _city,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                onChanged: (_) => setState(() {}),
                validator: (v) {
                  final t = v.trim();
                  if (t.length < 2) return 'Digite a cidade onde fica a fazenda.';
                  if (t.length > 100) return 'Use no máximo 100 caracteres.';
                  return null;
                },
              ),
            ),
            labeled(
              'UF',
              AppTextField(
                controller: _state,
                hint: 'GO',
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.done,
                inputFormatters: [
                  LengthLimitingTextInputFormatter(2),
                  FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z]')),
                  TextInputFormatter.withFunction(
                    (old, value) => value.copyWith(text: value.text.toUpperCase()),
                  ),
                ],
                onChanged: (_) => setState(() {}),
                validator: (v) =>
                    RegExp(r'^[A-Za-z]{2}$').hasMatch(v.trim()) ? null : 'Digite a sigla do estado com 2 letras, como GO.',
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _producerField() {
    final showError = _tried && _producer == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FieldLabel('Produtor'),
        FieldBox(
          text: _producer?.name ?? 'Escolher produtor',
          placeholder: _producer == null,
          icon: LucideIcons.chevronRight,
          onTap: _pickProducer,
        ),
        if (showError)
          Padding(
            padding: const EdgeInsets.only(top: 8),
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
                    'Escolha o produtor dono da fazenda.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.erroForte,
                          fontWeight: FontWeight.w500,
                        ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

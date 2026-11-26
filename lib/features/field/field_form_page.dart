import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/area_limits.dart';
import '../../core/theme/app_colors.dart';
import '../../core/uuid.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/form_parts.dart';
import '../agenda/models.dart';
import '../common/error_text.dart';
import '../farms/farm_models.dart';
import '../farms/farms_repository.dart';
import '../registers/entity_picker_page.dart';
import '../registers/register_form_layout.dart';
import 'field_repository.dart';

/// "12,5" ou "12.5" -> 12.5; nulo se não for número.
double? parseArea(String raw) => double.tryParse(raw.trim().replaceAll(',', '.'));

/// Cadastrar ou editar talhão (`TalhaoFormDialog` do web). [fixedFarm] trava a
/// fazenda quando a tela abre pela ficha dela; na edição a fazenda não muda.
/// Devolve o [Field] salvo ao fechar.
class FieldFormPage extends StatefulWidget {
  const FieldFormPage({super.key, this.field, this.fixedFarm, this.repository, this.farms});

  final Field? field;
  final FarmDetails? fixedFarm;
  final FieldRepository? repository;
  final FarmsRepository? farms;

  @override
  State<FieldFormPage> createState() => _FieldFormPageState();
}

class _FieldFormPageState extends State<FieldFormPage> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.field?.identification);
  late final _area = TextEditingController(
    text: widget.field?.area == null ? '' : '${widget.field!.area}'.replaceAll('.', ','),
  );
  late final _soil = TextEditingController(text: widget.field?.soilType);
  late final _crop = TextEditingController(text: widget.field?.currentCrop);
  late FarmDetails? _farm = widget.fixedFarm;

  /// Uma chave por formulário: reenviar o mesmo cadastro nunca duplica o talhão.
  final _requestId = newUuid();

  bool _saving = false;
  bool _saved = false;
  bool _tried = false;
  String? _error;

  bool get _editing => widget.field != null;
  bool get _needsFarm => !_editing && widget.fixedFarm == null;

  @override
  void dispose() {
    _name.dispose();
    _area.dispose();
    _soil.dispose();
    _crop.dispose();
    super.dispose();
  }

  bool get _areaOk {
    final n = parseArea(_area.text) ?? 0;
    return n >= 0.01 && n <= maxAreaHectares;
  }

  bool get _dirty {
    if (_saved) return false;
    final f = widget.field;
    final areaText = f?.area == null ? '' : '${f!.area}'.replaceAll('.', ',');
    return _name.text.trim() != (f?.identification ?? '') ||
        _area.text.trim() != areaText ||
        _soil.text.trim() != (f?.soilType ?? '') ||
        _crop.text.trim() != (f?.currentCrop ?? '') ||
        (_needsFarm && _farm != null);
  }

  List<String> get _missing => [
        if (_needsFarm && _farm == null) 'a fazenda',
        if (_name.text.trim().isEmpty) 'o nome',
        if (!_areaOk) 'a área',
        if (_soil.text.trim().isEmpty) 'o tipo de solo',
      ];

  Future<void> _pickFarm() async {
    final repo = widget.farms ?? FarmsRepository(AppScope.of(context).local);
    final picked = await Navigator.of(context).push<FarmDetails>(
      MaterialPageRoute(
        builder: (_) => EntityPickerPage<FarmDetails>(
          title: 'Escolher fazenda',
          noun: 'fazendas',
          emptyMessage: 'Cadastre a fazenda primeiro; o talhão fica dentro dela.',
          loaderFor: (_) => repo.loader(),
          titleOf: (f) => f.name,
          subtitleOf: (f) => f.place,
        ),
      ),
    );
    if (picked != null) setState(() => _farm = picked);
  }

  Future<void> _save() async {
    setState(() => _tried = true);
    final valid = _form.currentState!.validate();
    if (!valid || (_needsFarm && _farm == null)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = widget.repository ?? FieldRepository(AppScope.of(context).local);
    final toast = AppToast.of(context);
    try {
      final saved = await repo.save(
        id: widget.field?.id,
        farmId: _farm?.id,
        identification: _name.text,
        area: parseArea(_area.text)!,
        soilType: _soil.text,
        crop: _crop.text,
        clientRequestId: _requestId,
      );
      if (!mounted) return;
      setState(() => _saved = true);
      toast.show('Talhão salvo', description: saved.identification);
      Navigator.of(context).pop(saved);
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = errorText(e, 'Não foi possível salvar o talhão.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return RegisterFormLayout(
      title: _editing ? 'Editar talhão' : 'Cadastrar talhão',
      formKey: _form,
      missingItems: _missing,
      purpose: 'salvar o talhão',
      saveLabel: 'Salvar talhão',
      onSave: _save,
      saving: _saving,
      dirty: _dirty,
      discardWhat: _editing ? 'as alterações' : 'o cadastro',
      error: _error,
      sections: [
        RegisterSection(
          number: 1,
          title: 'Fazenda e nome',
          description: 'A fazenda onde o talhão fica e o nome com que ele aparece nas listas.',
          children: [
            if (_needsFarm) _farmField(),
            labeled(
              'Nome do talhão',
              AppTextField(
                controller: _name,
                hint: 'Talhão 12',
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                onChanged: (_) => setState(() {}),
                validator: (v) {
                  final t = v.trim();
                  if (t.isEmpty) return 'Dê um nome ao talhão, como "Talhão 12" ou "Pivô 1".';
                  if (t.length > 100) return 'Use no máximo 100 caracteres.';
                  return null;
                },
              ),
            ),
          ],
        ),
        RegisterSection(
          number: 2,
          title: 'Área e solo',
          description: 'O tamanho em hectares e o tipo de solo, que alimentam os cálculos.',
          children: [
            labeled(
              'Área (ha)',
              AppTextField(
                controller: _area,
                hint: '150,5',
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textInputAction: TextInputAction.next,
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                onChanged: (_) => setState(() {}),
                validator: (v) {
                  final n = parseArea(v);
                  if (n == null) return 'Digite a área do talhão em hectares.';
                  if (n < 0.01) return 'A área precisa ser maior que zero.';
                  if (n > maxAreaHectares) return maxAreaMessage;
                  return null;
                },
              ),
            ),
            labeled(
              'Tipo de solo',
              AppTextField(
                controller: _soil,
                hint: 'Argiloso',
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                onChanged: (_) => setState(() {}),
                validator: (v) => v.trim().isEmpty ? 'Digite o tipo de solo.' : null,
              ),
            ),
          ],
        ),
        RegisterSection(
          number: 3,
          title: 'Cultura',
          description: 'O que está plantado agora.',
          optional: true,
          children: [
            labeled(
              'Cultura atual',
              AppTextField(
                controller: _crop,
                hint: 'Soja',
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() {}),
              ),
              optional: true,
            ),
          ],
        ),
      ],
    );
  }

  Widget _farmField() {
    final showError = _tried && _farm == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FieldLabel('Fazenda'),
        FieldBox(
          text: _farm == null ? 'Escolher fazenda' : '${_farm!.name}, ${_farm!.place}',
          placeholder: _farm == null,
          icon: LucideIcons.chevronRight,
          onTap: _pickFarm,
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
                    'Escolha a fazenda do talhão.',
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

/// Abre o formulário de talhão e, se salvou, atualiza o que o app guarda
/// (agenda e talhões) para a lista e a ficha já mostrarem o novo valor.
/// Devolve o talhão salvo, ou nulo se a pessoa saiu sem salvar.
Future<Field?> openFieldForm(
  BuildContext context, {
  Field? field,
  FarmDetails? fixedFarm,
}) async {
  final saved = await Navigator.of(context).push<Field>(
    MaterialPageRoute(builder: (_) => FieldFormPage(field: field, fixedFarm: fixedFarm)),
  );
  return saved;
}

/// Pergunta, exclui o talhão e atualiza a agenda. Falha do servidor (inclusive
/// 404 ou 403) aparece escrita num aviso, nunca some. Devolve `true` se excluiu.
Future<bool> deleteFieldWithConfirm(
  BuildContext context,
  Field field, {
  FieldRepository? repository,
}) async {
  final repo = repository ?? FieldRepository(AppScope.of(context).local);
  final ok = await showConfirmDialog(
    context,
    title: 'Excluir talhão',
    message:
        'Excluir ${field.identification} apaga também as visitas, as operações e as análises de solo dele. Não dá para desfazer.',
    confirmLabel: 'Excluir talhão',
    destructive: true,
  );
  if (!ok || !context.mounted) return false;
  final toast = AppToast.of(context);
  try {
    await repo.delete(field.id);
  } on Exception catch (e) {
    if (!context.mounted) return false;
    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Não foi possível excluir'),
        content: AppAlert(message: errorText(e, 'Não foi possível excluir o talhão.')),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(),
            style: OutlinedButton.styleFrom(minimumSize: const Size(44, 44)),
            child: const Text('Entendi'),
          ),
        ],
      ),
    );
    return false;
  }
  toast.show('Talhão excluído', description: field.identification);
  return true;
}

/// Editar e excluir na barra da ficha do talhão. Excluir fecha a ficha.
class FieldActionButtons extends StatelessWidget {
  const FieldActionButtons({super.key, required this.field});

  final Field field;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Editar talhão',
          icon: const Icon(LucideIcons.pencil, size: 20),
          onPressed: () => openFieldForm(context, field: field),
        ),
        IconButton(
          tooltip: 'Excluir talhão',
          icon: const Icon(LucideIcons.trash2, size: 20),
          onPressed: () async {
            final navigator = Navigator.of(context);
            if (await deleteFieldWithConfirm(context, field)) navigator.pop();
          },
        ),
      ],
    );
  }
}

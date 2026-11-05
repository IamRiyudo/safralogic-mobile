import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radii.dart';
import '../../core/uuid.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/form_parts.dart';
import '../../core/widgets/surface.dart';
import '../agenda/models.dart';
import '../common/error_text.dart';
import 'library_repository.dart';
import 'library_types.dart';

/// Cadastrar ou editar um item da biblioteca (`ItemBibliotecaFormDialog` do
/// web): o tipo e o nome. Fecha devolvendo o [LibraryItem] salvo.
class LibraryItemPage extends StatefulWidget {
  const LibraryItemPage({super.key, required this.repository, this.item});

  final LibraryRepository repository;

  /// Presente = edição; ausente = cadastro.
  final LibraryItem? item;

  @override
  State<LibraryItemPage> createState() => _LibraryItemPageState();
}

class _LibraryItemPageState extends State<LibraryItemPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name = TextEditingController(text: widget.item?.name ?? '');
  late LibraryType _type = _initialType;
  bool _saving = false;
  String? _error;

  /// Uma chave por formulário: salvar duas vezes não cria dois itens.
  final String _requestId = newUuid();

  bool get _editing => widget.item != null;

  LibraryType get _initialType => LibraryType.fromWire(widget.item?.type) ?? LibraryType.pest;

  /// Nome ou tipo mexidos: sair pede confirmação.
  bool get _dirty => _name.text.trim() != (widget.item?.name ?? '') || _type != _initialType;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  static String? validateName(String value) {
    final text = value.trim();
    if (text.isEmpty) return 'Digite o nome da praga, doença ou deficiência.';
    if (text.length > 255) return 'Use no máximo 255 caracteres.';
    return null;
  }

  Future<void> _save() async {
    if (_saving) return;
    final invalid = _formKey.currentState!.validateGranularly();
    if (invalid.isNotEmpty) {
      Scrollable.ensureVisible(invalid.first.context, duration: Duration.zero, alignment: 0.1);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final toast = AppToast.of(context);
    try {
      final saved = _editing
          ? await widget.repository.update(widget.item!.id, name: _name.text, type: _type)
          : await widget.repository.create(
              name: _name.text,
              type: _type,
              clientRequestId: _requestId,
            );
      if (!mounted) return;
      toast.show('Item salvo', description: saved.name);
      Navigator.of(context).pop(saved);
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = errorText(e, 'Não foi possível salvar o item.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return DiscardGuard(
      dirty: _dirty && !_saving,
      what: _editing ? 'as alterações' : 'o item',
      child: Scaffold(
        appBar: AppBar(title: Text(_editing ? 'Editar item' : 'Cadastrar item')),
        body: Form(
          key: _formKey,
          // Rolagem sem construção sob demanda: num ListView, o campo fora da
          // tela sai da árvore e o Form deixa de validá-lo.
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_error != null) ...[
                  FormErrorAlert(message: _error!),
                  const SizedBox(height: 16),
                ],
                Surface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const FormSection(
                        number: 1,
                        title: 'O que é',
                        description: 'O tipo define onde o item aparece no diagnóstico.',
                      ),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final t in LibraryType.values)
                              TypeChoice(
                                label: t.label,
                                selected: t == _type,
                                onTap: () => setState(() => _type = t),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Surface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const FormSection(
                        number: 2,
                        title: 'Como se chama',
                        description: 'O nome como o técnico procura o item em campo.',
                      ),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const FieldLabel('Nome'),
                            AppTextField(
                              controller: _name,
                              validator: validateName,
                            onChanged: (_) => setState(() {}),
                              textCapitalization: TextCapitalization.sentences,
                              textInputAction: TextInputAction.done,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: Material(
          color: AppColors.cartao,
          child: Container(
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.divisoria))),
            padding: const EdgeInsets.all(16),
            child: SafeArea(
              top: false,
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Salvando…' : 'Salvar item'),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Opção de escolha única (tipo do item, filtro da lista): 44 px, raio de
/// botão, selecionada com fundo da marca e texto escrito, nunca só cor.
class TypeChoice extends StatelessWidget {
  const TypeChoice({super.key, required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadii.button);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.marcaClara : AppColors.cartao,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: selected ? AppColors.marca : AppColors.bordaDeCampo),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            alignment: Alignment.center,
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: selected ? AppColors.marcaEscura : AppColors.texto,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
            ),
          ),
        ),
      ),
    );
  }
}

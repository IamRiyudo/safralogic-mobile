import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_scope.dart';
import '../../core/uuid.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/form_parts.dart';
import '../common/error_text.dart';
import '../registers/register_form_layout.dart';
import 'producer_models.dart';
import 'producers_repository.dart';

final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

/// Cadastrar ou editar produtor (`ProdutorFormDialog` do web). O documento só
/// é pedido na criação: o servidor o guarda em hash e não há como mostrá-lo.
/// Devolve o [Producer] salvo ao fechar.
class ProducerFormPage extends StatefulWidget {
  const ProducerFormPage({
    super.key,
    this.producer,
    this.repository,
    this.unsentDocument,
  });

  /// Presente = edição.
  final Producer? producer;
  final ProducersRepository? repository;

  /// CPF ou CNPJ de um cadastro que ainda não subiu: só nesse caso a edição mostra
  /// o campo, porque depois disso o servidor guarda apenas o hash.
  final String? unsentDocument;

  @override
  State<ProducerFormPage> createState() => _ProducerFormPageState();
}

class _ProducerFormPageState extends State<ProducerFormPage> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.producer?.name);
  late final _document = TextEditingController(text: widget.unsentDocument);
  late final _whatsapp = TextEditingController(text: widget.producer?.whatsapp);
  late final _email = TextEditingController(text: widget.producer?.email);

  /// Uma chave por formulário: reenviar o mesmo cadastro nunca duplica o produtor.
  final _requestId = newUuid();

  bool _saving = false;
  bool _saved = false;
  String? _error;

  bool get _editing => widget.producer != null;
  bool get _hasDocument => !_editing || widget.unsentDocument != null;

  @override
  void dispose() {
    _name.dispose();
    _document.dispose();
    _whatsapp.dispose();
    _email.dispose();
    super.dispose();
  }

  bool get _dirty =>
      !_saved &&
      (_name.text.trim() != (widget.producer?.name ?? '') ||
          _email.text.trim() != (widget.producer?.email ?? '') ||
          _whatsapp.text.trim() != (widget.producer?.whatsapp ?? '') ||
          _document.text.trim() != (widget.unsentDocument ?? ''));

  List<String> get _missing => [
        if (_name.text.trim().length < 2) 'o nome',
        if (!_emailPattern.hasMatch(_email.text.trim())) 'o e-mail',
        if (_hasDocument && !isValidDocument(_document.text)) 'o CPF ou CNPJ',
      ];

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = widget.repository ?? ProducersRepository(AppScope.of(context).local);
    final toast = AppToast.of(context);
    try {
      final saved = await repo.save(
        id: widget.producer?.id,
        name: _name.text,
        email: _email.text,
        whatsapp: _whatsapp.text,
        document: _hasDocument ? _document.text : null,
        clientRequestId: _requestId,
      );
      if (!mounted) return;
      setState(() => _saved = true);
      toast.show('Produtor salvo', description: saved.name);
      Navigator.of(context).pop(saved);
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = errorText(e, 'Não foi possível salvar o produtor.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return RegisterFormLayout(
      title: _editing ? 'Editar produtor' : 'Cadastrar produtor',
      formKey: _form,
      missingItems: _missing,
      purpose: 'salvar o produtor',
      saveLabel: 'Salvar produtor',
      onSave: _save,
      saving: _saving,
      dirty: _dirty,
      discardWhat: _editing ? 'as alterações' : 'o cadastro',
      error: _error,
      sections: [
        RegisterSection(
          number: 1,
          title: 'Quem é o produtor',
          description: 'O nome como aparece nos relatórios e o documento de quem responde pela produção.',
          children: [
            labeled(
              'Nome',
              AppTextField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                onChanged: (_) => setState(() {}),
                validator: (v) {
                  final t = v.trim();
                  if (t.length < 2) return 'Digite o nome completo do produtor ou da empresa.';
                  if (t.length > 100) return 'Use no máximo 100 caracteres: abrevie o nome da empresa, se precisar.';
                  return null;
                },
              ),
            ),
            if (_hasDocument)
              labeled(
                'CPF ou CNPJ',
                AppTextField(
                  controller: _document,
                  hint: '000.000.000-00',
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.next,
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.\-/]'))],
                  onChanged: (_) => setState(() {}),
                  validator: (v) {
                    final n = v.replaceAll(RegExp(r'\D'), '').length;
                    if (n == 11 || n == 14) {
                      return isValidDocument(v)
                          ? null
                          : 'Este ${n == 11 ? 'CPF' : 'CNPJ'} não é válido: confira os números digitados.';
                    }
                    return n == 0
                        ? 'Digite o CPF (11 números) ou o CNPJ (14 números).'
                        : 'Você digitou $n números. O CPF tem 11 e o CNPJ tem 14.';
                  },
                ),
              ),
          ],
        ),
        RegisterSection(
          number: 2,
          title: 'Contato',
          description: 'Por onde o produtor recebe a recomendação e os relatórios.',
          children: [
            labeled(
              'WhatsApp',
              AppTextField(
                controller: _whatsapp,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                onChanged: (_) => setState(() {}),
              ),
              optional: true,
            ),
            labeled(
              'E-mail',
              AppTextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() {}),
                validator: (v) {
                  final t = v.trim();
                  if (t.isEmpty) return 'Digite o e-mail do produtor.';
                  if (!_emailPattern.hasMatch(t)) {
                    return 'Confira o e-mail: precisa ter @ e o domínio, como nome@fazenda.com.br.';
                  }
                  return null;
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

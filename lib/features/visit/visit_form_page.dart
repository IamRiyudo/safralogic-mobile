import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/format.dart';
import '../../core/sync/engine/sync_coordinator.dart';
import '../../core/uuid.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radii.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/form_parts.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/status_badge.dart';
import '../../core/widgets/surface.dart';
import '../../core/db/app_database.dart' show OutboxKinds;
import '../../core/sync/pending_sends.dart';
import '../agenda/models.dart';
import '../agenda/sync_job_tile.dart' show SyncJobActions;
import 'remote_photo.dart';
import 'visit_draft.dart';
import 'visit_repository.dart';

/// Registro de visita técnica, com fotos. Funciona sem sinal: a visita fica
/// guardada no aparelho e sobe quando a conexão voltar.
///
/// Com [existing], edita uma visita em aberto: também grava no aparelho e sobe
/// depois (o servidor confere as regras no envio e a recusa fica na fila), a data
/// não muda e diagnóstico, atividades e próximas etapas passam a ser obrigatórios,
/// como no backend. Ao salvar, devolve `true` ao fechar.
///
/// O que a pessoa digita vira rascunho no aparelho: se o Android encerrar o app,
/// o texto volta ao reabrir o formulário.
class VisitFormPage extends StatefulWidget {
  const VisitFormPage({
    super.key,
    required this.fieldId,
    required this.fieldName,
    this.existing,
    this.repository,
    this.drafts,
  });

  final int fieldId;
  final String fieldName;
  final Visit? existing;

  /// Troca nos testes; por padrão grava no banco do aparelho.
  final VisitRepository? repository;

  /// Troca nos testes; por padrão guarda na pasta da conta.
  final VisitDraftStore? drafts;

  @override
  State<VisitFormPage> createState() => _VisitFormPageState();
}

class _VisitFormPageState extends State<VisitFormPage> with WidgetsBindingObserver {
  final _form = GlobalKey<FormState>();
  final _titulo = TextEditingController();
  final _diagnostico = TextEditingController();
  final _atividades = TextEditingController();
  final _proximasEtapas = TextEditingController();
  final _picker = ImagePicker();
  final List<XFile> _fotos = [];
  final List<DiagnosticItem> _itens = [];
  DateTime _data = DateTime.now();

  /// Fotos já no servidor que continuam na visita (só na edição).
  List<String> _fotosGravadas = [];
  bool get _edicao => widget.existing != null;
  bool _salvando = false;
  bool _podeSair = false;

  /// Erro de câmera ou de gravação: fica no topo do corpo, não em aviso passageiro.
  String? _erro;

  /// Chave de envio do formulário: nasce uma vez, então salvar de novo (ou reenviar)
  /// nunca cria uma segunda visita.
  final String _clientRequestId = newUuid();

  VisitDraftStore? _rascunhos;
  Timer? _gravarRascunho;
  bool _rascunhoEncerrado = false;
  bool _rascunhoLido = false;

  @override
  void initState() {
    super.initState();
    final v = widget.existing;
    if (v != null) {
      _titulo.text = v.title;
      _diagnostico.text = v.diagnostico ?? '';
      _atividades.text = v.atividades ?? '';
      _proximasEtapas.text = v.proximasEtapas ?? '';
      _data = v.date;
      _itens.addAll(v.diagnosticItems);
      _fotosGravadas = List.of(v.photoKeys);
    }
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_rascunhoLido) return;
    _rascunhoLido = true;
    final store = AppScope.of(context).accountStore;
    _rascunhos = widget.drafts ?? (store == null ? null : VisitDraftStore(store));
    unawaited(_recuperarRascunho());
  }

  /// O Android pode encerrar o app em segundo plano: o que foi digitado volta.
  Future<void> _recuperarRascunho() async {
    final rascunhos = _rascunhos;
    if (rascunhos == null) return;
    final draft = await rascunhos.read(widget.fieldId, visitId: widget.existing?.id);
    if (draft == null || !mounted || _rascunhoEncerrado) return;
    setState(() {
      _titulo.text = draft.title;
      _diagnostico.text = draft.diagnostico;
      _atividades.text = draft.atividades;
      _proximasEtapas.text = draft.proximasEtapas;
      if (!_edicao) _data = draft.date;
      _itens
        ..clear()
        ..addAll(draft.items);
    });
    AppToast.of(context).show('Rascunho recuperado', description: 'O que você digitou antes foi mantido.');
  }

  /// Grava pouco depois da última digitação, e na hora se o app vai para segundo plano.
  void _agendarRascunho() {
    if (_rascunhos == null || _rascunhoEncerrado) return;
    _gravarRascunho?.cancel();
    _gravarRascunho = Timer(const Duration(milliseconds: 600), _gravarAgora);
  }

  Future<void> _gravarAgora() async {
    _gravarRascunho?.cancel();
    final rascunhos = _rascunhos;
    if (rascunhos == null || _rascunhoEncerrado) return;
    final id = widget.existing?.id;
    if (!_alterado) return rascunhos.clear(widget.fieldId, visitId: id);
    await rascunhos.write(
      widget.fieldId,
      VisitDraft(
        title: _titulo.text,
        diagnostico: _diagnostico.text,
        atividades: _atividades.text,
        proximasEtapas: _proximasEtapas.text,
        date: _data,
        items: List.of(_itens),
      ),
      visitId: id,
    );
  }

  /// Salvou ou descartou: o rascunho não serve mais.
  Future<void> _apagarRascunho() async {
    _rascunhoEncerrado = true;
    _gravarRascunho?.cancel();
    await _rascunhos?.clear(widget.fieldId, visitId: widget.existing?.id);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) return;
    if (_gravarRascunho?.isActive ?? false) unawaited(_gravarAgora());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _gravarRascunho?.cancel();
    _titulo.dispose();
    _diagnostico.dispose();
    _atividades.dispose();
    _proximasEtapas.dispose();
    super.dispose();
  }

  Future<void> _escolherData() async {
    final data = await showDatePicker(
      context: context,
      initialDate: _data,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 30)),
    );
    if (data != null) {
      setState(() => _data = data);
      _agendarRascunho();
    }
  }

  /// Fotos reduzidas (lado maior de 1600 px, qualidade 70): ficam bem abaixo
  /// do limite de 1 MB por arquivo do backend e sobem rápido com sinal fraco.
  Future<void> _adicionarFoto(ImageSource fonte) async {
    try {
      if (fonte == ImageSource.camera) {
        final foto = await _picker.pickImage(
          source: ImageSource.camera,
          maxWidth: 1600,
          maxHeight: 1600,
          imageQuality: 70,
        );
        if (foto != null) setState(() => _fotos.add(foto));
      } else {
        final fotos = await _picker.pickMultiImage(
          maxWidth: 1600,
          maxHeight: 1600,
          imageQuality: 70,
        );
        if (fotos.isNotEmpty) setState(() => _fotos.addAll(fotos));
      }
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _erro =
            'Não foi possível abrir a ${fonte == ImageSource.camera ? 'câmera' : 'galeria'}.',
      );
    }
  }

  Future<void> _salvar() async {
    final invalidos = _form.currentState!.validateGranularly();
    if (invalidos.isNotEmpty) {
      // Leva a tela até o primeiro campo com erro, na ordem do formulário.
      Scrollable.ensureVisible(
        invalidos.first.context,
        duration: Duration.zero,
        alignment: 0.1,
      );
      return;
    }
    setState(() {
      _salvando = true;
      _erro = null;
    });
    final scope = AppScope.of(context);
    final repository = widget.repository ?? VisitRepository.fromScope(scope);
    final navigator = Navigator.of(context);
    final toast = AppToast.of(context);
    _gravarRascunho?.cancel();
    try {
      if (_edicao) {
        await repository.update(
          widget.existing!.id,
          title: _titulo.text.trim(),
          diagnostico: _diagnostico.text.trim(),
          atividades: _atividades.text.trim(),
          proximasEtapas: _proximasEtapas.text.trim(),
          items: List.of(_itens),
          keptPhotoKeys: List.of(_fotosGravadas),
          newPhotoPaths: _fotos.map((f) => f.path).toList(),
        );
      } else {
        await repository.create(
          fieldId: widget.fieldId,
          title: _titulo.text.trim(),
          date: _data,
          clientRequestId: _clientRequestId,
          diagnostico: _diagnostico.text.trim(),
          atividades: _atividades.text.trim(),
          proximasEtapas: _proximasEtapas.text.trim(),
          items: List.of(_itens),
          photoPaths: _fotos.map((f) => f.path).toList(),
        );
      }
      await _apagarRascunho();
      if (!mounted) return;
      if (scope.coordinator?.activity == SyncActivity.offline) {
        toast.show('Salvo no aparelho, será enviado quando houver sinal.', kind: ToastKind.warning);
      } else {
        toast.show('Visita salva', description: _titulo.text.trim());
      }
      _podeSair = true;
      navigator.pop(_edicao ? true : null);
    } catch (e) {
      debugPrint('Falha ao salvar visita: $e');
      if (!mounted) return;
      setState(() {
        _salvando = false;
        _erro = 'Não foi possível salvar a visita no aparelho.';
      });
    }
  }

  Future<void> _adicionarItem() async {
    final biblioteca =
        AppScope.of(context).agenda.snapshot?.library ?? const <LibraryItem>[];
    final ja = _itens.map((i) => i.name).toSet();
    final item = await showModalBottomSheet<LibraryItem>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cartao,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadii.modal),
        ),
      ),
      builder: (_) => _BuscaBiblioteca(
        itens: biblioteca.where((i) => !ja.contains(i.name)).toList(),
      ),
    );
    if (item != null) {
      setState(
        () => _itens.add(
          DiagnosticItem(name: item.name, type: item.type, nivel: 'LEVE', libraryItemId: item.id),
        ),
      );
      _agendarRascunho();
    }
  }

  /// Algo foi preenchido: sair pede confirmação, como o "oQueSePerde" do web.
  bool get _alterado {
    final v = widget.existing;
    if (v == null) {
      return _titulo.text.trim().isNotEmpty ||
          _diagnostico.text.trim().isNotEmpty ||
          _atividades.text.trim().isNotEmpty ||
          _proximasEtapas.text.trim().isNotEmpty ||
          _itens.isNotEmpty ||
          _fotos.isNotEmpty;
    }
    String same(String? t) => (t ?? '').trim();
    return _titulo.text.trim() != same(v.title) ||
        _diagnostico.text.trim() != same(v.diagnostico) ||
        _atividades.text.trim() != same(v.atividades) ||
        _proximasEtapas.text.trim() != same(v.proximasEtapas) ||
        _fotos.isNotEmpty ||
        _fotosGravadas.length != v.photoKeys.length ||
        _itens.length != v.diagnosticItems.length ||
        [for (var i = 0; i < _itens.length; i++) i].any(
          (i) => _itens[i].name != v.diagnosticItems[i].name || _itens[i].nivel != v.diagnosticItems[i].nivel,
        );
  }

  /// Itens obrigatórios ainda vazios (só o título; a data já nasce hoje).
  List<String> get _faltam => [
    if (_titulo.text.trim().isEmpty) 'o título',
    if (_edicao && _diagnostico.text.trim().isEmpty) 'o diagnóstico',
    if (_edicao && _atividades.text.trim().isEmpty) 'as atividades',
    if (_edicao && _proximasEtapas.text.trim().isEmpty) 'as próximas etapas',
  ];

  Future<void> _pedirSaida() async {
    final sair = await showConfirmDialog(
      context,
      title: _edicao ? 'Descartar as alterações?' : 'Descartar a visita?',
      message: _edicao
          ? 'O que você mudou nesta visita será perdido.'
          : 'O que você preencheu e as fotos serão perdidos.',
      confirmLabel: 'Descartar',
      cancelLabel: 'Continuar editando',
      destructive: true,
    );
    if (!sair || !mounted) return;
    await _apagarRascunho();
    if (!mounted) return;
    setState(() => _podeSair = true);
    Navigator.of(context).pop();
  }

  void _mudou() {
    setState(() {});
    _agendarRascunho();
  }

  @override
  Widget build(BuildContext context) {
    final teclado = MediaQuery.viewInsetsOf(context).bottom > 0;
    final faltam = _faltam;

    return PopScope(
      canPop: _podeSair || _salvando || !_alterado,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _pedirSaida();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(_edicao ? 'Editar visita' : 'Registrar visita')),
        body: Column(
          children: [
            Expanded(
              child: Form(
                key: _form,
                // Rolagem sem construção sob demanda: num ListView, o campo fora
                // da tela sai da árvore e o Form deixa de validá-lo.
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_erro != null) ...[
                        FormErrorAlert(message: _erro!),
                        const SizedBox(height: 24),
                      ],
                      _secaoQualVisita(),
                      const SizedBox(height: 24),
                      _secaoOQueFoiVisto(),
                      const SizedBox(height: 24),
                      _secaoProximasEtapasEFotos(),
                      const SizedBox(height: 24),
                      _resumo(),
                    ],
                  ),
                ),
              ),
            ),
            _rodape(faltam: faltam, teclado: teclado),
          ],
        ),
      ),
    );
  }

  /// Corpo de uma seção: 20 px nas bordas e entre os campos (`space-y-5`).
  Widget _corpo(List<Widget> children) => Padding(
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

  Widget _secaoQualVisita() => Surface(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormSection(
          number: 1,
          title: 'Qual visita',
          description: 'O título e a data identificam a visita na linha do tempo do talhão.',
        ),
        _corpo([
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const FieldLabel('Título'),
              AppTextField(
                textCapitalization: TextCapitalization.sentences,
                controller: _titulo,
                hint: 'Ex.: Vistoria de pragas',
                textInputAction: TextInputAction.next,
                onChanged: (_) => _mudou(),
                validator: (v) => v.trim().isEmpty
                    ? 'Dê um título à visita, como "Vistoria de pragas".'
                    : null,
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const FieldLabel('Data'),
              if (_edicao)
                DetailLine(label: 'Data da visita', value: '${formatDate(_data)}, não muda depois de registrada')
              else
                FieldBox(
                  text: formatDate(_data),
                  icon: LucideIcons.calendar,
                  onTap: _escolherData,
                ),
            ],
          ),
        ]),
      ],
    ),
  );

  Widget _secaoOQueFoiVisto() => Surface(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormSection(
          number: 2,
          title: 'O que foi visto',
          description: 'O diagnóstico do talhão e o que foi feito, para quem acompanha depois entender a situação.',
        ),
        _corpo([
          _campoLongo('Diagnóstico geral', _diagnostico),
          _itensDiagnosticos(),
          _campoLongo('Atividades realizadas', _atividades),
        ]),
      ],
    ),
  );

  Widget _secaoProximasEtapasEFotos() => Surface(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FormSection(
          number: 3,
          title: 'Próximas etapas e fotos',
          description: 'O que fica combinado para a próxima visita e o registro visual do talhão.',
          optional: !_edicao,
        ),
        _corpo([
          _campoLongo('Próximas etapas', _proximasEtapas),
          _fotosDaVisita(),
        ]),
      ],
    ),
  );

  Widget _campoLongo(String rotulo, TextEditingController controller) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      FieldLabel(rotulo, optional: !_edicao),
      AppTextField(
        controller: controller,
        multiline: true,
        textCapitalization: TextCapitalization.sentences,
        onChanged: (_) => _mudou(),
        validator: _edicao
            ? (v) => v.trim().isEmpty ? 'Preencha: $rotulo é obrigatório ao editar.' : null
            : null,
      ),
    ],
  );

  Widget _itensDiagnosticos() {
    final texts = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FieldLabel('Itens diagnósticos'),
        FieldBox(
          text: 'Buscar praga, doença ou deficiência...',
          placeholder: true,
          icon: LucideIcons.search,
          onTap: _adicionarItem,
        ),
        const SizedBox(height: 8),
        if (_itens.isEmpty)
          Text(
            'Nenhum diagnóstico selecionado.',
            style: texts.bodyLarge?.copyWith(color: AppColors.textoSecundario),
          ),
        for (final (i, item) in _itens.indexed) ...[
          if (i > 0) const Divider(),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item.name, style: texts.titleMedium),
                            if (libraryTypeLabel(item.type).isNotEmpty)
                              Text(
                                libraryTypeLabel(item.type),
                                style: texts.bodySmall?.copyWith(
                                  color: AppColors.textoSecundario,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox.square(
                      dimension: 44,
                      child: IconButton(
                        tooltip: 'Remover ${item.name}',
                        icon: const Icon(LucideIcons.x, size: 20),
                        color: AppColors.textoSecundario,
                        onPressed: () {
                          setState(() => _itens.removeAt(i));
                          _agendarRascunho();
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                _SeveritySelector(
                  itemName: item.name,
                  value: item.nivel,
                  onChanged: (n) {
                    setState(
                      () => _itens[i] = DiagnosticItem(
                        name: item.name,
                        type: item.type,
                        nivel: n,
                        libraryItemId: item.libraryItemId,
                      ),
                    );
                    _agendarRascunho();
                  },
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _fotosDaVisita() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldLabel('Fotos (${_fotos.length + _fotosGravadas.length})', optional: true),
        if (_fotosGravadas.isNotEmpty) ...[
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
            ),
            itemCount: _fotosGravadas.length,
            itemBuilder: (context, i) => Stack(
              fit: StackFit.expand,
              children: [
                RemotePhoto(
                  key: ValueKey(_fotosGravadas[i]),
                  objectKey: _fotosGravadas[i],
                  index: i + 1,
                  total: _fotosGravadas.length,
                ),
                Positioned(
                  top: 0,
                  right: 0,
                  child: Semantics(
                    button: true,
                    label: 'Remover foto ${i + 1} da visita',
                    child: InkResponse(
                      onTap: () => setState(() => _fotosGravadas.removeAt(i)),
                      radius: 22,
                      child: const SizedBox.square(
                        dimension: 44,
                        child: Center(
                          child: DecoratedBox(
                            decoration: BoxDecoration(color: AppColors.cartao, shape: BoxShape.circle),
                            child: SizedBox.square(
                              dimension: 28,
                              child: Icon(LucideIcons.x, size: 16, color: AppColors.texto),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (_fotos.isNotEmpty) ...[
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
            ),
            itemCount: _fotos.length,
            itemBuilder: (context, i) => Stack(
              fit: StackFit.expand,
              children: [
                DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadii.button),
                    border: Border.all(color: AppColors.divisoria),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadii.button),
                    child: Image.file(
                      File(_fotos[i].path),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const ColoredBox(
                        color: AppColors.apoio,
                        child: Icon(
                          LucideIcons.imageOff,
                          size: 20,
                          color: AppColors.textoSecundario,
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 0,
                  right: 0,
                  child: Semantics(
                    button: true,
                    label: 'Remover foto ${i + 1}',
                    child: InkResponse(
                      onTap: () => setState(() => _fotos.removeAt(i)),
                      radius: 22,
                      child: const SizedBox.square(
                        dimension: 44,
                        child: Center(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: AppColors.cartao,
                              shape: BoxShape.circle,
                            ),
                            child: SizedBox.square(
                              dimension: 28,
                              child: Icon(
                                LucideIcons.x,
                                size: 16,
                                color: AppColors.texto,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _adicionarFoto(ImageSource.camera),
                icon: const Icon(LucideIcons.camera, size: 16),
                label: const Text('Câmera'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _adicionarFoto(ImageSource.gallery),
                icon: const Icon(LucideIcons.image, size: 16),
                label: const Text('Galeria'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Resumo do web (`aside` "Resumo da visita"), que no celular desce para
  /// depois das seções, na mesma ordem de linhas.
  Widget _resumo() {
    final titulo = _titulo.text.trim();
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SurfaceTitle('Resumo da visita'),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DetailLine(
                  label: 'Título',
                  value: titulo.isEmpty ? 'Dê um título à visita' : titulo,
                ),
                DetailLine(label: 'Data', value: formatDate(_data)),
                DetailLine(
                  label: 'Diagnósticos',
                  value: _itens.isEmpty
                      ? 'Nenhum item marcado'
                      : _itens.length == 1
                      ? '1 item marcado'
                      : '${_itens.length} itens marcados',
                ),
                DetailLine(
                  label: 'Fotos',
                  value: (_fotos.length + _fotosGravadas.length) == 0
                      ? 'Sem fotos'
                      : ((_fotos.length + _fotosGravadas.length) == 1
                            ? '1 foto'
                            : '${_fotos.length + _fotosGravadas.length} fotos'),
                ),
                DetailLine(
                  label: 'Depois de salvar',
                  value: _edicao
                      ? 'As alterações ficam guardadas no celular e sobem sozinhas quando houver sinal.'
                      : 'A visita fica guardada no celular e sobe sozinha quando houver sinal.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Barra fixa: o que falta, "Registrar visita" e "Cancelar". Fica na coluna,
  /// abaixo da lista, então sobe junto do teclado e nunca cobre conteúdo.
  /// Com o teclado aberto some o "Cancelar", para sobrar área de digitação.
  Widget _rodape({required List<String> faltam, required bool teclado}) {
    final texts = Theme.of(context).textTheme;
    final paraQue = _edicao ? 'salvar a visita' : 'registrar a visita';
    final texto = missingStatus(faltam, paraQue);
    return Material(
      color: AppColors.cartao,
      shape: const Border(top: BorderSide(color: AppColors.divisoria)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            teclado ? 8 : 12,
            20,
            teclado ? 8 : 12,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(
                  texto,
                  style: texts.bodySmall?.copyWith(
                    color: faltam.isEmpty
                        ? AppColors.sucessoForte
                        : AppColors.textoSecundario,
                    fontWeight: faltam.isEmpty ? FontWeight.w500 : FontWeight.w400,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _salvando ? null : _salvar,
                child: _salvando
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(_edicao ? 'Salvar alterações' : 'Salvar visita'),
              ),
              if (!teclado) ...[
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: _salvando
                      ? null
                      : () => Navigator.of(context).maybePop(),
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

/// Gravidade do item, em três botões de 44 px: um toque escolhe (o menu
/// suspenso pedia dois). O escolhido leva a cor do estado e um "visto", então
/// a cor nunca é a única pista (`VARIANTE_SEVERIDADE` do web).
class _SeveritySelector extends StatelessWidget {
  const _SeveritySelector({
    required this.itemName,
    required this.value,
    required this.onChanged,
  });

  final String itemName;
  final String value;
  final ValueChanged<String> onChanged;

  ({Color fg, Color bg, Color line}) _look(String nivel) => switch (nivel) {
    'SEVERO' => (
      fg: AppColors.erroForte,
      bg: AppColors.erroClaro,
      line: AppColors.erro,
    ),
    'MODERADO' => (
      fg: AppColors.alertaForte,
      bg: AppColors.alertaClaro,
      line: AppColors.alerta,
    ),
    _ => (
      fg: AppColors.sucessoForte,
      bg: AppColors.sucessoClaro,
      line: AppColors.sucesso,
    ),
  };

  @override
  Widget build(BuildContext context) {
    final label = Theme.of(context).textTheme.labelLarge;
    return Semantics(
      container: true,
      label: 'Gravidade de $itemName',
      child: Row(
        children: [
          for (final (i, nivel) in severityLevels.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: Builder(
                builder: (context) {
                  final on = nivel == value;
                  final look = _look(nivel);
                  return Semantics(
                    button: true,
                    selected: on,
                    child: Material(
                      color: on ? look.bg : AppColors.cartao,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadii.button),
                        side: BorderSide(
                          color: on ? look.line : AppColors.bordaDeCampo,
                        ),
                      ),
                      child: InkWell(
                        onTap: () => onChanged(nivel),
                        borderRadius: BorderRadius.circular(AppRadii.button),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 44),
                          child: Center(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (on) ...[
                                  Icon(
                                    LucideIcons.check,
                                    size: 14,
                                    color: look.fg,
                                  ),
                                  const SizedBox(width: 4),
                                ],
                                Flexible(
                                  child: Text(
                                    severityLabel(nivel),
                                    overflow: TextOverflow.ellipsis,
                                    style: label?.copyWith(
                                      color: on ? look.fg : AppColors.texto,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Item da fila: visita salva no aparelho e ainda não enviada. Com falha,
/// mostra o motivo e as duas saídas (tentar de novo, descartar) na própria linha.
class PendingVisitTile extends StatelessWidget {
  const PendingVisitTile({
    super.key,
    required this.item,
    required this.subtitle,
  });

  final PendingItem item;
  final String subtitle;

  Future<void> _descartar(BuildContext context) async {
    final pending = AppScope.of(context).pending;
    final confirmou = await showConfirmDialog(
      context,
      title: 'Descartar esta visita?',
      message: item.kind == OutboxKinds.create
          ? 'Ela e as fotos serão apagadas do celular.'
          : 'As fotos que ainda não subiram serão apagadas do celular.',
      confirmLabel: 'Descartar',
      destructive: true,
    );
    if (confirmou) await pending.discard(item);
  }

  @override
  Widget build(BuildContext context) {
    final erro = item.stopped ? item.error : null;
    final pending = AppScope.of(context).pending;
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListRow(
            title: (item.data['title'] as String?) ?? 'Visita',
            subtitle: subtitle,
            leading: Icon(
              erro == null
                  ? LucideIcons.cloudUpload
                  : LucideIcons.triangleAlert,
              size: 16,
              color: AppColors.textoSecundario,
            ),
            meta: Align(
              alignment: Alignment.centerLeft,
              child: StatusBadge(
                item.statusLabel,
                tone: erro == null ? BadgeTone.warning : BadgeTone.danger,
              ),
            ),
          ),
          if (erro != null)
            SyncJobActions(
              message: erro,
              onRetry: () => pending.retry(item),
              onDiscard: () => _descartar(context),
            ),
        ],
      ),
    );
  }
}

/// Busca na Biblioteca Agrícola guardada no aparelho (funciona sem sinal),
/// com os resultados agrupados por tipo como no `SeletorDiagnosticos` do web.
class _BuscaBiblioteca extends StatefulWidget {
  const _BuscaBiblioteca({required this.itens});

  final List<LibraryItem> itens;

  @override
  State<_BuscaBiblioteca> createState() => _BuscaBibliotecaState();
}

class _BuscaBibliotecaState extends State<_BuscaBiblioteca> {
  final _busca = TextEditingController();

  static const _grupos = [
    ('PEST', 'Pragas'),
    ('DISEASE', 'Doenças'),
    ('DEFICIENCY', 'Deficiências'),
  ];

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final termo = _busca.text.trim().toLowerCase();
    final achados = widget.itens
        .where((i) => i.name.toLowerCase().contains(termo))
        .toList();
    final conhecidos = _grupos.map((g) => g.$1).toSet();
    final grupos = [
      for (final (tipo, nome) in _grupos)
        (nome, achados.where((i) => i.type == tipo).toList()),
      ('Outros', achados.where((i) => !conhecidos.contains(i.type)).toList()),
    ].where((g) => g.$2.isNotEmpty).toList();

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(20, 16, 8, 16),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: AppColors.divisoria)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        'Itens diagnósticos',
                        style: texts.headlineSmall,
                      ),
                    ),
                  ),
                  SizedBox.square(
                    dimension: 44,
                    child: IconButton(
                      tooltip: 'Fechar',
                      icon: const Icon(LucideIcons.x, size: 20),
                      color: AppColors.textoSecundario,
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const FieldLabel('Buscar na Biblioteca Agrícola'),
                  AppTextField(
                    controller: _busca,
                    autofocus: true,
                    hint: 'Buscar praga, doença ou deficiência...',
                    onChanged: (_) => setState(() {}),
                  ),
                ],
              ),
            ),
            Expanded(
              child: widget.itens.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Text(
                        'Nenhum item na Biblioteca Agrícola. Cadastre pragas, doenças e deficiências pelo sistema web.',
                        style: texts.bodyLarge?.copyWith(
                          color: AppColors.textoSecundario,
                        ),
                      ),
                    )
                  : achados.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Text(
                        'Nenhum item encontrado.',
                        style: texts.bodyLarge?.copyWith(
                          color: AppColors.textoSecundario,
                        ),
                      ),
                    )
                  : ListView(
                      children: [
                        for (final (nome, itens) in grupos) ...[
                          GroupHeader(nome),
                          for (final item in itens)
                            InkWell(
                              onTap: () => Navigator.pop(context, item),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 48,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                    vertical: 10,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          item.name,
                                          style: texts.bodyLarge,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Text(
                                        'Adicionar',
                                        style: texts.bodySmall?.copyWith(
                                          color: AppColors.marca,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

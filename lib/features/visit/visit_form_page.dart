import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../app_scope.dart';
import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/form_parts.dart';
import '../agenda/models.dart';

/// Registro de visita técnica, com fotos. Funciona sem sinal: a visita fica
/// guardada no aparelho e sobe quando a conexão voltar.
class VisitFormPage extends StatefulWidget {
  const VisitFormPage({super.key, required this.fieldId, required this.fieldName});

  final int fieldId;
  final String fieldName;

  @override
  State<VisitFormPage> createState() => _VisitFormPageState();
}

class _VisitFormPageState extends State<VisitFormPage> {
  final _form = GlobalKey<FormState>();
  final _titulo = TextEditingController();
  final _diagnostico = TextEditingController();
  final _atividades = TextEditingController();
  final _proximasEtapas = TextEditingController();
  final _picker = ImagePicker();
  final List<XFile> _fotos = [];
  final List<DiagnosticItem> _itens = [];
  DateTime _data = DateTime.now();
  bool _salvando = false;

  @override
  void dispose() {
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
    if (data != null) setState(() => _data = data);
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível abrir a ${fonte == ImageSource.camera ? 'câmera' : 'galeria'}.')),
      );
    }
  }

  Future<void> _salvar() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _salvando = true);
    final queue = AppScope.of(context).visits;
    try {
      final localId = await queue.add(
        fieldId: widget.fieldId,
        title: _titulo.text.trim(),
        date: _data,
        diagnostico: _diagnostico.text.trim(),
        atividades: _atividades.text.trim(),
        proximasEtapas: _proximasEtapas.text.trim(),
        photoPaths: _fotos.map((f) => f.path).toList(),
        diagnosticItems: List.of(_itens),
      );
      // Espera um pouco pelo envio, para dizer ao agrônomo o que aconteceu.
      final limite = DateTime.now().add(const Duration(seconds: 10));
      while (queue.isPending(localId) && queue.syncing && DateTime.now().isBefore(limite)) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
      if (!mounted) return;
      final enviada = !queue.isPending(localId);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(enviada
            ? 'Visita registrada e enviada.'
            : 'Visita salva no celular. Ela será enviada automaticamente quando a conexão voltar.'),
      ));
      Navigator.of(context).pop();
    } catch (e) {
      debugPrint('Falha ao salvar visita: $e');
      if (!mounted) return;
      setState(() => _salvando = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não foi possível salvar a visita no aparelho.')),
      );
    }
  }

  Future<void> _adicionarItem() async {
    final biblioteca = AppScope.of(context).agenda.snapshot?.library ?? const <LibraryItem>[];
    final ja = _itens.map((i) => i.name).toSet();
    final item = await showModalBottomSheet<LibraryItem>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _BuscaBiblioteca(itens: biblioteca.where((i) => !ja.contains(i.name)).toList()),
    );
    if (item != null) {
      setState(() => _itens.add(DiagnosticItem(name: item.name, type: item.type, nivel: 'LEVE')));
    }
  }

  Widget _bloco(List<Widget> children) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.cartao,
      appBar: AppBar(title: const Text('Registrar visita')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Nova visita', style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text('Registre a visita técnica ao talhão ${widget.fieldName}.',
                      style: const TextStyle(color: AppColors.textoSecundario)),
                ],
              ),
            ),
            const FormSection(
              number: 1,
              title: 'Qual visita',
              description: 'O título e a data identificam a visita na linha do tempo do talhão.',
            ),
            _bloco([
              const FieldLabel('Título'),
              TextFormField(
                controller: _titulo,
                decoration: const InputDecoration(hintText: 'Ex.: Vistoria de pragas'),
                textCapitalization: TextCapitalization.sentences,
                validator: (v) => v == null || v.trim().isEmpty
                    ? 'Dê um título à visita, como "Vistoria de pragas".'
                    : null,
              ),
              const SizedBox(height: 16),
              const FieldLabel('Data'),
              FieldBox(text: formatDate(_data), icon: Icons.calendar_today_outlined, onTap: _escolherData),
            ]),
            const FormSection(
              number: 2,
              title: 'O que foi visto',
              description:
                  'O diagnóstico do talhão e o que foi feito, para quem acompanha depois entender a situação.',
            ),
            _bloco([
              const FieldLabel('Diagnóstico geral', optional: true),
              _CampoTexto(controller: _diagnostico),
              const SizedBox(height: 20),
              const FieldLabel('Itens diagnósticos'),
              FieldBox(
                text: 'Buscar praga, doença ou deficiência...',
                placeholder: true,
                icon: Icons.search,
                onTap: _adicionarItem,
              ),
              const SizedBox(height: 8),
              if (_itens.isEmpty)
                const Text('Nenhum diagnóstico selecionado.', style: TextStyle(color: AppColors.textoSecundario)),
              for (final (i, item) in _itens.indexed)
                Container(
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.divisoria),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item.name, style: const TextStyle(fontWeight: FontWeight.w500)),
                            if (libraryTypeLabel(item.type).isNotEmpty)
                              Text(libraryTypeLabel(item.type),
                                  style: const TextStyle(color: AppColors.textoSecundario, fontSize: 13)),
                          ],
                        ),
                      ),
                      DropdownButton<String>(
                        value: item.nivel,
                        underline: const SizedBox.shrink(),
                        items: [
                          for (final n in severityLevels)
                            DropdownMenuItem(value: n, child: Text(severityLabel(n))),
                        ],
                        onChanged: (n) => setState(() =>
                            _itens[i] = DiagnosticItem(name: item.name, type: item.type, nivel: n ?? 'LEVE')),
                      ),
                      IconButton(
                        tooltip: 'Remover ${item.name}',
                        icon: const Icon(Icons.close, size: 20),
                        onPressed: () => setState(() => _itens.removeAt(i)),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 20),
              const FieldLabel('Atividades realizadas', optional: true),
              _CampoTexto(controller: _atividades),
            ]),
            const FormSection(
              number: 3,
              title: 'Próximas etapas e fotos',
              description: 'O que fica combinado para a próxima visita e o registro visual do talhão.',
              optional: true,
            ),
            _bloco([
              const FieldLabel('Próximas etapas', optional: true),
              _CampoTexto(controller: _proximasEtapas),
              const SizedBox(height: 20),
              FieldLabel('Fotos (${_fotos.length})', optional: true),
              if (_fotos.isNotEmpty) ...[
                SizedBox(
                  height: 96,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _fotos.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, i) => Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.file(File(_fotos[i].path), width: 96, height: 96, fit: BoxFit.cover),
                        ),
                        Positioned(
                          top: 0,
                          right: 0,
                          child: IconButton.filled(
                            tooltip: 'Remover foto',
                            iconSize: 18,
                            style: IconButton.styleFrom(backgroundColor: Colors.black54),
                            onPressed: () => setState(() => _fotos.removeAt(i)),
                            icon: const Icon(Icons.close),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _adicionarFoto(ImageSource.camera),
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text('Câmera'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _adicionarFoto(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('Galeria'),
                    ),
                  ),
                ],
              ),
            ]),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: AppColors.cartao,
          border: Border(top: BorderSide(color: AppColors.divisoria)),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _salvando ? null : () => Navigator.of(context).pop(),
                    child: const Text('Cancelar'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    onPressed: _salvando ? null : _salvar,
                    child: _salvando
                        ? const SizedBox.square(
                            dimension: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                          )
                        : const Text('Salvar visita'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CampoTexto extends StatelessWidget {
  const _CampoTexto({required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      minLines: 3,
      maxLines: 8,
      textCapitalization: TextCapitalization.sentences,
    );
  }
}

/// Item da fila: visita salva no aparelho e ainda não enviada.
class PendingVisitTile extends StatelessWidget {
  const PendingVisitTile({
    super.key,
    required this.localId,
    required this.title,
    required this.subtitle,
    required this.status,
    this.error,
  });

  final String localId;
  final String title;
  final String subtitle;
  final String status;
  final String? error;

  Future<void> _acoes(BuildContext context) async {
    final queue = AppScope.of(context).visits;
    final escolha = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.refresh),
              title: const Text('Tentar enviar de novo'),
              onTap: () => Navigator.pop(context, 'retry'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: AppColors.erro),
              title: const Text('Descartar esta visita', style: TextStyle(color: AppColors.erro)),
              subtitle: const Text('Ela e as fotos serão apagadas do celular.'),
              onTap: () => Navigator.pop(context, 'discard'),
            ),
          ],
        ),
      ),
    );
    if (escolha == 'retry') await queue.retry(localId);
    if (escolha == 'discard') await queue.discard(localId);
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        onTap: error == null ? null : () => _acoes(context),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: CircleAvatar(
          backgroundColor: error == null ? AppColors.alertaClaro : AppColors.erroClaro,
          foregroundColor: error == null ? AppColors.alerta : AppColors.erro,
          child: Icon(error == null ? Icons.cloud_upload_outlined : Icons.error_outline),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(error ?? subtitle, maxLines: 3, overflow: TextOverflow.ellipsis,
            style: error == null ? null : const TextStyle(color: AppColors.erro)),
        trailing: error == null
            ? Text(status, style: const TextStyle(fontSize: 12, color: AppColors.alerta))
            : const Icon(Icons.more_vert),
      ),
    );
  }
}

/// Busca na Biblioteca Agrícola guardada no aparelho (funciona sem sinal).
class _BuscaBiblioteca extends StatefulWidget {
  const _BuscaBiblioteca({required this.itens});

  final List<LibraryItem> itens;

  @override
  State<_BuscaBiblioteca> createState() => _BuscaBibliotecaState();
}

class _BuscaBibliotecaState extends State<_BuscaBiblioteca> {
  String _termo = '';

  @override
  Widget build(BuildContext context) {
    final termo = _termo.trim().toLowerCase();
    final achados = widget.itens.where((i) => i.name.toLowerCase().contains(termo)).toList();

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Buscar praga, doença ou deficiência...',
                  prefixIcon: Icon(Icons.search),
                  border: OutlineInputBorder(),
                ),
                onChanged: (v) => setState(() => _termo = v),
              ),
            ),
            Expanded(
              child: widget.itens.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        'Nenhum item na Biblioteca Agrícola. Cadastre pragas, doenças e deficiências pelo sistema web.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  : achados.isEmpty
                      ? const Center(child: Text('Nenhum item encontrado.'))
                      : ListView.builder(
                          itemCount: achados.length,
                          itemBuilder: (context, i) => ListTile(
                            title: Text(achados[i].name),
                            subtitle: libraryTypeLabel(achados[i].type).isEmpty
                                ? null
                                : Text(libraryTypeLabel(achados[i].type)),
                            onTap: () => Navigator.pop(context, achados[i]),
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

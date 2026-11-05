import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../app_scope.dart';
import '../../core/format.dart';
import '../../core/theme/app_colors.dart';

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
  late final _titulo = TextEditingController(text: 'Visita técnica - ${widget.fieldName}');
  final _diagnostico = TextEditingController();
  final _atividades = TextEditingController();
  final _proximasEtapas = TextEditingController();
  final _picker = ImagePicker();
  final List<XFile> _fotos = [];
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Registrar visita')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
          children: [
            Text(widget.fieldName, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 16),
            TextFormField(
              controller: _titulo,
              decoration: const InputDecoration(labelText: 'Título', border: OutlineInputBorder()),
              textCapitalization: TextCapitalization.sentences,
              validator: (v) => v == null || v.trim().isEmpty ? 'Informe o título da visita.' : null,
            ),
            const SizedBox(height: 12),
            InkWell(
              onTap: _escolherData,
              borderRadius: BorderRadius.circular(4),
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Data',
                  border: OutlineInputBorder(),
                  suffixIcon: Icon(Icons.calendar_today_outlined),
                ),
                child: Text(formatDate(_data)),
              ),
            ),
            const SizedBox(height: 12),
            _CampoTexto(controller: _diagnostico, label: 'Diagnóstico', hint: 'O que foi observado no talhão'),
            const SizedBox(height: 12),
            _CampoTexto(controller: _atividades, label: 'Atividades realizadas'),
            const SizedBox(height: 12),
            _CampoTexto(controller: _proximasEtapas, label: 'Recomendações e próximas etapas'),
            const SizedBox(height: 24),
            Text('Fotos (${_fotos.length})', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            if (_fotos.isNotEmpty)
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
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            onPressed: _salvando ? null : _salvar,
            child: _salvando
                ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                : const Text('Salvar visita'),
          ),
        ),
      ),
    );
  }
}

class _CampoTexto extends StatelessWidget {
  const _CampoTexto({required this.controller, required this.label, this.hint});

  final TextEditingController controller;
  final String label;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      minLines: 2,
      maxLines: 6,
      textCapitalization: TextCapitalization.sentences,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        alignLabelWithHint: true,
        border: const OutlineInputBorder(),
      ),
    );
  }
}

/// Item da fila: visita salva no aparelho e ainda não enviada.
class PendingVisitTile extends StatelessWidget {
  const PendingVisitTile({super.key, required this.title, required this.subtitle, required this.status, this.error});

  final String title;
  final String subtitle;
  final String status;
  final String? error;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: CircleAvatar(
          backgroundColor: error == null ? AppColors.alertaClaro : AppColors.erroClaro,
          foregroundColor: error == null ? AppColors.alerta : AppColors.erro,
          child: Icon(error == null ? Icons.cloud_upload_outlined : Icons.error_outline),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(error ?? subtitle, maxLines: 3, overflow: TextOverflow.ellipsis,
            style: error == null ? null : const TextStyle(color: AppColors.erro)),
        trailing: Text(status, style: const TextStyle(fontSize: 12, color: AppColors.alerta)),
      ),
    );
  }
}

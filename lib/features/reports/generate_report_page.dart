import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/api/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radii.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/form_parts.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/surface.dart';
import '../agenda/models.dart';
import '../common/error_text.dart';
import 'report_models.dart';
import 'reports_repository.dart';

/// Gerar relatório (`GerarRelatorioDialog` do web): fazenda, talhão, safra,
/// tipo e síntese da IA. Fecha devolvendo o [Report] gerado.
///
/// A geração com IA pode levar até 5 minutos e exige sinal o tempo todo. A
/// tela mostra o tempo decorrido e o que acontece se a conexão cair, sem
/// barra de porcentagem inventada, e pode ser cancelada.
class GenerateReportPage extends StatefulWidget {
  const GenerateReportPage({super.key, this.repository});

  final ReportsRepository? repository;

  @override
  State<GenerateReportPage> createState() => _GenerateReportPageState();
}

class _GenerateReportPageState extends State<GenerateReportPage> {
  late final ReportsRepository _repo;
  bool _ready = false;

  final _note = TextEditingController();
  int? _farmId;
  int? _fieldId;
  int? _cycleId;
  ReportType _type = ReportType.visit;
  bool _useAi = false;

  List<CycleInfo> _cycles = const [];
  bool _loadingCycles = false;

  bool _showErrors = false;
  bool _generating = false;
  String? _error;
  String? _notice;
  CancelToken? _cancel;
  Timer? _ticker;
  Duration _elapsed = Duration.zero;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    _repo = widget.repository ?? ReportsRepository(dio: AppScope.of(context).api.dio);
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _cancel?.cancel();
    _note.dispose();
    super.dispose();
  }

  Future<void> _chooseFarm(int id) async {
    setState(() {
      _farmId = id;
      _fieldId = null;
      _cycleId = null;
      _cycles = const [];
    });
  }

  Future<void> _chooseField(int id) async {
    setState(() {
      _fieldId = id;
      _cycleId = null;
      _cycles = const [];
      _loadingCycles = true;
    });
    try {
      final cycles = await _repo.cyclesOf(id);
      if (!mounted || _fieldId != id) return;
      setState(() {
        _cycles = cycles;
        _loadingCycles = false;
      });
    } on Exception {
      // Safra é opcional: sem ela o relatório sai por talhão, como no web.
      if (!mounted || _fieldId != id) return;
      setState(() => _loadingCycles = false);
    }
  }

  Future<void> _submit() async {
    final farmId = _farmId;
    final fieldId = _fieldId;
    if (farmId == null || fieldId == null) {
      setState(() => _showErrors = true);
      return;
    }
    final cancel = CancelToken();
    setState(() {
      _generating = true;
      _error = null;
      _notice = null;
      _cancel = cancel;
      _elapsed = Duration.zero;
    });
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _elapsed += const Duration(seconds: 1));
    });
    try {
      final report = await _repo.generate(
        farmId: farmId,
        fieldId: fieldId,
        cycleId: _cycleId,
        type: _type,
        useAi: _useAi,
        observation: _note.text,
        cancel: cancel,
      );
      if (!mounted) return;
      Navigator.of(context).pop(report);
    } on DioException catch (e) {
      if (!mounted) return;
      if (CancelToken.isCancel(e)) {
        _stop(notice: 'Espera cancelada. Se o servidor já tinha começado, o relatório aparece na lista.');
      } else {
        final base = errorText(e, 'Não deu para gerar o relatório.');
        _stop(
          error: isNetworkError(e)
              ? '$base O relatório pode ter ficado pronto no servidor: confira a lista antes de gerar de novo.'
              : base,
        );
      }
    }
  }

  void _stop({String? error, String? notice}) {
    _ticker?.cancel();
    setState(() {
      _generating = false;
      _cancel = null;
      _error = error;
      _notice = notice;
    });
  }

  Future<void> _askCancel() async {
    final ok = await showConfirmDialog(
      context,
      title: 'Cancelar a geração?',
      message: 'O app para de esperar. O servidor pode terminar o relatório mesmo assim; ele aparece na lista.',
      confirmLabel: 'Cancelar geração',
      cancelLabel: 'Continuar esperando',
      destructive: true,
    );
    if (ok) _cancel?.cancel();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_generating,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _generating) _askCancel();
      },
      child: DiscardGuard(
        dirty: !_generating && (_farmId != null || _note.text.trim().isNotEmpty),
        what: 'o relatório',
        message: 'O que você escolheu será perdido.',
        child: Scaffold(
          appBar: AppBar(title: const Text('Gerar relatório')),
          body: _generating ? _progress(context) : _form(context),
          bottomNavigationBar: _generating ? null : _submitBar(),
        ),
      ),
    );
  }

  // --- progresso ----------------------------------------------------------

  Widget _progress(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final minutes = _elapsed.inMinutes;
    final seconds = (_elapsed.inSeconds % 60).toString().padLeft(2, '0');
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Surface(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Gerando o relatório', style: texts.titleLarge),
              const SizedBox(height: 4),
              Text(
                _useAi
                    ? 'Com a síntese da IA pode levar até 5 minutos.'
                    : 'Sem a síntese da IA costuma levar poucos segundos.',
                style: texts.bodyLarge?.copyWith(color: AppColors.textoSecundario),
              ),
              const SizedBox(height: 16),
              if (!MediaQuery.disableAnimationsOf(context)) ...[
                const LinearProgressIndicator(),
                const SizedBox(height: 12),
              ],
              Semantics(
                label: 'Tempo de espera $minutes minutos e $seconds segundos',
                child: Text(
                  'Esperando há $minutes:$seconds',
                  style: texts.titleMedium,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const AppAlert(
          kind: AlertKind.info,
          message: 'Precisa de sinal durante toda a geração. Se a conexão cair, o '
              'relatório pode ficar pronto no servidor mesmo assim: confira a lista '
              'antes de gerar de novo.',
        ),
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: _askCancel,
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          child: const Text('Cancelar'),
        ),
      ],
    );
  }

  // --- formulário ---------------------------------------------------------

  List<Farm> get _farms => AppScope.of(context).agenda.snapshot?.farms ?? const [];

  List<Field> get _fieldsOfFarm =>
      (AppScope.of(context).agenda.snapshot?.fields ?? const <Field>[])
          .where((f) => f.farmId == _farmId)
          .toList();

  Widget _form(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final farm = _farms.where((f) => f.id == _farmId).firstOrNull;
    final field = _fieldsOfFarm.where((f) => f.id == _fieldId).firstOrNull;
    final cycle = _cycles.where((c) => c.id == _cycleId).firstOrNull;
    final noFarms = _farms.isEmpty;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_error != null) ...[
          AppAlert(message: _error!),
          const SizedBox(height: 16),
        ],
        if (_notice != null) ...[
          AppAlert(kind: AlertKind.info, message: _notice!),
          const SizedBox(height: 16),
        ],
        Surface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const FormSection(
                number: 1,
                title: 'Qual talhão',
                description: 'Fazenda, talhão e, se quiser, a safra.',
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const FieldLabel('Fazenda'),
                    FieldBox(
                      text: farm?.name ?? (noFarms ? 'Nenhuma fazenda salva no aparelho' : 'Selecione'),
                      placeholder: farm == null,
                      icon: LucideIcons.chevronDown,
                      onTap: noFarms
                          ? () {}
                          : () async {
                              final id = await _pick<int>(
                                context,
                                'Fazenda',
                                [for (final f in _farms) (f.id, f.name, f.place)],
                                _farmId,
                              );
                              if (id != null) _chooseFarm(id);
                            },
                    ),
                    if (_showErrors && _farmId == null) const _FieldError('Escolha a fazenda.'),
                    const SizedBox(height: 16),
                    const FieldLabel('Talhão'),
                    FieldBox(
                      text: field?.identification ??
                          (_farmId == null ? 'Escolha a fazenda antes' : 'Selecione'),
                      placeholder: field == null,
                      icon: LucideIcons.chevronDown,
                      onTap: _farmId == null
                          ? () {}
                          : () async {
                              final id = await _pick<int>(
                                context,
                                'Talhão',
                                [for (final f in _fieldsOfFarm) (f.id, f.identification, null)],
                                _fieldId,
                              );
                              if (id != null) _chooseField(id);
                            },
                    ),
                    if (_showErrors && _fieldId == null)
                      const _FieldError('Escolha o talhão do relatório.'),
                    const SizedBox(height: 16),
                    const FieldLabel('Safra', optional: true),
                    FieldBox(
                      text: cycle?.name ?? _cyclePlaceholder(),
                      placeholder: cycle == null,
                      icon: LucideIcons.chevronDown,
                      onTap: _fieldId == null || _cycles.isEmpty
                          ? () {}
                          : () async {
                              final id = await _pick<int>(
                                context,
                                'Safra',
                                [for (final c in _cycles) (c.id, c.name, c.active ? 'Em andamento' : 'Encerrada')],
                                _cycleId,
                                clearLabel: 'Nenhuma safra',
                                onClear: () => setState(() => _cycleId = null),
                              );
                              if (id != null) setState(() => _cycleId = id);
                            },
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
                title: 'O que vai no PDF',
                description: 'O tipo do relatório e a síntese da IA.',
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const FieldLabel('Tipo de relatório'),
                    FieldBox(
                      text: _type.label,
                      icon: LucideIcons.chevronDown,
                      onTap: () async {
                        final wire = await _pick<String>(
                          context,
                          'Tipo de relatório',
                          [for (final t in ReportType.values) (t.wire, t.label, null)],
                          _type.wire,
                        );
                        if (wire != null) setState(() => _type = ReportType.fromWire(wire));
                      },
                    ),
                    const SizedBox(height: 16),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Incluir síntese da IA', style: texts.labelLarge),
                              const SizedBox(height: 2),
                              Text(
                                'Acrescenta resumo da propriedade, análise do ciclo e '
                                'recomendações. Demora mais e precisa de sinal. Se a IA '
                                'falhar, o relatório sai sem a síntese.',
                                style: texts.bodySmall?.copyWith(color: AppColors.textoSecundario),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Semantics(
                          label: 'Incluir síntese da IA',
                          child: Switch(value: _useAi, onChanged: (v) => setState(() => _useAi = v)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const FieldLabel('Observação', optional: true),
                    AppTextField(
                      controller: _note,
                      multiline: true,
                      textCapitalization: TextCapitalization.sentences,
                      onChanged: (_) => setState(() {}),
                      hint: 'Texto que entra no fim do relatório',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _cyclePlaceholder() {
    if (_fieldId == null) return 'Escolha o talhão antes';
    if (_loadingCycles) return 'Carregando…';
    if (_cycles.isEmpty) return 'Nenhuma safra';
    return 'Nenhuma (opcional)';
  }

  Widget _submitBar() {
    return Material(
      color: AppColors.cartao,
      child: Container(
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.divisoria))),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: SafeArea(
          top: false,
          child: FilledButton.icon(
            onPressed: _submit,
            icon: const Icon(LucideIcons.filePlus, size: 18),
            label: const Text('Gerar PDF'),
          ),
        ),
      ),
    );
  }
}

/// Mensagem de campo obrigatório no mesmo desenho do [AppTextField].
class _FieldError extends StatelessWidget {
  const _FieldError(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Semantics(
        liveRegion: true,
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
                message,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.erroForte,
                      fontWeight: FontWeight.w500,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Folha de escolha: uma linha por opção (id, nome, detalhe). [onClear]
/// acrescenta a opção que desmarca, para campo opcional.
Future<T?> _pick<T>(
  BuildContext context,
  String title,
  List<(T, String, String?)> options,
  T? selected, {
  String? clearLabel,
  VoidCallback? onClear,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.modal)),
    ),
    builder: (sheetContext) {
      final height = MediaQuery.sizeOf(sheetContext).height * 0.7;
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: height),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SurfaceTitle(title),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  if (clearLabel != null)
                    ListRow(
                      title: clearLabel,
                      onTap: () {
                        onClear?.call();
                        Navigator.of(sheetContext).pop();
                      },
                    ),
                  for (final (value, label, detail) in options)
                    ListRow(
                      title: label,
                      subtitle: detail,
                      trailing: value == selected
                          ? const Icon(LucideIcons.check, size: 18, color: AppColors.marca)
                          : null,
                      onTap: () => Navigator.of(sheetContext).pop(value),
                    ),
                  if (options.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Nada para escolher aqui.'),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/surface.dart';
import '../common/error_text.dart';
import 'soil_models.dart';
import 'soil_repository.dart';

/// Diagnóstico do talhão a partir do laudo (`DiagnosticoLaudoDialog` do web).
/// Abrir a tela já gera: a escolha foi feita no botão "Gerar diagnóstico". O
/// plano sai das camadas do aparelho, sem sinal; os cálculos entram no histórico
/// como automáticos quando o servidor receber o pedido, e trocam os automáticos
/// anteriores deste laudo (os que o agrônomo salvou ficam).
class SoilDiagnosisPage extends StatefulWidget {
  const SoilDiagnosisPage({super.key, required this.analysis, required this.repository});

  final SoilAnalysis analysis;
  final SoilRepository repository;

  @override
  State<SoilDiagnosisPage> createState() => _SoilDiagnosisPageState();
}

class _SoilDiagnosisPageState extends State<SoilDiagnosisPage> {
  SoilDiagnosis? _result;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    setState(() => _error = null);
    try {
      final result = await widget.repository.diagnose(widget.analysis.id);
      if (!mounted) return;
      setState(() => _result = result);
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final result = _result;
    return Scaffold(
      appBar: AppBar(title: const Text('Diagnóstico do laudo')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Surface(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(widget.analysis.fileName, style: texts.titleLarge, maxLines: 3, overflow: TextOverflow.ellipsis),
                ),
                const SizedBox(height: 4),
                Text(
                  'Os cálculos entram no histórico como automáticos, quando o aparelho enviar o pedido ao servidor (com sinal), e trocam os automáticos anteriores deste laudo. Os que você salvou ficam.',
                  style: texts.bodySmall?.copyWith(color: AppColors.textoSecundario),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (_error != null)
            AppAlert(
              message: errorText(_error!, 'Não foi possível gerar o diagnóstico. Tente de novo.'),
              actionLabel: 'Tentar de novo',
              onAction: _run,
            )
          else if (result == null)
            const Surface(
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Calculando a partir das camadas do laudo…'),
                  SizedBox(height: 12),
                  Skeleton(height: 16),
                  SizedBox(height: 8),
                  Skeleton(height: 16, width: 200),
                ],
              ),
            )
          else ...[
            Surface(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SurfaceTitle(
                    result.generated.isEmpty
                        ? 'Nenhum cálculo gerado'
                        : result.generated.length == 1
                            ? '1 cálculo para o histórico'
                            : '${result.generated.length} cálculos para o histórico',
                  ),
                  if (result.generated.isNotEmpty)
                    RowList(
                      children: [
                        for (final g in result.generated)
                          ListRow(
                            title: calculationMethodLabel(g.method),
                            subtitle: g.layer,
                            leading: const Icon(LucideIcons.circleCheck, size: 16, color: AppColors.sucessoForte),
                          ),
                      ],
                    ),
                ],
              ),
            ),
            if (result.pending.isNotEmpty) ...[
              const SizedBox(height: 16),
              Surface(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SurfaceTitle('Pendências'),
                    RowList(
                      children: [
                        for (final p in result.pending)
                          _NoteRow(text: p),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            Text(
              'A calagem sai como a necessidade do manual para PRNT 100%: ajuste pelo PRNT do calcário comprado na calculadora.',
              style: texts.bodySmall?.copyWith(color: AppColors.textoSecundario),
            ),
          ],
        ],
      ),
    );
  }
}

/// Pendência por extenso: o motivo é o dado, então não se corta em duas linhas.
class _NoteRow extends StatelessWidget {
  const _NoteRow({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(LucideIcons.triangleAlert, size: 16, color: AppColors.alertaForte),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyLarge)),
        ],
      ),
    );
  }
}

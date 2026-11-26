import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/sync/conflict_resolver.dart';
import '../../core/sync/pending_sends.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/surface.dart';
import '../agenda/sync_job_tile.dart' show PendingLabel;
import 'field_labels.dart';

/// Conflito: o registro mudou no servidor antes de a alteração subir. Mostra,
/// campo por campo, a versão da pessoa e a do servidor, e só envia ou descarta
/// depois da escolha dela.
class ConflictPage extends StatefulWidget {
  const ConflictPage({super.key, required this.item});

  final PendingItem item;

  @override
  State<ConflictPage> createState() => _ConflictPageState();
}

class _ConflictPageState extends State<ConflictPage> {
  /// Campos em que a pessoa escolheu o valor do servidor.
  final Set<String> _server = {};
  bool _busy = false;

  ConflictData get _data => widget.item.conflict!;

  List<String> get _fields => [for (final f in _data.fields) f.field];

  bool get _allServer => _fields.isNotEmpty && _fields.every(_server.contains);

  void _setAll(bool server) => setState(() {
    _server
      ..clear()
      ..addAll(server ? _fields : const []);
  });

  void _set(String field, bool server) => setState(() {
    server ? _server.add(field) : _server.remove(field);
  });

  Future<void> _confirm() async {
    final scope = AppScope.of(context);
    final navigator = Navigator.of(context);
    setState(() => _busy = true);
    try {
      if (_allServer) {
        final ok = await showConfirmDialog(
          context,
          title: 'Usar a versão do servidor?',
          message: 'A sua alteração não será enviada e o registro passa a ser o do servidor.',
          confirmLabel: 'Usar a do servidor',
          destructive: true,
        );
        if (!ok) return;
        await scope.pending.conflicts.useServer(_data.seq);
      } else {
        await scope.pending.conflicts.keepMine(_data.seq, useServerFor: _server);
      }
      if (navigator.mounted) navigator.pop();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _actionLabel => _allServer
      ? 'Usar a do servidor'
      : _server.isEmpty
      ? 'Manter a minha'
      : 'Enviar com as minhas escolhas';

  @override
  Widget build(BuildContext context) {
    final label = PendingLabel.of(widget.item);
    final fields = _data.fields;
    return Scaffold(
      appBar: AppBar(title: const Text('Conflito')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          PageHeader(title: label.title),
          const SizedBox(height: 16),
          if (label.subtitle != null) ...[
            Surface(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: DetailLine(label: 'Registro', value: label.subtitle),
            ),
            const SizedBox(height: 16),
          ],
          const AppAlert(
            kind: AlertKind.warning,
            message: 'Este registro mudou no servidor antes de a sua alteração subir. Escolha, em cada campo, qual versão fica.',
          ),
          const SizedBox(height: 16),
          if (fields.length > 1) ...[
            _WholeRecordChoice(
              allMine: _server.isEmpty,
              allServer: _allServer,
              onChanged: _setAll,
            ),
            const SizedBox(height: 16),
          ],
          for (final f in fields) ...[
            _FieldCard(
              conflict: f,
              useServer: _server.contains(f.field),
              onChanged: (server) => _set(f.field, server),
            ),
            const SizedBox(height: 16),
          ],
          Surface(
            padding: const EdgeInsets.all(16),
            child: FilledButton(
              onPressed: _busy ? null : _confirm,
              child: Text(_actionLabel),
            ),
          ),
        ],
      ),
    );
  }
}

/// Escolha pelo registro inteiro: todas as versões minhas ou todas do servidor.
class _WholeRecordChoice extends StatelessWidget {
  const _WholeRecordChoice({required this.allMine, required this.allServer, required this.onChanged});

  final bool allMine;
  final bool allServer;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SectionBlock(
      title: 'Registro inteiro',
      child: Surface(
        padding: const EdgeInsets.all(12),
        child: SizedBox(
          width: double.infinity,
          child: SegmentedButton<bool>(
            emptySelectionAllowed: true,
            showSelectedIcon: true,
            style: SegmentedButton.styleFrom(minimumSize: const Size(0, 48)),
            segments: const [
              ButtonSegment(value: false, label: Text('Minha versão')),
              ButtonSegment(value: true, label: Text('Do servidor')),
            ],
            selected: {
              if (allMine) false,
              if (allServer) true,
            },
            onSelectionChanged: (s) {
              if (s.isNotEmpty) onChanged(s.first);
            },
          ),
        ),
      ),
    );
  }
}

class _FieldCard extends StatelessWidget {
  const _FieldCard({required this.conflict, required this.useServer, required this.onChanged});

  final FieldConflict conflict;
  final bool useServer;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SurfaceTitle(fieldLabel(conflict.field)),
          _VersionRow(
            label: 'Sua versão',
            value: fieldValueText(conflict.mine),
            selected: !useServer,
            onTap: () => onChanged(false),
          ),
          const Divider(height: 1),
          _VersionRow(
            label: 'Versão do servidor',
            value: fieldValueText(conflict.server),
            selected: useServer,
            onTap: () => onChanged(true),
          ),
        ],
      ),
    );
  }
}

/// Uma das duas versões de um campo; a marcada leva ícone e o texto "Fica esta".
class _VersionRow extends StatelessWidget {
  const _VersionRow({required this.label, required this.value, required this.selected, required this.onTap});

  final String label;
  final String value;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                Icon(
                  selected ? LucideIcons.circleCheck : LucideIcons.circle,
                  size: 20,
                  color: selected ? AppColors.marca : AppColors.textoSecundario,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        selected ? '$label, fica esta' : label,
                        style: texts.labelMedium?.copyWith(color: AppColors.textoSecundario),
                      ),
                      Text(value, style: texts.bodyLarge?.copyWith(fontWeight: FontWeight.w500)),
                    ],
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

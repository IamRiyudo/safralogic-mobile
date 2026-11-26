import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/data/paged_list.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/form_parts.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/status_badge.dart';
import '../../core/widgets/surface.dart';
import '../agenda/models.dart';
import '../common/error_text.dart';
import '../common/paged_footer.dart';
import 'library_item_page.dart';
import 'library_repository.dart';
import 'library_types.dart';

/// Biblioteca agrícola (`BibliotecaAgricolaPage` do web): catálogo de pragas,
/// doenças e deficiências, lido do aparelho, com busca por nome (sem acento),
/// filtro de tipo, cadastrar, editar e excluir. Tudo vale sem sinal: o motor
/// envia depois, e o item novo já aparece para escolher numa visita.
/// Ligue na aba "Mais" com `Navigator.push(MaterialPageRoute(builder: (_) => const LibraryPage()))`.
class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key, this.repository});

  /// Troca nos testes; em produção sai do `AppScope`.
  final LibraryRepository? repository;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  late final LibraryRepository _repo;
  late final PagedList<LibraryItem> _list;
  bool _ready = false;

  final _search = TextEditingController();
  Timer? _debounce;
  LibraryType? _type;
  String _query = '';
  String? _error;
  StreamSubscription<void>? _changes;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    final local = AppScope.of(context).local;
    _repo = widget.repository ?? LibraryRepository(local: local);
    _list = PagedList((page) => _repo.listPage(page, type: _type, name: _query))..refresh();
    // Dado que desce do servidor ou muda em outra tela relê a lista.
    _changes = local.changes.listen((_) => _list.refresh());
  }

  @override
  void dispose() {
    _changes?.cancel();
    _debounce?.cancel();
    _search.dispose();
    _list.dispose();
    super.dispose();
  }

  void _onSearch(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      _query = value.trim();
      _list.refresh();
    });
  }

  void _setType(LibraryType? type) {
    if (_type == type) return;
    setState(() => _type = type);
    _list.refresh();
  }

  Future<void> _edit([LibraryItem? item]) async {
    final saved = await Navigator.of(context).push<LibraryItem>(
      MaterialPageRoute(builder: (_) => LibraryItemPage(repository: _repo, item: item)),
    );
    if (saved == null || !mounted) return;
    setState(() => _error = null);
    await _list.refresh();
  }

  Future<void> _delete(LibraryItem item) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Excluir item da biblioteca',
      message: '${item.name} deixa de aparecer como opção de diagnóstico nas visitas '
          'técnicas. Não dá para desfazer.',
      confirmLabel: 'Excluir',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final toast = AppToast.of(context);
    try {
      await _repo.delete(item.id);
      if (!mounted) return;
      setState(() => _error = null);
      toast.show('Item excluído', description: item.name);
      await _list.refresh();
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() => _error = errorText(e, 'Não foi possível excluir o item.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Biblioteca agrícola')),
      body: ListenableBuilder(
        listenable: _list,
        builder: (context, _) {
          return RefreshIndicator(
            onRefresh: _list.refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                const PageHeader(title: 'Biblioteca agrícola'),
                const SizedBox(height: 16),
                if (_error != null) ...[
                  AppAlert(message: _error!),
                  const SizedBox(height: 16),
                ],
                _tools(),
                const SizedBox(height: 16),
                _content(context),
              ],
            ),
          );
        },
      ),
    );
  }

  /// A contagem só aparece junto da busca ou do filtro, onde ajuda a decidir.
  String? _foundCount() {
    if (_list.isFirstLoad || (_list.error != null && _list.items.isEmpty)) return null;
    if (_type == null && _query.isEmpty) return null;
    if (_list.total == 0) return 'Nenhum item com esse filtro';
    return _list.total == 1 ? '1 item encontrado' : '${_list.total} itens encontrados';
  }

  Widget _tools() {
    return Surface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FieldLabel('Buscar por nome'),
          AppTextField(
            controller: _search,
            hint: 'Ferrugem, lagarta, falta de boro',
            onChanged: _onSearch,
            textInputAction: TextInputAction.search,
          ),
          const SizedBox(height: 16),
          const FieldLabel('Tipo'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              TypeChoice(label: 'Todos', selected: _type == null, onTap: () => _setType(null)),
              for (final t in LibraryType.values)
                TypeChoice(label: t.label, selected: _type == t, onTap: () => _setType(t)),
            ],
          ),
          if (_foundCount() != null) ...[
            const SizedBox(height: 12),
            Text(
              _foundCount()!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textoSecundario),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _edit,
            icon: const Icon(LucideIcons.plus, size: 18),
            label: const Text('Cadastrar item'),
          ),
        ],
      ),
    );
  }

  Widget _content(BuildContext context) {
    if (_list.isFirstLoad) {
      return const Surface(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Skeleton(height: 18, width: 200),
            SizedBox(height: 8),
            Skeleton(height: 14, width: 80),
            SizedBox(height: 24),
            Skeleton(height: 18, width: 160),
            SizedBox(height: 8),
            Skeleton(height: 14, width: 80),
          ],
        ),
      );
    }
    if (_list.items.isEmpty && _list.error != null) {
      return Surface(
        padding: const EdgeInsets.all(16),
        child: AppAlert(
          message: errorText(_list.error!, 'Não deu para carregar a biblioteca agrícola.'),
          actionLabel: 'Tentar de novo',
          onAction: _list.refresh,
        ),
      );
    }
    if (_list.items.isEmpty) {
      final filtered = _type != null || _query.isNotEmpty;
      return Surface(
        child: EmptyState(
          icon: LucideIcons.bookOpen,
          title: filtered ? 'Nenhum item encontrado' : 'Nenhum item cadastrado',
          message: filtered
              ? 'Mude a busca ou o tipo.'
              : 'Pragas, doenças e deficiências cadastradas aqui ficam disponíveis para o diagnóstico nas visitas técnicas.',
          action: filtered ? null : FilledButton(onPressed: _edit, child: const Text('Cadastrar item')),
        ),
      );
    }
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RowList(children: [for (final i in _list.items) _row(i)]),
          const Divider(),
          PagedFooter<LibraryItem>(list: _list, noun: 'itens'),
        ],
      ),
    );
  }

  Widget _row(LibraryItem item) {
    final label = LibraryType.fromWire(item.type)?.label;
    return ListRow(
      title: item.name,
      meta: label == null ? null : StatusBadge(label),
      trailing: IconButton(
        tooltip: 'Excluir ${item.name}',
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        onPressed: () => _delete(item),
        icon: const Icon(LucideIcons.trash2, size: 18, color: AppColors.erroForte),
      ),
      onTap: () => _edit(item),
    );
  }
}

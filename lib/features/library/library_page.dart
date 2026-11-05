import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/api/api_client.dart';
import '../../core/data/paged_list.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alert.dart';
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
/// doenças e deficiências, paginado no servidor, com busca por nome, filtro de
/// tipo, cadastrar, editar e excluir. Sem sinal mostra a cópia que a agenda
/// guarda no aparelho, só para ler.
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
  String? _success;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    _repo = widget.repository ?? LibraryRepository(dio: AppScope.of(context).api.dio);
    _list = PagedList((page) => _repo.listPage(page, type: _type, name: _query))..refresh();
  }

  @override
  void dispose() {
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

  bool get _offline =>
      _list.items.isEmpty && _list.error != null && isNetworkError(_list.error!);

  /// Cópia salva pela agenda, filtrada aqui, para ler sem sinal.
  List<LibraryItem> get _cached {
    final all = AppScope.of(context).agenda.snapshot?.library ?? const <LibraryItem>[];
    final q = _query.toLowerCase();
    return all
        .where((i) => (_type == null || i.type == _type!.wire) && i.name.toLowerCase().contains(q))
        .toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  /// A agenda guarda a biblioteca para o seletor da visita; depois de mudar,
  /// manda ela baixar de novo para o seletor não ficar defasado.
  void _syncAgenda() => unawaited(AppScope.of(context).agenda.refresh());

  Future<void> _edit([LibraryItem? item]) async {
    final saved = await Navigator.of(context).push<LibraryItem>(
      MaterialPageRoute(builder: (_) => LibraryItemPage(repository: _repo, item: item)),
    );
    if (saved == null || !mounted) return;
    setState(() {
      _error = null;
      _success = item == null ? 'Item cadastrado: ${saved.name}.' : 'Item salvo: ${saved.name}.';
    });
    _syncAgenda();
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
    try {
      await _repo.delete(item.id);
      if (!mounted) return;
      setState(() {
        _error = null;
        _success = 'Item excluído: ${item.name}.';
      });
      _syncAgenda();
      await _list.refresh();
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _success = null;
        _error = errorText(e, 'Não foi possível excluir o item.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Biblioteca agrícola')),
      body: ListenableBuilder(
        listenable: _list,
        builder: (context, _) {
          final subtitle = _subtitle();
          return RefreshIndicator(
            onRefresh: _list.refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                PageHeader(title: 'Biblioteca agrícola', subtitle: subtitle),
                const SizedBox(height: 16),
                if (_success != null) ...[
                  AppAlert(kind: AlertKind.success, message: _success!),
                  const SizedBox(height: 16),
                ],
                if (_error != null) ...[
                  AppAlert(message: _error!),
                  const SizedBox(height: 16),
                ],
                if (_offline) ...[
                  const AppAlert(
                    kind: AlertKind.warning,
                    message: 'Sem sinal. Mostrando a cópia salva no aparelho, só para ler. '
                        'Cadastrar, editar e excluir precisam de sinal.',
                  ),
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

  String? _subtitle() {
    if (_list.isFirstLoad) return null;
    if (_offline) return '${_cached.length} no aparelho';
    if (_list.error != null && _list.items.isEmpty) return null;
    final filtered = _type != null || _query.isNotEmpty;
    if (_list.total == 0) return filtered ? 'Nenhum item com esse filtro' : 'Nenhum item cadastrado ainda';
    return _list.total == 1 ? '1 item no catálogo' : '${_list.total} itens no catálogo';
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
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _offline ? null : _edit,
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
    if (_offline) {
      final cached = _cached;
      if (cached.isEmpty) {
        return const Surface(
          child: EmptyState(
            icon: LucideIcons.wifiOff,
            title: 'Nada salvo no aparelho',
            message: 'Conecte-se para baixar a biblioteca.',
          ),
        );
      }
      return Surface(child: RowList(children: [for (final i in cached) _row(i, editable: false)]));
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

  Widget _row(LibraryItem item, {bool editable = true}) {
    final label = LibraryType.fromWire(item.type)?.label;
    return ListRow(
      title: item.name,
      meta: label == null ? null : StatusBadge(label),
      trailing: editable
          ? IconButton(
              tooltip: 'Excluir ${item.name}',
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              onPressed: () => _delete(item),
              icon: const Icon(LucideIcons.trash2, size: 18, color: AppColors.erroForte),
            )
          : null,
      onTap: editable ? () => _edit(item) : null,
    );
  }
}

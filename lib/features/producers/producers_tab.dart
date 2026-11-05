import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/data/paged_list.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/form_parts.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/status_badge.dart';
import '../field/field_situation.dart';
import '../registers/paged_surface.dart';
import 'producer_form_page.dart';
import 'producer_models.dart';
import 'producer_page.dart';
import 'producers_repository.dart';

/// Produtores do agrônomo (`ProdutoresPage` do web): busca no servidor por
/// nome ou documento, 20 por página, "Novo produtor" e a ficha ao tocar.
class ProducersTab extends StatefulWidget {
  const ProducersTab({super.key, this.repository});

  /// Troca nos testes; em produção sai do `AppScope`.
  final ProducersRepository? repository;

  @override
  State<ProducersTab> createState() => _ProducersTabState();
}

class _ProducersTabState extends State<ProducersTab> {
  final _search = TextEditingController();
  Timer? _debounce;
  late ProducersRepository _repo;
  late PagedList<Producer> _list;
  bool _ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    _repo = widget.repository ?? ProducersRepository(dio: AppScope.of(context).api.dio);
    _list = _newList('');
  }

  PagedList<Producer> _newList(String query) =>
      PagedList<Producer>(_repo.loader(query: query))..refresh();

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _list.dispose();
    super.dispose();
  }

  void _onSearch(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      final old = _list;
      setState(() => _list = _newList(value));
      old.dispose();
    });
  }

  Future<void> _create() async {
    final saved = await Navigator.of(context).push<Producer>(
      MaterialPageRoute(builder: (_) => ProducerFormPage(repository: widget.repository)),
    );
    if (saved != null) await _list.refresh();
  }

  Future<void> _open(Producer p) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => ProducerPage(producerId: p.id, repository: widget.repository)),
    );
    if (mounted) await _list.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final searching = _search.text.trim().isNotEmpty;
    return RefreshIndicator(
      onRefresh: _list.refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          PagedSurface<Producer>(
            list: _list,
            noun: 'produtores',
            header: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const FieldLabel('Buscar produtor'),
                  AppTextField(
                    controller: _search,
                    hint: 'Nome ou documento',
                    textInputAction: TextInputAction.search,
                    onChanged: _onSearch,
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _create,
                    icon: const Icon(LucideIcons.plus, size: 16),
                    label: const Text('Novo produtor'),
                  ),
                ],
              ),
            ),
            empty: searching
                ? EmptyState(
                    icon: LucideIcons.searchX,
                    title: 'Nada encontrado para “${_search.text.trim()}”',
                    message: 'Busque pelo nome ou pelo documento do produtor.',
                    action: OutlinedButton(
                      onPressed: () {
                        _search.clear();
                        _onSearch('');
                      },
                      child: const Text('Limpar busca'),
                    ),
                  )
                : EmptyState(
                    icon: LucideIcons.users,
                    title: 'Nenhum produtor cadastrado',
                    message: 'Fazendas e talhões ficam ligados a um produtor.',
                    action: FilledButton(onPressed: _create, child: const Text('Cadastrar produtor')),
                  ),
            itemBuilder: (context, p) => ListRow(
              title: p.name,
              subtitle: p.email,
              onTap: () => _open(p),
              meta: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  StatusBadge(plural(p.farmCount, 'fazenda', 'fazendas')),
                  if (p.documentType != null) StatusBadge(p.documentLabel),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

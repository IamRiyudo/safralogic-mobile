import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/data/paged_list.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/form_parts.dart';
import '../../core/widgets/list_rows.dart';
import 'paged_surface.dart';

/// Escolha de um registro numa lista paginada, com busca opcional no servidor
/// (o produtor da fazenda, a fazenda do talhão). Devolve o escolhido ao fechar.
class EntityPickerPage<T> extends StatefulWidget {
  const EntityPickerPage({
    super.key,
    required this.title,
    required this.loaderFor,
    required this.titleOf,
    required this.subtitleOf,
    required this.noun,
    this.searchLabel,
    this.emptyMessage = 'Cadastre um antes de continuar.',
  });

  final String title;

  /// Loader para o termo digitado (vazio = tudo).
  final PageLoader<T> Function(String query) loaderFor;
  final String Function(T item) titleOf;
  final String? Function(T item) subtitleOf;
  final String noun;

  /// Rótulo do campo de busca; nulo = sem busca.
  final String? searchLabel;
  final String emptyMessage;

  @override
  State<EntityPickerPage<T>> createState() => _EntityPickerPageState<T>();
}

class _EntityPickerPageState<T> extends State<EntityPickerPage<T>> {
  final _search = TextEditingController();
  Timer? _debounce;
  late PagedList<T> _list = _newList('');

  PagedList<T> _newList(String query) =>
      PagedList<T>(widget.loaderFor(query))..refresh();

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
      setState(() => _list = _newList(value.trim()));
      old.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.searchLabel;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          PagedSurface<T>(
            list: _list,
            noun: widget.noun,
            header: label == null
                ? null
                : Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FieldLabel(label),
                        AppTextField(
                          controller: _search,
                          textInputAction: TextInputAction.search,
                          onChanged: _onSearch,
                        ),
                      ],
                    ),
                  ),
            empty: EmptyState(
              icon: LucideIcons.searchX,
              title: _search.text.trim().isEmpty
                  ? 'Nada cadastrado ainda'
                  : 'Nada encontrado para “${_search.text.trim()}”',
              message: _search.text.trim().isEmpty ? widget.emptyMessage : null,
            ),
            itemBuilder: (context, item) => ListRow(
              title: widget.titleOf(item),
              subtitle: widget.subtitleOf(item),
              onTap: () => Navigator.of(context).pop(item),
            ),
          ),
        ],
      ),
    );
  }
}

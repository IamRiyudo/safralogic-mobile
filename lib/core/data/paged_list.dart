import 'package:flutter/foundation.dart';

/// Uma página do backend (`Page` do Spring).
class PageResult<T> {
  const PageResult({
    required this.items,
    required this.totalElements,
    required this.pageNumber,
    required this.isLast,
  });

  factory PageResult.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic>) fromItem,
  ) {
    final content = (json['content'] as List?) ?? const [];
    // O backend serializa em VIA_DTO: os totais vêm dentro de `page`.
    final meta = json['page'] is Map ? json['page'] as Map : json;
    final page = (meta['number'] as num?)?.toInt() ?? 0;
    final totalPages = (meta['totalPages'] as num?)?.toInt() ?? 1;
    return PageResult(
      items: content.cast<Map<String, dynamic>>().map(fromItem).toList(),
      totalElements: (meta['totalElements'] as num?)?.toInt() ?? content.length,
      pageNumber: page,
      isLast: (json['last'] as bool?) ?? page + 1 >= totalPages,
    );
  }

  final List<T> items;
  final int totalElements;
  final int pageNumber;
  final bool isLast;

  /// A mesma página com os itens trocados por outro tipo.
  PageResult<R> withItems<R>(List<R> next) => PageResult(
        items: next,
        totalElements: totalElements,
        pageNumber: pageNumber,
        isLast: isLast,
      );
}

/// Busca uma página pelo número, começando em zero.
typedef PageLoader<T> = Future<PageResult<T>> Function(int page);

/// Lista que cresce sob demanda: carrega a primeira página e acrescenta as
/// seguintes pelo botão "Carregar mais". Nunca descarta o que já foi carregado
/// quando uma página seguinte falha.
class PagedList<T> extends ChangeNotifier {
  PagedList(this._load);

  final PageLoader<T> _load;

  final List<T> _items = [];
  int _nextPage = 0;
  int _total = 0;
  bool _hasMore = true;
  bool _loading = false;
  Object? _error;

  List<T> get items => List.unmodifiable(_items);
  int get total => _total;
  bool get hasMore => _hasMore;
  bool get loading => _loading;
  Object? get error => _error;

  /// Ainda não há nada para mostrar: a tela usa o esqueleto.
  bool get isFirstLoad => _loading && _items.isEmpty;

  Future<void> refresh() async {
    _nextPage = 0;
    _hasMore = true;
    await _fetch(replace: true);
  }

  Future<void> loadMore() async {
    if (_loading || !_hasMore) return;
    await _fetch(replace: false);
  }

  Future<void> _fetch({required bool replace}) async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final page = await _load(_nextPage);
      if (replace) _items.clear();
      _items.addAll(page.items);
      _total = page.totalElements;
      _hasMore = !page.isLast;
      _nextPage = page.pageNumber + 1;
    } on Exception catch (e) {
      _error = e;
    }
    _loading = false;
    notifyListeners();
  }
}

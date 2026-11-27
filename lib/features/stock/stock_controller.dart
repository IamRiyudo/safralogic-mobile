import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../core/data/paged_list.dart';
import 'stock_models.dart';
import 'stock_repository.dart';

/// Lista de insumos: busca (com pausa na digitação), fazenda e "só abaixo do
/// mínimo". Mudar um filtro volta à primeira página.
class StockListController extends ChangeNotifier {
  StockListController(
    this._repo, {
    this.debounce = const Duration(milliseconds: 300),
  }) {
    items = PagedList<StockItem>(
      (page) => _repo.items(
        farmId: _farmId,
        query: _query,
        belowMinimum: _belowMinimum,
        page: page,
      ),
    );
    items.addListener(notifyListeners);
  }

  final StockRepository _repo;
  final Duration debounce;
  late final PagedList<StockItem> items;

  int? _farmId;
  String _query = '';
  bool _belowMinimum = false;
  Timer? _timer;

  int? get farmId => _farmId;
  String get query => _query;
  bool get belowMinimum => _belowMinimum;

  /// Há filtro aplicado: o vazio vira "Nenhum insumo encontrado".
  bool get filtering =>
      _query.trim().isNotEmpty || _belowMinimum || _farmId != null;

  Future<void> refresh() => items.refresh();

  Future<void> setFarm(int? id) {
    _farmId = id;
    notifyListeners();
    return items.refresh();
  }

  Future<void> setBelowMinimum(bool value) {
    _belowMinimum = value;
    notifyListeners();
    return items.refresh();
  }

  /// A busca só vai ao servidor depois de uma pausa na digitação.
  Future<void> setQuery(String value) {
    _timer?.cancel();
    final done = Completer<void>();
    _timer = Timer(debounce, () {
      _query = value.trim();
      notifyListeners();
      items.refresh().whenComplete(done.complete);
    });
    return done.future;
  }

  @override
  void dispose() {
    _timer?.cancel();
    items.removeListener(notifyListeners);
    items.dispose();
    super.dispose();
  }
}

/// Ficha de um insumo: os dados, o extrato e o envio de entrada e ajuste. Depois
/// de gravar, busca de novo o saldo e o extrato.
class StockItemController extends ChangeNotifier {
  StockItemController(this._repo, {required this.itemId}) {
    movements = PagedList<StockMovement>(
      (page) => _repo.movements(itemId, page: page),
    );
    movements.addListener(notifyListeners);
  }

  final StockRepository _repo;
  final int itemId;
  late final PagedList<StockMovement> movements;

  StockItem? _item;
  Object? _error;
  bool _loading = false;

  StockItem? get item => _item;
  Object? get error => _error;
  bool get loading => _loading;

  bool get notFound =>
      _error is DioException &&
      (_error! as DioException).response?.statusCode == 404;

  Future<void> load() async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _item = await _repo.item(itemId);
    } on Object catch (e) {
      _error = e;
    }
    _loading = false;
    notifyListeners();
    if (_item != null) await movements.refresh();
  }

  /// Lança [DioException] se o servidor recusar ou não houver sinal.
  Future<void> registerEntry({
    required num quantity,
    required num unitCost,
    required DateTime date,
    String? note,
  }) async {
    await _repo.registerEntry(
      itemId,
      quantity: quantity,
      unitCost: unitCost,
      date: _isoDate(date),
      note: note,
    );
    await load();
  }

  Future<void> adjust({
    required num countedBalance,
    required String reason,
  }) async {
    await _repo.adjust(itemId, countedBalance: countedBalance, reason: reason);
    await load();
  }

  static String _isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  void dispose() {
    movements.removeListener(notifyListeners);
    movements.dispose();
    super.dispose();
  }
}

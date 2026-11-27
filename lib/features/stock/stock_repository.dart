import 'package:dio/dio.dart';

import '../../core/data/paged_list.dart';
import 'stock_models.dart';

/// O estoque de insumos (`/inventory-items`), o mesmo do web. O backend não
/// sincroniza o estoque: a leitura e a escrita são online, sem cópia no aparelho.
class StockRepository {
  StockRepository(this._dio);

  static const pageSize = 20;

  final Dio _dio;

  /// Uma página do estoque, por ordem de nome.
  Future<PageResult<StockItem>> items({
    int? farmId,
    String query = '',
    bool belowMinimum = false,
    int page = 0,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/inventory-items',
      queryParameters: {
        'page': page,
        'size': pageSize,
        'farmId': ?farmId,
        if (query.trim().isNotEmpty) 'query': query.trim(),
        if (belowMinimum) 'belowMinimum': 'true',
      },
    );
    return PageResult.fromJson(response.data ?? const {}, StockItem.fromJson);
  }

  Future<StockItem> item(int id) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/inventory-items/$id',
    );
    return StockItem.fromJson(response.data ?? const {});
  }

  /// Extrato do insumo, do mais recente ao mais antigo.
  Future<PageResult<StockMovement>> movements(
    int itemId, {
    int page = 0,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/inventory-items/$itemId/movements',
      queryParameters: {'page': page, 'size': pageSize},
    );
    return PageResult.fromJson(
      response.data ?? const {},
      StockMovement.fromJson,
    );
  }

  /// Compra: soma ao saldo e refaz o custo médio ponderado.
  Future<void> registerEntry(
    int itemId, {
    required num quantity,
    required num unitCost,
    required String date,
    String? note,
  }) async {
    await _dio.post<Object>(
      '/inventory-items/$itemId/entries',
      data: {
        'quantity': quantity,
        'unitCost': unitCost,
        'date': date,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
  }

  /// Leva o saldo ao valor contado; a diferença vira um lançamento com o motivo.
  Future<void> adjust(
    int itemId, {
    required num countedBalance,
    required String reason,
  }) async {
    await _dio.post<Object>(
      '/inventory-items/$itemId/adjustments',
      data: {'countedBalance': countedBalance, 'reason': reason.trim()},
    );
  }
}

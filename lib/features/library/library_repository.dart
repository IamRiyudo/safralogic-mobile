import 'package:dio/dio.dart';

import '../../core/data/paged_list.dart';
import '../agenda/models.dart';
import 'library_types.dart';

/// Fala com `/agricultural-libraries` (já paginada no servidor, com filtro de
/// tipo e de nome parcial). Os itens usam o [LibraryItem] da agenda, o mesmo
/// do seletor de diagnóstico da visita.
class LibraryRepository {
  LibraryRepository({required this._dio});

  static const pageSize = 20;

  final Dio _dio;

  Future<PageResult<LibraryItem>> listPage(
    int page, {
    LibraryType? type,
    String name = '',
  }) async {
    final query = name.trim();
    final response = await _dio.get<dynamic>(
      '/agricultural-libraries',
      queryParameters: {
        'page': page,
        'size': pageSize,
        'sort': 'name,asc',
        if (type != null) 'type': type.wire,
        if (query.isNotEmpty) 'name': query,
      },
    );
    final data = response.data;
    if (data is Map<String, dynamic>) {
      return PageResult.fromJson(data, LibraryItem.fromJson);
    }
    final items = ((data as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(LibraryItem.fromJson)
        .toList();
    return PageResult(items: items, totalElements: items.length, pageNumber: 0, isLast: true);
  }

  Future<LibraryItem> create({required String name, required LibraryType type}) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/agricultural-libraries',
      data: {'name': name.trim(), 'type': type.wire},
    );
    return LibraryItem.fromJson(response.data!);
  }

  Future<LibraryItem> update(int id, {required String name, required LibraryType type}) async {
    final response = await _dio.put<Map<String, dynamic>>(
      '/agricultural-libraries/$id',
      data: {'name': name.trim(), 'type': type.wire},
    );
    return LibraryItem.fromJson(response.data!);
  }

  Future<void> delete(int id) async {
    await _dio.delete<void>('/agricultural-libraries/$id');
  }
}

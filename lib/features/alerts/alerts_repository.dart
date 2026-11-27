import 'package:dio/dio.dart';

import '../../core/data/paged_list.dart';
import 'alert_models.dart';

/// Os alertas do servidor (`/alerts`), os mesmos do web. Não há sincronização
/// de alertas no backend: a leitura é online.
class AlertsRepository {
  AlertsRepository(this._dio);

  final Dio _dio;

  static const pageSize = 20;

  /// Uma página: não lidos primeiro, depois os mais recentes.
  Future<PageResult<Alert>> listPage(
    int page, {
    required bool includeResolved,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/alerts',
      queryParameters: {
        'page': page,
        'size': pageSize,
        'includeResolved': includeResolved,
      },
    );
    return PageResult.fromJson(response.data ?? const {}, Alert.fromJson);
  }

  Future<int> unreadCount() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/alerts/unread-count',
    );
    return (response.data?['count'] as num?)?.toInt() ?? 0;
  }

  Future<void> markRead(int id) => _dio.put<void>('/alerts/$id/read');

  /// Quantos alertas o servidor marcou.
  Future<int> markAllRead() async {
    final response = await _dio.put<Map<String, dynamic>>('/alerts/read-all');
    return (response.data?['updated'] as num?)?.toInt() ?? 0;
  }
}

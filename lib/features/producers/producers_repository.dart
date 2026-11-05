import 'package:dio/dio.dart';

import '../../core/data/paged_list.dart';
import 'producer_models.dart';

/// Fala com `/producers` do backend. Quem pode ver o quê é decisão do
/// servidor: erro (inclusive 404) sobe como exceção e nunca vira lista vazia.
class ProducersRepository {
  ProducersRepository({required this._dio});

  static const pageSize = 20;

  final Dio _dio;

  /// Página de produtores por nome; com [query], usa a busca do servidor
  /// (nome ou documento).
  PageLoader<Producer> loader({String query = ''}) {
    final term = query.trim();
    return (page) async {
      final response = await _dio.get<dynamic>(
        term.isEmpty ? '/producers' : '/producers/search',
        queryParameters: {
          if (term.isNotEmpty) 'query': term,
          'page': page,
          'size': pageSize,
          'sort': 'name,asc',
        },
      );
      return PageResult.fromJson(response.data as Map<String, dynamic>, Producer.fromJson);
    };
  }

  Future<Producer> find(int id) async {
    final response = await _dio.get<dynamic>('/producers/$id');
    return Producer.fromJson(response.data as Map<String, dynamic>);
  }

  /// [document] só na criação: na edição o servidor guarda o hash e a
  /// ausência do campo significa "manter o que está gravado".
  Future<Producer> save({
    int? id,
    required String name,
    required String email,
    String whatsapp = '',
    String? document,
  }) async {
    final digits = (document ?? '').replaceAll(RegExp(r'\D'), '');
    final body = <String, Object?>{
      'name': name.trim(),
      'email': email.trim(),
      if (whatsapp.trim().isNotEmpty) 'whatsapp': whatsapp.trim(),
      if (digits.length == 11) 'cpf': formatDocument(digits),
      if (digits.length == 14) 'cnpj': formatDocument(digits),
    };
    final response = id == null
        ? await _dio.post<dynamic>('/producers', data: body)
        : await _dio.put<dynamic>('/producers/$id', data: body);
    return Producer.fromJson(response.data as Map<String, dynamic>);
  }

  Future<void> delete(int id) => _dio.delete<void>('/producers/$id');
}

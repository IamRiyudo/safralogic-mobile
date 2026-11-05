import 'package:dio/dio.dart';

import '../../core/data/paged_list.dart';
import '../agenda/models.dart';
import 'farm_models.dart';

/// Fala com `/farms` e com os talhões de uma fazenda (`/fields?farmId=`).
class FarmsRepository {
  FarmsRepository({required this._dio});

  static const pageSize = 20;

  final Dio _dio;

  /// Fazendas por nome; com [producerId], só as dele.
  PageLoader<FarmDetails> loader({int? producerId}) => (page) async {
        final response = await _dio.get<dynamic>(
          '/farms',
          queryParameters: {
            'producerId': ?producerId,
            'page': page,
            'size': pageSize,
            'sort': 'name,asc',
          },
        );
        return PageResult.fromJson(response.data as Map<String, dynamic>, FarmDetails.fromJson);
      };

  /// Talhões de uma fazenda, por identificação.
  PageLoader<Field> fieldsLoader(int farmId) => (page) async {
        final response = await _dio.get<dynamic>(
          '/fields',
          queryParameters: {
            'farmId': farmId,
            'page': page,
            'size': pageSize,
            'sort': 'identification,asc',
          },
        );
        return PageResult.fromJson(response.data as Map<String, dynamic>, Field.fromJson);
      };

  Future<FarmDetails> find(int id) async {
    final response = await _dio.get<dynamic>('/farms/$id');
    return FarmDetails.fromJson(response.data as Map<String, dynamic>);
  }

  /// Na edição o produtor não muda (`UpdateFarmRequest` não tem `producerId`).
  Future<FarmDetails> save({
    int? id,
    required String name,
    required String city,
    required String state,
    int? producerId,
  }) async {
    final body = <String, Object?>{
      'name': name.trim(),
      'city': city.trim(),
      'state': state.trim().toUpperCase(),
      if (id == null) 'producerId': producerId,
    };
    final response = id == null
        ? await _dio.post<dynamic>('/farms', data: body)
        : await _dio.put<dynamic>('/farms/$id', data: body);
    return FarmDetails.fromJson(response.data as Map<String, dynamic>);
  }

  Future<FarmDetails> saveLocation(int id, {required double latitude, required double longitude}) async {
    final response = await _dio.patch<dynamic>(
      '/farms/$id/location',
      data: {'latitude': latitude, 'longitude': longitude},
    );
    return FarmDetails.fromJson(response.data as Map<String, dynamic>);
  }

  Future<void> delete(int id) => _dio.delete<void>('/farms/$id');
}

import 'package:dio/dio.dart';

/// Erro com texto pronto para a pessoa, no formato que o servidor usa
/// (`messages[0]`): `errorText` das telas o mostra sem mudança.
DioException userError(String message) {
  final options = RequestOptions(path: '');
  return DioException.badResponse(
    statusCode: 400,
    requestOptions: options,
    response: Response<Map<String, dynamic>>(
      requestOptions: options,
      statusCode: 400,
      data: {'message': message, 'messages': [message]},
    ),
  );
}

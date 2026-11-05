import '../../core/data/paged_list.dart';
import '../../core/sync/engine/local_data.dart';
import '../../core/sync/engine/record_store.dart';
import '../../core/uuid.dart';
import '../registers/load_state.dart';
import 'producer_models.dart';

/// Produtores do aparelho: lê do banco e grava na fila de envio. Quem pode ver o
/// quê é do servidor, que já entregou só os do agrônomo na descida.
class ProducersRepository {
  ProducersRepository(this._local);

  static const pageSize = 20;

  final LocalData _local;

  /// Página de produtores por nome; com [query], filtra por nome ou e-mail. O
  /// documento não entra: o aparelho só guarda o tipo dele.
  PageLoader<Producer> loader({String query = ''}) {
    return (page) async {
      final result = await _local.page('producers', page: page, size: pageSize, search: query);
      return result.withItems([for (final json in result.items) await _read(json)]);
    };
  }

  Future<Producer> find(int id) async {
    final json = await _local.byId('producers', id);
    if (json == null) throw const RecordNotOnDevice();
    return _read(json);
  }

  /// O CPF ou CNPJ de um cadastro que ainda não subiu; null se já subiu, porque o
  /// servidor só guarda o hash. É o que permite corrigir um documento recusado.
  Future<String?> unsentDocument(int id) async {
    final body = await _local.unsentBody('producers', id);
    return (body?['cpf'] ?? body?['cnpj']) as String?;
  }

  /// [document] só na criação ou em cadastro que ainda não subiu: depois o servidor
  /// guarda o hash, e a ausência do campo significa "manter o que está gravado". O
  /// CPF vai só no pedido da fila; o registro mostrado guarda apenas o tipo dele.
  Future<Producer> save({
    int? id,
    required String name,
    required String email,
    String whatsapp = '',
    String? document,
    String? clientRequestId,
  }) async {
    final digits = (document ?? '').replaceAll(RegExp(r'\D'), '');
    final phone = whatsapp.trim();
    if (id != null) {
      final data = {
        ...?await _local.byId('producers', id),
        'name': name.trim(),
        'email': email.trim(),
        'whatsapp': phone.isEmpty ? null : phone,
        if (digits.isNotEmpty) 'documentType': _documentType(digits),
      };
      await _local.update(
        'producers',
        id,
        data: data,
        request: SyncRequest(
          method: 'PUT',
          path: '/producers/${await _local.refOf('producers', id)}',
          body: {
            'name': name.trim(),
            'email': email.trim(),
            'whatsapp': phone.isEmpty ? null : phone,
            if (digits.isNotEmpty) ...{
              'cpf': digits.length == 11 ? formatDocument(digits) : null,
              'cnpj': digits.length == 14 ? formatDocument(digits) : null,
            },
          },
        ),
      );
      return _read(data);
    }
    final saved = await _local.create(
      'producers',
      data: {
        'name': name.trim(),
        'email': email.trim(),
        'whatsapp': ?(phone.isEmpty ? null : phone),
        'documentType': _documentType(digits),
        'farmCount': 0,
      },
      request: SyncRequest(
        method: 'POST',
        path: '/producers',
        body: {
          'name': name.trim(),
          'email': email.trim(),
          'whatsapp': ?(phone.isEmpty ? null : phone),
          if (digits.length == 11) 'cpf': formatDocument(digits),
          if (digits.length == 14) 'cnpj': formatDocument(digits),
          'clientRequestId': clientRequestId ?? newUuid(),
        },
      ),
    );
    return _read(saved);
  }

  static String _documentType(String digits) => digits.length == 14 ? 'CNPJ' : 'CPF';

  /// Some com as fazendas e os talhões dele, como o servidor faz.
  Future<void> delete(int id) async {
    await _local.deleteTree(
      'producers',
      id,
      request: SyncRequest(
        method: 'DELETE',
        path: '/producers/${await _local.refOf('producers', id)}',
      ),
    );
  }

  /// A contagem de fazendas sai do banco: é a que a pessoa vê ao criar e excluir.
  Future<Producer> _read(Map<String, dynamic> json) async {
    final farms = await _local.all('farms', parentId: json['id'] as int);
    return Producer.fromJson({...json, 'farmCount': farms.length});
  }
}

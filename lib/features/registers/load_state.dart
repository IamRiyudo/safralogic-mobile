import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/widgets/app_alert.dart';
import '../../core/widgets/surface.dart';
import '../common/error_text.dart';

/// Resultado de carregar um registro da ficha: carregando, erro ou dado.
/// Erro 404 vira "não encontrado" escrito (não é lista vazia: é um registro
/// que o servidor disse não existir ou não ser seu).
class Loaded<T> {
  const Loaded.loading()
      : value = null,
        error = null;
  const Loaded.value(T this.value) : error = null;
  const Loaded.failed(Object this.error) : value = null;

  final T? value;
  final Object? error;

  bool get isLoading => value == null && error == null;

  bool get notFound =>
      error is RecordNotOnDevice ||
      (error is DioException && (error as DioException).response?.statusCode == 404);
}

/// O registro pedido não está no aparelho: foi excluído, ou nunca chegou.
class RecordNotOnDevice implements Exception {
  const RecordNotOnDevice();
}

/// Corpo de ficha enquanto o registro não chegou.
List<Widget> loadingOrFailure(
  BuildContext context,
  Loaded<Object> state, {
  required String noun,
  required VoidCallback retry,
  required VoidCallback onBack,
}) {
  if (state.isLoading) {
    return const [
      Surface(
        padding: EdgeInsets.all(16),
        child: Column(
          children: [
            Skeleton(height: 32),
            SizedBox(height: 16),
            Skeleton(height: 96),
            SizedBox(height: 16),
            Skeleton(height: 64),
          ],
        ),
      ),
    ];
  }
  if (state.notFound) {
    return [
      Surface(
        child: EmptyState(
          icon: LucideIcons.searchX,
          title: '$noun não encontrado',
          message: 'Ele pode ter sido excluído, ou o seu acesso não inclui este registro.',
          action: OutlinedButton(onPressed: onBack, child: const Text('Voltar')),
        ),
      ),
    ];
  }
  return [
    AppAlert(
      message: errorText(state.error!, 'Não deu para carregar o $noun.'),
      actionLabel: 'Tentar de novo',
      onAction: retry,
    ),
  ];
}

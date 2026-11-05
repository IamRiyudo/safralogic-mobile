import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../core/theme/app_colors.dart';
import 'brand_mark.dart';

class LoginPage extends StatelessWidget {
  const LoginPage({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = AppScope.of(context).auth;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.moldura,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: auth,
          builder: (context, _) => Padding(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const BrandMark(),
                const Spacer(),
                Text(
                  'Gestão agronômica no campo',
                  style: textTheme.headlineMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Agenda do dia, visitas com fotos e recomendações, '
                  'mesmo sem sinal.',
                  style: textTheme.bodyLarge?.copyWith(
                    color: AppColors.molduraTextoSecundario,
                  ),
                ),
                const SizedBox(height: 32),
                if (auth.error != null) ...[
                  _ErrorBox(message: auth.error!),
                  const SizedBox(height: 16),
                ],
                FilledButton(
                  onPressed: auth.busy ? null : auth.login,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.marca,
                    disabledBackgroundColor: AppColors.marcaEscura,
                    disabledForegroundColor: AppColors.molduraTextoSecundario,
                  ),
                  child: auth.busy
                      ? const SizedBox.square(
                          dimension: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Entrar'),
                ),
                const SizedBox(height: 12),
                Text(
                  'Use o mesmo e-mail e senha do sistema web.',
                  textAlign: TextAlign.center,
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.molduraTextoSecundario,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.erroClaro,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, color: AppColors.erro, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: AppColors.erro),
            ),
          ),
        ],
      ),
    );
  }
}

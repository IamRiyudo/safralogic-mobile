import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../core/api/api_client.dart';
import '../../core/theme/app_colors.dart';

/// Tela inicial depois do login. A agenda do dia entra aqui no MOB-02;
/// por enquanto mostra quem entrou e se o servidor aceita o token.
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

enum _Conexao { verificando, ok, semSinal, erro }

class _HomePageState extends State<HomePage> {
  _Conexao _conexao = _Conexao.verificando;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_conexao == _Conexao.verificando) _verificarServidor();
  }

  Future<void> _verificarServidor() async {
    setState(() => _conexao = _Conexao.verificando);
    try {
      await AppScope.of(context)
          .api
          .dio
          .get<dynamic>('/operations', queryParameters: {'size': 1});
      if (mounted) setState(() => _conexao = _Conexao.ok);
    } catch (e) {
      if (!mounted) return;
      setState(() => _conexao = isNetworkError(e) ? _Conexao.semSinal : _Conexao.erro);
    }
  }

  Future<void> _sair() async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sair do app?'),
        content: const Text(
          'Registros feitos sem sinal que ainda não foram enviados '
          'ficarão guardados neste aparelho.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sair'),
          ),
        ],
      ),
    );
    if (confirmar == true && mounted) {
      await AppScope.of(context).auth.logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = AppScope.of(context).auth.user;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('SafraLogic'),
        actions: [
          IconButton(
            tooltip: 'Sair',
            icon: const Icon(Icons.logout),
            onPressed: _sair,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _verificarServidor,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Olá, ${user?.firstName ?? ''}',
              style: textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600),
            ),
            if (user != null && user.email.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                user.email,
                style: textTheme.bodyMedium?.copyWith(color: AppColors.textoSecundario),
              ),
            ],
            const SizedBox(height: 24),
            _ConexaoCard(estado: _conexao, onTentarDeNovo: _verificarServidor),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Agenda do dia',
                        style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    Text(
                      'As visitas e operações do dia vão aparecer aqui.',
                      style: textTheme.bodyMedium?.copyWith(color: AppColors.textoSecundario),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConexaoCard extends StatelessWidget {
  const _ConexaoCard({required this.estado, required this.onTentarDeNovo});

  final _Conexao estado;
  final VoidCallback onTentarDeNovo;

  @override
  Widget build(BuildContext context) {
    final (icone, cor, texto) = switch (estado) {
      _Conexao.verificando => (Icons.sync, AppColors.textoSecundario, 'Verificando o servidor...'),
      _Conexao.ok => (Icons.cloud_done_outlined, AppColors.sucesso, 'Conectado ao servidor'),
      _Conexao.semSinal => (Icons.cloud_off_outlined, AppColors.alerta, 'Sem conexão com o servidor'),
      _Conexao.erro => (Icons.error_outline, AppColors.erro, 'O servidor respondeu com erro'),
    };

    return Card(
      child: ListTile(
        leading: Icon(icone, color: cor),
        title: Text(texto),
        trailing: estado == _Conexao.semSinal || estado == _Conexao.erro
            ? TextButton(onPressed: onTentarDeNovo, child: const Text('Tentar de novo'))
            : null,
      ),
    );
  }
}

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../core/api/api_client.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/form_parts.dart';
import '../../core/widgets/page_header.dart';
import '../../core/sync/engine/sync_coordinator.dart';
import '../../core/widgets/surface.dart';
import '../auth/auth_validators.dart';

const _roles = {'AGRONOMO': 'agrônomo', 'DEV': 'desenvolvedor'};

/// Meu perfil: e-mail e senha, em uma superfície, como no web. Nome, e-mail e papel
/// vêm do token, então abrem sem sinal. Trocar e-mail ou senha exige sinal e não
/// entra na fila: a senha nunca fica guardada no aparelho.
class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    final user = AppScope.of(context).auth.user;
    final name = (user?.name.isNotEmpty ?? false) ? user!.name : 'Usuário';
    final role = user?.roles.map((r) => _roles[r]).nonNulls.firstOrNull;

    return Scaffold(
      appBar: AppBar(title: const Text('Meu perfil')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const PageHeader(title: 'Meu perfil'),
            const SizedBox(height: 24),
            Surface(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SurfaceTitle('Conta'),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        DetailLine(label: 'Nome', value: name),
                        DetailLine(label: 'Papel', value: role),
                      ],
                    ),
                  ),
                  const SurfaceTitle('E-mail'),
                  _EmailForm(userId: user?.id ?? '', email: user?.email ?? ''),
                  const SurfaceTitle('Senha'),
                  _PasswordForm(userId: user?.id ?? ''),
                  const SurfaceTitle('Aparelho perdido'),
                  _RemoteWipeForm(userId: user?.id ?? ''),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const _noSignalEmail = 'Sem sinal. Trocar o e-mail precisa de conexão com o servidor. '
    'Conecte-se e tente de novo.';

const _noSignalPassword = 'Sem sinal. Trocar a senha precisa de conexão com o servidor e não '
    'fica na fila, porque a senha nunca é guardada no aparelho. Conecte-se e tente de novo.';

const _noSignalWipe = 'Sem sinal. Apagar os dados dos outros aparelhos precisa de conexão com '
    'o servidor e não fica na fila. Conecte-se e tente de novo.';

/// O último sincronismo já viu o servidor fora de alcance: avisa antes de esperar o
/// tempo de conexão esgotar.
bool _knownOffline(BuildContext context) =>
    AppScope.of(context).coordinator?.activity == SyncActivity.offline;

/// Texto do erro de um pedido do perfil: o do servidor, ou a falta de conexão.
String _failureMessage(Object error, String fallback, String noSignal) {
  if (isNetworkError(error)) return noSignal;
  if (error is DioException) {
    final body = error.response?.data;
    final messages = body is Map ? body['messages'] : null;
    if (messages is List && messages.isNotEmpty && messages.first is String) {
      return messages.first as String;
    }
  }
  return fallback;
}

class _EmailForm extends StatefulWidget {
  const _EmailForm({required this.userId, required this.email});

  final String userId;
  final String email;

  @override
  State<_EmailForm> createState() => _EmailFormState();
}

class _EmailFormState extends State<_EmailForm> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.email);

  bool _saving = false;
  String? _failure;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving || !_form.currentState!.validate()) return;
    if (_knownOffline(context)) {
      setState(() => _failure = _noSignalEmail);
      return;
    }
    setState(() {
      _saving = true;
      _failure = null;
    });
    try {
      await AppScope.of(context).api.dio.put<void>(
        '/users/${widget.userId}/email',
        data: {'email': _email.text.trim()},
      );
      if (mounted) {
        setState(() => _saving = false);
        showToast(context, 'E-mail salvo');
      }
      return;
    } on Exception catch (e) {
      if (mounted) {
        setState(() {
          _failure = _failureMessage(e, 'Não foi possível salvar o e-mail.', _noSignalEmail);
        });
      }
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final failure = _failure;
    final changed = _email.text.trim() != widget.email;
    return Form(
      key: _form,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (failure != null) ...[
              FormErrorAlert(message: failure),
              const SizedBox(height: 16),
            ],
            const FieldLabel('E-mail'),
            AppTextField(
              controller: _email,
              validator: validateEmail,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
            ),
            const SizedBox(height: 16),
            changed
                ? FilledButton(
                    onPressed: _saving ? null : _submit,
                    child: Text(_saving ? 'Salvando...' : 'Salvar e-mail'),
                  )
                : OutlinedButton(
                    onPressed: _saving ? null : _submit,
                    child: const Text('Salvar e-mail'),
                  ),
          ],
        ),
      ),
    );
  }
}

class _PasswordForm extends StatefulWidget {
  const _PasswordForm({required this.userId});

  final String userId;

  @override
  State<_PasswordForm> createState() => _PasswordFormState();
}

class _PasswordFormState extends State<_PasswordForm> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _newPassword = TextEditingController();
  final _confirmation = TextEditingController();

  bool _saving = false;
  String? _failure;

  @override
  void dispose() {
    _current.dispose();
    _newPassword.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving || !_form.currentState!.validate()) return;
    if (_knownOffline(context)) {
      setState(() => _failure = _noSignalPassword);
      return;
    }
    setState(() {
      _saving = true;
      _failure = null;
    });
    final scope = AppScope.of(context);
    try {
      await scope.api.dio.patch<void>(
        '/users/${widget.userId}/password',
        data: {
          'currentPassword': _current.text,
          'newPassword': _newPassword.text,
          'confirmationPassword': _confirmation.text,
        },
      );
      // A troca encerra as sessões no servidor: em vez de cair por sessão
      // expirada minutos depois, a pessoa volta ao login agora, sabendo por quê.
      await scope.auth.passwordChanged();
      return;
    } on Exception catch (e) {
      if (mounted) {
        setState(() {
          _failure = _failureMessage(e, 'Não foi possível trocar a senha.', _noSignalPassword);
        });
      }
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final failure = _failure;
    final filled = _current.text.isNotEmpty || _newPassword.text.isNotEmpty;
    return Form(
      key: _form,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (failure != null) ...[
              FormErrorAlert(message: failure),
              const SizedBox(height: 16),
            ],
            const FieldLabel('Senha atual'),
            AppTextField(
              controller: _current,
              validator: (value) =>
                  value.isEmpty ? 'Digite a senha que você usa hoje.' : null,
              obscureText: true,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            const FieldLabel('Nova senha'),
            AppTextField(
              controller: _newPassword,
              validator: validateStrongPassword,
              obscureText: true,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            const FieldLabel('Confirmar nova senha'),
            AppTextField(
              controller: _confirmation,
              validator: (value) =>
                  validatePasswordConfirmation(value, _newPassword.text),
              obscureText: true,
              textInputAction: TextInputAction.done,
            ),
            const SizedBox(height: 16),
            filled
                ? FilledButton(
                    onPressed: _saving ? null : _submit,
                    child: Text(_saving ? 'Trocando...' : 'Trocar senha'),
                  )
                : OutlinedButton(
                    onPressed: _saving ? null : _submit,
                    child: const Text('Trocar senha'),
                  ),
          ],
        ),
      ),
    );
  }
}

/// Aparelho perdido: o dono manda apagar os dados dos outros aparelhos da conta.
/// O servidor encerra todas as sessões, a deste aparelho inclusive; por isso o
/// pedido é marcado como deste aparelho (para o aviso de volta não apagar os
/// dados de quem está com ele na mão) e a pessoa volta ao login ao terminar.
class _RemoteWipeForm extends StatefulWidget {
  const _RemoteWipeForm({required this.userId});

  final String userId;

  @override
  State<_RemoteWipeForm> createState() => _RemoteWipeFormState();
}

class _RemoteWipeFormState extends State<_RemoteWipeForm> {
  bool _sending = false;
  String? _failure;

  Future<void> _submit() async {
    if (_sending) return;
    if (_knownOffline(context)) {
      setState(() => _failure = _noSignalWipe);
      return;
    }
    final scope = AppScope.of(context);
    final confirmed = await showConfirmDialog(
      context,
      title: 'Apagar os dados dos outros aparelhos?',
      message: 'Todos os aparelhos onde você entrou saem da conta, este também. '
          'Os outros apagam os dados guardados neles quando se conectarem. '
          'Neste aparelho os dados ficam, mas você entra de novo com a senha.'
          '${scope.pending.all.isEmpty ? '' : ' O que ainda não foi enviado daqui sobe depois do novo login.'}',
      confirmLabel: 'Apagar dos outros',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _sending = true;
      _failure = null;
    });
    // Marca antes: uma renovação em segundo plano pode receber o aviso antes da resposta.
    await scope.auth.beginOwnWipe();
    try {
      await scope.api.dio.post<void>('/users/${widget.userId}/remote-wipe');
      await scope.auth.ownWipeDone();
      return;
    } on Exception catch (e) {
      // Com resposta do servidor, o pedido não foi gravado. Sem resposta não dá
      // para saber: a marca fica, e o pior caso é este aparelho só sair da conta.
      if (e is DioException && e.response != null) await scope.auth.cancelOwnWipe();
      if (mounted) {
        setState(() {
          _failure = _failureMessage(e, 'Não foi possível pedir a limpeza. Tente de novo.', _noSignalWipe);
        });
      }
    }
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final failure = _failure;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (failure != null) ...[
            FormErrorAlert(message: failure),
            const SizedBox(height: 16),
          ],
          const Text('Perdeu o celular ou o tablet? Só você, dono da conta, pode mandar apagar os dados dos outros aparelhos.'),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: _sending ? null : _submit,
            child: Text(_sending ? 'Enviando...' : 'Apagar dados dos outros aparelhos'),
          ),
        ],
      ),
    );
  }
}

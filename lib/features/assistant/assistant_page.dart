import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/storage/json_store.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radii.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/surface.dart';
import 'assistant_controller.dart';
import 'assistant_models.dart';
import 'assistant_service.dart';
import 'assistant_widgets.dart';
import 'attachment.dart';

/// Pedidos prontos da tela vazia (os quatro atalhos do web).
const _suggestions = [
  (
    'Calagem V% soja',
    'Calcule a calagem pelo método V% para soja em MT',
    LucideIcons.flaskConical,
  ),
  (
    'Adubação NPK',
    'Recomende adubação NPK para milho com P=8 K=60',
    LucideIcons.sprout,
  ),
  (
    'Interpretar solo',
    'Interprete esta análise: pH 5.2, Ca 2.1, Mg 0.8, K 45, Al 0.3, H+Al 4.5, P 6.5, MO 28',
    LucideIcons.microscope,
  ),
  (
    'Ferramentas',
    'Quais são suas ferramentas disponíveis?',
    LucideIcons.settings,
  ),
];

/// Assistente agronômico em tela cheia (a janela flutuante do web virou aba).
/// É só o corpo da tela: quem a usa dá o Scaffold, que também sobe a tela com o teclado.
class AssistantPage extends StatefulWidget {
  const AssistantPage({super.key, this.pickFile, this.store});

  /// Escolhe o anexo; troque nos testes para não abrir o seletor do aparelho.
  final Future<Attachment?> Function()? pickFile;

  /// Onde guardar o histórico; o padrão é a pasta do app.
  final JsonStore? store;

  @override
  State<AssistantPage> createState() => _AssistantPageState();
}

class _AssistantPageState extends State<AssistantPage> {
  AssistantController? _chat;
  final _text = TextEditingController();
  final _scroll = ScrollController();
  Attachment? _attachment;
  String? _attachmentError;
  bool _picking = false;
  int _shownMessages = 0;
  bool _following = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_chat != null) return;
    final scope = AppScope.of(context);
    final userId = scope.auth.user?.id;
    _chat =
        AssistantController(
            service: AssistantService(scope.api.dio),
            userId: userId ?? 'anon',
            store: userId == null
                ? null
                : (widget.store ?? scope.accountStore ?? JsonStore()),
          )
          ..addListener(_onChanged)
          ..load();
  }

  @override
  void dispose() {
    _chat?.removeListener(_onChanged);
    _chat?.dispose();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) return;
    setState(() {});
    _stickToEnd();
  }

  /// A pessoa subiu para reler? Só o gesto dela ou o fim de uma rolagem mudam
  /// isto: no meio da animação que acompanha a resposta, a posição ainda não
  /// chegou ao fim e não conta como "saiu".
  bool _onScroll(ScrollNotification n) {
    if (n is UserScrollNotification || n is ScrollEndNotification) {
      _following = n.metrics.extentAfter < 80;
    }
    return false;
  }

  /// Segue a resposta que cresce (e o cartão que ganha uma mensagem, com os
  /// botões à vista), mas deixa quieto quem subiu para reler.
  void _stickToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final position = _scroll.position;
      final newMessage = (_chat?.messages.length ?? 0) != _shownMessages;
      _shownMessages = _chat?.messages.length ?? 0;
      if (newMessage) _following = true;
      if (!_following) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        _scroll.jumpTo(position.maxScrollExtent);
      } else {
        unawaited(
          _scroll.animateTo(
            position.maxScrollExtent,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
          ),
        );
      }
    });
  }

  void _submit() {
    final chat = _chat!;
    final text = _text.text.trim();
    if (chat.sending || (text.isEmpty && _attachment == null)) return;
    final attachment = _attachment;
    _text.clear();
    setState(() {
      _attachment = null;
      _attachmentError = null;
    });
    unawaited(chat.send(text, attachment: attachment));
  }

  Future<void> _attach() async {
    setState(() {
      _picking = true;
      _attachmentError = null;
    });
    try {
      final picked = await (widget.pickFile ?? pickAttachment)();
      if (!mounted) return;
      setState(() => _attachment = picked ?? _attachment);
    } on AttachmentException catch (e) {
      if (mounted) setState(() => _attachmentError = e.message);
    } on Object {
      if (mounted) {
        setState(() => _attachmentError = 'Não foi possível anexar o arquivo.');
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _clear() async {
    final ok = await showConfirmDialog(
      context,
      title: 'Apagar a conversa?',
      message: 'As mensagens guardadas neste aparelho serão apagadas.',
      confirmLabel: 'Apagar',
      destructive: true,
    );
    if (ok) await _chat?.clear();
  }

  @override
  Widget build(BuildContext context) {
    final chat = _chat!;
    final messages = chat.messages;
    final last = messages.isEmpty ? null : messages.last;
    final thinking =
        chat.sending &&
        last != null &&
        last.role == ChatRole.assistant &&
        last.text.isEmpty &&
        last.tools.isEmpty &&
        last.action == null &&
        last.choices.isEmpty;
    final failure = chat.failure;
    final failureMessage = failure == null ? null : last?.error;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: PageHeader(title: 'Assistente')),
              if (messages.isNotEmpty)
                IconButton(
                  onPressed: chat.sending ? null : _clear,
                  tooltip: 'Apagar a conversa',
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                  icon: const Icon(LucideIcons.trash2, size: 20),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Surface(
              child: Column(
                children: [
                  Expanded(
                    child: messages.isEmpty
                        ? SingleChildScrollView(
                            child: _EmptyChat(onPick: (q) => chat.send(q)),
                          )
                        : Semantics(
                            label: 'Conversa com o assistente',
                            child: NotificationListener<ScrollNotification>(
                              onNotification: _onScroll,
                              child: ListView.separated(
                                controller: _scroll,
                                keyboardDismissBehavior:
                                    ScrollViewKeyboardDismissBehavior.onDrag,
                                padding: const EdgeInsets.all(16),
                                itemCount: messages.length + (thinking ? 1 : 0),
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 12),
                                itemBuilder: (context, i) {
                                  if (i == messages.length) {
                                    return const ThinkingIndicator();
                                  }
                                  final m = messages[i];
                                  return MessageBubble(
                                    message: m,
                                    choicesState: chat.choicesStateAt(i),
                                    onDecide: (d, doc) => chat.decide(m.id, d, document: doc),
                                    onExpire: () => chat.expireAction(m.id),
                                    onChoose: (value) => chat.send(value),
                                    showError:
                                        !(failureMessage != null &&
                                            identical(m, last)),
                                  );
                                },
                              ),
                            ),
                          ),
                  ),
                  if (failureMessage != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: AppAlert(
                        message: failureMessage,
                        kind: failure == AssistantFailure.offline
                            ? AlertKind.warning
                            : AlertKind.error,
                        icon: failure == AssistantFailure.offline
                            ? LucideIcons.cloudOff
                            : null,
                        actionLabel: 'Tentar de novo',
                        onAction: chat.retry,
                      ),
                    ),
                  const Divider(height: 1, color: AppColors.divisoria),
                  _Composer(
                    controller: _text,
                    attachment: _attachment,
                    attachmentError: _attachmentError,
                    sending: chat.sending,
                    picking: _picking,
                    onAttach: _attach,
                    onRemoveAttachment: () => setState(() {
                      _attachment = null;
                      _attachmentError = null;
                    }),
                    onSubmit: _submit,
                    onStop: chat.cancel,
                    onChanged: () => setState(() {}),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyChat extends StatelessWidget {
  const _EmptyChat({required this.onPick});

  final void Function(String question) onPick;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Como posso ajudar na sua safra?', style: texts.titleLarge),
          const SizedBox(height: 4),
          Text(
            'Pergunte sobre seus produtores, fazendas, talhões ou operações.',
            style: texts.bodyLarge?.copyWith(color: AppColors.textoSecundario),
          ),
          const SizedBox(height: 16),
          for (final (label, question, icon) in _suggestions)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OutlinedButton.icon(
                onPressed: () => onPick(question),
                icon: Icon(icon, size: 16),
                label: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(label),
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                  alignment: Alignment.centerLeft,
                  foregroundColor: AppColors.texto,
                  side: const BorderSide(color: AppColors.bordaDeCampo),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadii.button),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.attachment,
    required this.attachmentError,
    required this.sending,
    required this.picking,
    required this.onAttach,
    required this.onRemoveAttachment,
    required this.onSubmit,
    required this.onStop,
    required this.onChanged,
  });

  final TextEditingController controller;
  final Attachment? attachment;
  final String? attachmentError;
  final bool sending;
  final bool picking;
  final VoidCallback onAttach;
  final VoidCallback onRemoveAttachment;
  final VoidCallback onSubmit;
  final VoidCallback onStop;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final canSend = controller.text.trim().isNotEmpty || attachment != null;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadii.field),
      borderSide: const BorderSide(color: AppColors.bordaDeCampo),
    );
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (attachmentError != null) ...[
            AppAlert(message: attachmentError!),
            const SizedBox(height: 8),
          ],
          if (picking) ...[
            Text(
              'Preparando anexo…',
              style: texts.bodySmall?.copyWith(
                color: AppColors.textoSecundario,
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (attachment != null) ...[
            Container(
              padding: const EdgeInsets.only(left: 12),
              decoration: BoxDecoration(
                color: AppColors.apoio,
                borderRadius: BorderRadius.circular(AppRadii.button),
              ),
              child: Row(
                children: [
                  const Icon(
                    LucideIcons.paperclip,
                    size: 16,
                    color: AppColors.textoSecundario,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      attachment!.name,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    onPressed: onRemoveAttachment,
                    tooltip: 'Remover anexo',
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    icon: const Icon(LucideIcons.x, size: 16),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Com um arquivo anexado, o texto digitado não é enviado: a pergunta parte do próprio arquivo.',
              style: texts.bodySmall?.copyWith(
                color: AppColors.textoSecundario,
              ),
            ),
            const SizedBox(height: 8),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              IconButton(
                onPressed: sending || picking || attachment != null
                    ? null
                    : onAttach,
                tooltip: 'Anexar arquivo',
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                icon: const Icon(LucideIcons.paperclip, size: 20),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Semantics(
                  label: 'Mensagem para o assistente',
                  textField: true,
                  child: TextField(
                    controller: controller,
                    enabled: !sending && attachment == null,
                    minLines: 1,
                    maxLines: 5,
                    keyboardType: TextInputType.multiline,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.newline,
                    onChanged: (_) => onChanged(),
                    style: const TextStyle(
                      color: AppColors.texto,
                      fontSize: 16,
                      height: 1.25,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Pergunte alguma coisa',
                      hintStyle: const TextStyle(
                        color: AppColors.textoSecundario,
                        fontSize: 16,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      border: border,
                      enabledBorder: border,
                      disabledBorder: border.copyWith(
                        borderSide: const BorderSide(
                          color: AppColors.divisoria,
                        ),
                      ),
                      focusedBorder: border.copyWith(
                        borderSide: const BorderSide(
                          color: AppColors.marca,
                          width: 2,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 44,
                height: 44,
                child: sending
                    ? OutlinedButton(
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          onStop();
                        },
                        style: OutlinedButton.styleFrom(
                          padding: EdgeInsets.zero,
                          side: const BorderSide(color: AppColors.bordaDeCampo),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              AppRadii.button,
                            ),
                          ),
                        ),
                        child: const Icon(
                          LucideIcons.square,
                          size: 16,
                          semanticLabel: 'Parar',
                        ),
                      )
                    : FilledButton(
                        onPressed: canSend ? onSubmit : null,
                        style: FilledButton.styleFrom(
                          padding: EdgeInsets.zero,
                          backgroundColor: AppColors.marca,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              AppRadii.button,
                            ),
                          ),
                        ),
                        child: const Icon(
                          LucideIcons.send,
                          size: 18,
                          semanticLabel: 'Enviar',
                        ),
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

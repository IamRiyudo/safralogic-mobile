import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_radii.dart';

/// Peças de formulário no mesmo padrão do sistema web: seções numeradas com
/// resumo, rótulo acima do campo e "(opcional)" em cinza.

/// Cabeçalho de seção: número num círculo, título e uma linha explicando
/// (`form-section.tsx`: faixa `px-5 py-3.5`, só filete embaixo).
class FormSection extends StatelessWidget {
  const FormSection({
    super.key,
    required this.number,
    required this.title,
    required this.description,
    this.optional = false,
  });

  final int number;
  final String title;
  final String description;
  final bool optional;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: const BoxDecoration(
        color: AppColors.apoio60,
        border: Border(bottom: BorderSide(color: AppColors.divisoria)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.cartao,
              border: Border.all(color: AppColors.bordaDeCampo),
            ),
            child: Text(
              '$number',
              style: texts.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: texts.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                Text(
                  description,
                  style: texts.bodySmall?.copyWith(color: AppColors.textoSecundario),
                ),
              ],
            ),
          ),
          if (optional) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.cartao,
                borderRadius: BorderRadius.circular(AppRadii.button),
                border: Border.all(color: AppColors.divisoria),
              ),
              child: Text(
                'Opcional',
                style: texts.bodySmall?.copyWith(color: AppColors.textoSecundario),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Rótulo acima do campo (`Label`: 14/20 medium), com "(opcional)" em cinza.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.optional = false});

  final String text;
  final bool optional;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text.rich(
        TextSpan(
          text: text,
          style: style?.copyWith(color: AppColors.texto),
          children: [
            if (optional)
              TextSpan(
                text: ' (opcional)',
                style: style?.copyWith(fontWeight: FontWeight.w400, color: AppColors.textoSecundario),
              ),
          ],
        ),
      ),
    );
  }
}

/// Caixa com aparência de campo, para ações que abrem algo (data, busca):
/// 44 px, raio 10, texto de 16 px no toque, ícone de 16 px.
class FieldBox extends StatelessWidget {
  const FieldBox({super.key, required this.text, required this.onTap, this.icon, this.placeholder = false});

  final String text;
  final VoidCallback onTap;
  final IconData? icon;
  final bool placeholder;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadii.field);
    return Material(
      color: AppColors.cartao,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: const BorderSide(color: AppColors.bordaDeCampo),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(
                    fontSize: 16,
                    height: 1.25,
                    color: placeholder ? AppColors.textoSecundario : AppColors.texto,
                  ),
                ),
              ),
              if (icon != null) Icon(icon, size: 16, color: AppColors.textoSecundario),
            ],
          ),
        ),
      ),
    );
  }
}

/// Campo de texto do web: 44 px (ou 96 px no texto longo), raio 10, texto de
/// 16 px no toque, borda de 1 px e anel de 4 px a 20% no foco (verde, ou
/// vermelho com erro), mensagem de erro embaixo. Use dentro de um [Form];
/// o rótulo vai em [FieldLabel], acima.
class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    required this.controller,
    this.validator,
    this.hint,
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.onChanged,
    this.enabled = true,
    this.autofocus = false,
    this.multiline = false,
    this.obscureText = false,
    this.textCapitalization = TextCapitalization.none,
  });

  final TextEditingController controller;

  /// Devolve a mensagem de erro, ou nulo quando o valor está certo.
  final String? Function(String value)? validator;
  final String? hint;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final bool enabled;
  final bool autofocus;

  /// Texto longo: altura mínima de 96 px (`Textarea` do web).
  final bool multiline;
  final bool obscureText;
  final TextCapitalization textCapitalization;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  final _focus = FocusNode();
  final _field = GlobalKey<FormFieldState<String>>();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
    widget.controller.addListener(_revalidate);
  }

  @override
  void didUpdateWidget(AppTextField old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_revalidate);
      widget.controller.addListener(_revalidate);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_revalidate);
    _focus.dispose();
    super.dispose();
  }

  /// Valor trocado por código (toque no mapa, sugestão de área): se o campo
  /// mostrava erro, o aviso acompanha o novo valor e não fica o vermelho velho.
  void _revalidate() {
    final field = _field.currentState;
    if (field == null || !field.hasError) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _field.currentState?.validate();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    final validator = widget.validator;
    return FormField<String>(
      key: _field,
      validator: validator == null ? null : (_) => validator(widget.controller.text),
      builder: (field) {
        final hasError = field.hasError;
        final border = OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.field),
          borderSide: BorderSide(
            color: hasError
                ? AppColors.erro
                : _focus.hasFocus
                    ? AppColors.marca
                    : widget.enabled
                        ? AppColors.bordaDeCampo
                        : AppColors.divisoria,
          ),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Opacity(
              opacity: widget.enabled ? 1 : 0.6,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadii.field),
                  boxShadow: _focus.hasFocus
                      ? [
                          BoxShadow(
                            color: (hasError ? AppColors.erro : AppColors.marca).withValues(alpha: 0.2),
                            spreadRadius: 4,
                          ),
                        ]
                      : null,
                ),
                child: TextField(
                  controller: widget.controller,
                  focusNode: _focus,
                  enabled: widget.enabled,
                  autofocus: widget.autofocus,
                  obscureText: widget.obscureText,
                  textCapitalization: widget.textCapitalization,
                  enableSuggestions: !widget.obscureText,
                  autocorrect: !widget.obscureText,
                  keyboardType: widget.multiline ? TextInputType.multiline : widget.keyboardType,
                  textInputAction: widget.textInputAction,
                  inputFormatters: widget.inputFormatters,
                  minLines: widget.multiline ? 4 : 1,
                  maxLines: widget.multiline ? null : 1,
                  textAlignVertical: widget.multiline ? TextAlignVertical.top : TextAlignVertical.center,
                  style: const TextStyle(color: AppColors.texto, fontSize: 16, height: 1.25),
                  onChanged: (value) {
                    field.didChange(value);
                    widget.onChanged?.call(value);
                    // Depois do primeiro erro, o aviso acompanha o que a pessoa digita.
                    if (field.hasError) field.validate();
                  },
                  decoration: InputDecoration(
                    // 12 + linha de 20 + 12 = 44 px; no texto longo, 8 + 4 x 20 + 8 = 96 px.
                    contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: widget.multiline ? 8 : 12),
                    hintText: widget.hint,
                    hintStyle: const TextStyle(color: AppColors.textoSecundario, fontSize: 16, height: 1.25),
                    border: border,
                    enabledBorder: border,
                    disabledBorder: border,
                    focusedBorder: border,
                  ),
                ),
              ),
            ),
            if (hasError) ...[
              const SizedBox(height: 8),
              Semantics(
                liveRegion: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(LucideIcons.circleAlert, size: 14, color: AppColors.erroForte),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        field.errorText!,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AppColors.erroForte,
                              fontWeight: FontWeight.w500,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Linha de situação do rodapé de um formulário: "Tudo pronto para ..." ou
/// quais itens faltam, pelo nome ("Falta 1 item para salvar a fazenda: a UF.").
/// [items] traz o nome de cada item obrigatório ainda vazio, com artigo.
String missingStatus(List<String> items, String purpose) {
  if (items.isEmpty) return 'Tudo pronto para $purpose.';
  final names = items.length == 1
      ? items.first
      : '${items.sublist(0, items.length - 1).join(', ')} e ${items.last}';
  final head = items.length == 1 ? 'Falta 1 item' : 'Faltam ${items.length} itens';
  return '$head para $purpose: $names.';
}

/// Erro de um campo que não é texto digitado (escolha numa lista), no mesmo
/// desenho do [AppTextField]: ícone, vermelho forte e anunciado por leitor de tela.
class FieldErrorText extends StatelessWidget {
  const FieldErrorText(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Semantics(
        liveRegion: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Icon(LucideIcons.circleAlert, size: 14, color: AppColors.erroForte),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.erroForte,
                      fontWeight: FontWeight.w500,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radii.dart';

class SheetOption<T> {
  const SheetOption({required this.value, required this.title, this.subtitle, this.icon});
  final T value;
  final String title;
  final String? subtitle;
  final IconData? icon;
}

/// Folha de escolha de uma opção (talhão, fazenda, tipo). Cada linha tem 48 px
/// no mínimo e a escolhida leva um "visto" além do destaque.
Future<T?> showOptionSheet<T>(
  BuildContext context, {
  required String title,
  required List<SheetOption<T>> options,
  T? selected,
  String emptyMessage = 'Nada para escolher.',
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.cartao,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.modal)),
    ),
    builder: (context) {
      final texts = Theme.of(context).textTheme;
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                child: Semantics(header: true, child: Text(title, style: texts.titleLarge)),
              ),
              const Divider(height: 1),
              if (options.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(emptyMessage, style: texts.bodyLarge?.copyWith(color: AppColors.textoSecundario)),
                )
              else
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final o in options)
                        InkWell(
                          onTap: () => Navigator.of(context).pop(o.value),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 48),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                              child: Row(
                                children: [
                                  if (o.icon != null) ...[
                                    Icon(o.icon, size: 16, color: AppColors.textoSecundario),
                                    const SizedBox(width: 12),
                                  ],
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(o.title, style: texts.titleMedium),
                                        if (o.subtitle != null)
                                          Text(o.subtitle!, style: texts.bodySmall?.copyWith(color: AppColors.textoSecundario)),
                                      ],
                                    ),
                                  ),
                                  if (o.value == selected)
                                    const Icon(LucideIcons.check, size: 18, color: AppColors.marca),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radii.dart';

/// Caixa onde todo conteúdo mora (`MOLDURA` do web): fundo de cartão, filete de
/// 1 px e raio 16, sem sombra. Nada de lista, aviso ou botão solto no fundo da
/// tela (antipadrão 25). Aceita [InkWell] dentro, pois é um [Material].
class Surface extends StatelessWidget {
  const Surface({super.key, required this.child, this.padding = EdgeInsets.zero});

  final Widget child;

  /// Zero por padrão: linhas de lista vão até a borda; texto solto usa `all(16)`.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.cartao,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.surface),
        side: const BorderSide(color: AppColors.divisoria),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// Faixa de título no topo de uma [Surface] ou entre blocos dela: 48 px,
/// `muted/60`, filete embaixo, título em `text-corpo` medium, ação opcional à direita.
class SurfaceTitle extends StatelessWidget {
  const SurfaceTitle(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: const BoxDecoration(
        color: AppColors.apoio60,
        border: Border(bottom: BorderSide(color: AppColors.divisoria)),
      ),
      child: Row(
        children: [
          Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
          ?trailing,
        ],
      ),
    );
  }
}

/// Título de bloco da tela (`Secao` do web: `text-secao`, 20/28) com a contagem
/// em cinza ao lado, sem parênteses, e 8 px até o [child]. O espaço entre
/// blocos (32 px) fica com quem empilha. O [child] deve ser uma [Surface].
class SectionBlock extends StatelessWidget {
  const SectionBlock({super.key, required this.title, required this.child, this.count});

  final String title;
  final int? count;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            alignment: Alignment.centerLeft,
            child: Text.rich(
              TextSpan(
                text: title,
                children: [
                  if (count != null)
                    TextSpan(
                      text: '  $count',
                      style: TextStyle(
                        fontWeight: FontWeight.w400,
                        color: AppColors.textoSecundario,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                ],
              ),
              style: texts.headlineSmall,
            ),
          ),
        ),
        const SizedBox(height: 8),
        child,
      ],
    );
  }
}

/// Esqueleto de carregamento (`Skeleton` do web): bloco `apoio` que pulsa.
/// Fica parado quando a pessoa pede menos movimento.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.width, this.height = 16, this.radius = AppRadii.field});

  final double? width;
  final double height;
  final double radius;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: FadeTransition(
        opacity: Tween<double>(begin: 1, end: 0.5).animate(_pulse),
        child: Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: AppColors.apoio,
            borderRadius: BorderRadius.circular(widget.radius),
          ),
        ),
      ),
    );
  }
}

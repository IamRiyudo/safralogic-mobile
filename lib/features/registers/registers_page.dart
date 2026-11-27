import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/page_header.dart';
import '../alerts/alerts_bell.dart';
import '../farms/farms_repository.dart';
import '../farms/farms_tab.dart';
import '../producers/producers_repository.dart';
import '../producers/producers_tab.dart';

/// Aba Cadastros: produtores e fazendas. Os talhões ficam na aba Talhões, que
/// ganhou "Novo talhão", e dentro da ficha da fazenda.
///
/// Ligar na navegação: `const RegistersPage()` como o corpo da aba "Cadastros"
/// (importar `features/registers/registers_page.dart`). Tem o próprio
/// `Scaffold` com a barra da marca, como `FieldsPage`.
class RegistersPage extends StatefulWidget {
  const RegistersPage({super.key, this.producers, this.farms});

  /// Trocam os repositórios nos testes.
  final ProducersRepository? producers;
  final FarmsRepository? farms;

  @override
  State<RegistersPage> createState() => _RegistersPageState();
}

class _RegistersPageState extends State<RegistersPage> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const BrandTitle(), actions: const [AlertsBell()]),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: _TabStrip(selected: _tab, onChanged: (i) => setState(() => _tab = i)),
          ),
          Expanded(
            child: IndexedStack(
              index: _tab,
              children: [
                ProducersTab(repository: widget.producers),
                FarmsTab(repository: widget.farms, producers: widget.producers),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Abas no topo da mesma caixa do conteúdo (faixa `muted/60`, aba ativa em
/// cartão com filete verde), alvo de 48 px.
class _TabStrip extends StatelessWidget {
  const _TabStrip({required this.selected, required this.onChanged});

  final int selected;
  final ValueChanged<int> onChanged;

  static const _labels = ['Produtores', 'Fazendas'];

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.apoio60,
          border: Border(
            top: BorderSide(color: AppColors.divisoria),
            left: BorderSide(color: AppColors.divisoria),
            right: BorderSide(color: AppColors.divisoria),
            bottom: BorderSide(color: AppColors.divisoria),
          ),
        ),
        child: Row(
          children: [
            for (var i = 0; i < _labels.length; i++)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: selected == i,
                  child: InkWell(
                    onTap: selected == i ? null : () => onChanged(i),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: selected == i ? AppColors.cartao : null,
                        border: Border(
                          bottom: BorderSide(
                            color: selected == i ? AppColors.marca : Colors.transparent,
                            width: 2,
                          ),
                        ),
                      ),
                      child: Text(
                        _labels[i],
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              color: selected == i ? AppColors.texto : AppColors.textoSecundario,
                            ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

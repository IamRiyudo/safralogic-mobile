import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/data/paged_list.dart';
import '../../core/widgets/app_alert.dart';
import '../producers/producers_repository.dart';
import '../registers/agenda_refresh.dart';
import '../registers/paged_surface.dart';
import 'farm_form_page.dart';
import 'farm_models.dart';
import 'farm_page.dart';
import 'farm_row.dart';
import 'farms_repository.dart';

/// Fazendas do agrônomo (`FazendasPage` do web): 20 por página, "Nova fazenda"
/// e a ficha ao tocar.
class FarmsTab extends StatefulWidget {
  const FarmsTab({super.key, this.repository, this.producers});

  final FarmsRepository? repository;
  final ProducersRepository? producers;

  @override
  State<FarmsTab> createState() => _FarmsTabState();
}

class _FarmsTabState extends State<FarmsTab> {
  late FarmsRepository _repo;
  late PagedList<FarmDetails> _list;
  bool _ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    _repo = widget.repository ?? FarmsRepository(dio: AppScope.of(context).api.dio);
    _list = PagedList<FarmDetails>(_repo.loader())..refresh();
  }

  @override
  void dispose() {
    _list.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final saved = await Navigator.of(context).push<FarmDetails>(
      MaterialPageRoute(
        builder: (_) => FarmFormPage(farms: widget.repository, producers: widget.producers),
      ),
    );
    if (saved == null) return;
    await _list.refresh();
    if (mounted) await refreshAgenda(context);
  }

  Future<void> _open(FarmDetails f) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => FarmPage(farmId: f.id, farms: widget.repository, producers: widget.producers),
      ),
    );
    if (mounted) await _list.refresh();
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _list.refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          PagedSurface<FarmDetails>(
            list: _list,
            noun: 'fazendas',
            header: Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton.icon(
                onPressed: _create,
                icon: const Icon(LucideIcons.plus, size: 16),
                label: const Text('Nova fazenda'),
              ),
            ),
            empty: EmptyState(
              icon: LucideIcons.landPlot,
              title: 'Nenhuma fazenda cadastrada',
              message: 'Cada fazenda pertence a um produtor e agrupa os talhões dele.',
              action: FilledButton(onPressed: _create, child: const Text('Cadastrar fazenda')),
            ),
            itemBuilder: (context, f) => FarmRow(farm: f, onTap: () => _open(f)),
          ),
        ],
      ),
    );
  }
}

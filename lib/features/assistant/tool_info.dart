import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'assistant_models.dart';
import 'sse_parser.dart';

/// O nome em português vem do servidor (`label`, `loading` e `icon` do evento).
/// Sem ele, o cartão diz isto: o nome técnico nunca aparece.
const defaultToolLabel = 'Consulta ao sistema';
const defaultToolLoading = 'Consultando…';

/// Chave do ícone (Lucide, kebab-case) -> ícone do app. Conjunto fechado: o
/// servidor só manda estas chaves; qualquer outra vira `settings`.
const _icons = <String, IconData>{
  'bell': LucideIcons.bell,
  'calculator': LucideIcons.calculator,
  'calendar': LucideIcons.calendar,
  'calendar-plus': LucideIcons.calendarPlus,
  'chart-column': LucideIcons.chartColumn,
  'circle-plus': LucideIcons.circlePlus,
  'clipboard-check': LucideIcons.clipboardCheck,
  'clipboard-list': LucideIcons.clipboardList,
  'cloud-sun': LucideIcons.cloudSun,
  'coins': LucideIcons.coins,
  'file-text': LucideIcons.fileText,
  'gavel': LucideIcons.gavel,
  'graduation-cap': LucideIcons.graduationCap,
  'history': LucideIcons.history,
  'map-pin': LucideIcons.mapPin,
  'microscope': LucideIcons.microscope,
  'package': LucideIcons.package,
  'package-plus': LucideIcons.packagePlus,
  'pencil': LucideIcons.pencil,
  'search': LucideIcons.search,
  'settings': LucideIcons.settings,
  'shield-check': LucideIcons.shieldCheck,
  'sprout': LucideIcons.sprout,
  'tractor': LucideIcons.tractor,
  'user-plus': LucideIcons.userPlus,
  'users': LucideIcons.users,
  'wheat': LucideIcons.wheat,
};

/// As chaves que o app conhece (os testes conferem o tamanho do conjunto).
Iterable<String> get toolIconKeys => _icons.keys;

IconData toolIcon(String? key) => _icons[key] ?? LucideIcons.settings;

/// Resume as chamadas de uma resposta num cartão por ferramenta
/// (`agruparFerramentas` do web). Rodando vence falha, e falha vence concluída:
/// esconder um erro no meio de vários sucessos daria a impressão de consulta inteira.
List<ToolUse> groupTools(List<ToolUse> tools) {
  int priority(ToolState s) => switch (s) {
    ToolState.running => 2,
    ToolState.failed => 1,
    ToolState.done => 0,
  };
  final byName = <String, ToolUse>{};
  for (final tool in tools) {
    final current = byName[tool.name];
    if (current == null || priority(tool.state) > priority(current.state)) {
      byName[tool.name] = tool;
    }
  }
  return byName.values.toList();
}

/// Aplica um evento de ferramenta ao registro da resposta. Fechamento (feito ou
/// falha) fecha a ÚLTIMA entrada "rodando" do mesmo nome: o modelo chama a mesma
/// ferramenta duas vezes e fechar a primeira deixaria o cartão errado girando.
/// O texto do fechamento é o do evento; se faltar, fica o da abertura.
List<ToolUse> applyToolEvent(List<ToolUse> tools, ToolEvent event) {
  if (event.state != ToolState.running) {
    final index = tools.lastIndexWhere(
      (t) => t.name == event.name && t.state == ToolState.running,
    );
    if (index >= 0) {
      final open = tools[index];
      return [...tools]
        ..[index] = ToolUse(
          event.name,
          event.state,
          label: event.label ?? open.label,
          loading: event.loading ?? open.loading,
          icon: event.icon ?? open.icon,
        );
    }
  }
  return [
    ...tools,
    ToolUse(
      event.name,
      event.state,
      label: event.label,
      loading: event.loading,
      icon: event.icon,
    ),
  ];
}

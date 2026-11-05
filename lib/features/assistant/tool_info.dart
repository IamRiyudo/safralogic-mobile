import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'assistant_models.dart';
import 'sse_parser.dart';

/// Como uma ferramenta aparece no cartão (`ferramentas.ts` do web).
class ToolInfo {
  const ToolInfo(this.label, this.icon, this.loadingText);

  final String label;
  final IconData icon;
  final String loadingText;
}

const _fallback = ToolInfo('', LucideIcons.settings, 'Executando…');

const _tools = <String, ToolInfo>{
  'callOcrWorker': ToolInfo(
    'Extração visual (OCR)',
    LucideIcons.eye,
    'Extraindo dados da imagem…',
  ),
  'callAgronomicExpert': ToolInfo(
    'Cérebro agronômico',
    LucideIcons.calculator,
    'Processando cálculos…',
  ),
  'callReviewerAgent': ToolInfo(
    'Revisão técnica',
    LucideIcons.clipboardCheck,
    'Elaborando laudo técnico…',
  ),
  'calcular_necessidade_calagem': ToolInfo(
    'Calagem (V%)',
    LucideIcons.flaskConical,
    'Calculando calagem…',
  ),
  'calcular_calagem_al_ca_mg': ToolInfo(
    'Calagem (Al)',
    LucideIcons.flaskConical,
    'Calculando calagem…',
  ),
  'recomendar_calcario': ToolInfo(
    'Recomendação de calcário',
    LucideIcons.mountain,
    'Recomendando calcário…',
  ),
  'calcular_gessagem': ToolInfo(
    'Gessagem',
    LucideIcons.layers,
    'Calculando gessagem…',
  ),
  'calcular_saturacao_bases': ToolInfo(
    'Saturação por bases',
    LucideIcons.chartPie,
    'Calculando saturação de bases…',
  ),
  'calcular_relacao_ca_mg': ToolInfo(
    'Relação Ca:Mg',
    LucideIcons.scale,
    'Calculando relação Ca:Mg…',
  ),
  'recomendar_adubacao_npk': ToolInfo(
    'Adubação NPK',
    LucideIcons.sprout,
    'Calculando NPK…',
  ),
  'interpretar_analise_solo': ToolInfo(
    'Análise de solo',
    LucideIcons.microscope,
    'Interpretando análise de solo…',
  ),
  'interpretar_micronutrientes': ToolInfo(
    'Micronutrientes',
    LucideIcons.atom,
    'Interpretando micronutrientes…',
  ),
  'sequential_thinking': ToolInfo(
    'Raciocínio',
    LucideIcons.brain,
    'Planejando análise…',
  ),
  'consultarEspecialistaManejo': ToolInfo(
    'Especialista em manejo',
    LucideIcons.graduationCap,
    'Consultando diretrizes Embrapa…',
  ),
  'consultarLegislacaoAgrofit': ToolInfo(
    'Auditoria MAPA',
    LucideIcons.gavel,
    'Consultando registro MAPA/Agrofit…',
  ),
  'searchAgroKnowledge': ToolInfo(
    'Base Embrapa',
    LucideIcons.sprout,
    'Consultando base Embrapa…',
  ),
  'searchProdutosFormulados': ToolInfo(
    'AGROFIT/MAPA',
    LucideIcons.shieldCheck,
    'Consultando defensivos registrados…',
  ),
  'createProducer': ToolInfo(
    'Cadastro de produtor',
    LucideIcons.userPlus,
    'Cadastrando produtor…',
  ),
  'createFarm': ToolInfo(
    'Cadastro de fazenda',
    LucideIcons.tractor,
    'Cadastrando fazenda…',
  ),
  'listProducers': ToolInfo(
    'Lista de produtores',
    LucideIcons.users,
    'Buscando produtores…',
  ),
  'getFarms': ToolInfo(
    'Lista de fazendas',
    LucideIcons.tractor,
    'Buscando fazendas…',
  ),
  'listFields': ToolInfo(
    'Lista de talhões',
    LucideIcons.mapPin,
    'Buscando talhões…',
  ),
  'createField': ToolInfo(
    'Cadastro de talhão',
    LucideIcons.circlePlus,
    'Cadastrando talhão…',
  ),
  'listOperationsByFieldName': ToolInfo(
    'Operações do talhão',
    LucideIcons.history,
    'Buscando operações do talhão…',
  ),
  'listScheduledOperationsByUserId': ToolInfo(
    'Agenda geral',
    LucideIcons.calendar,
    'Consultando sua agenda…',
  ),
  'createOperationByFieldName': ToolInfo(
    'Agendamento de operação',
    LucideIcons.calendarPlus,
    'Registrando agendamento…',
  ),
  'searchPendingOperationsByField': ToolInfo(
    'Busca de agendamentos',
    LucideIcons.search,
    'Localizando operações…',
  ),
  'rescheduleOperation': ToolInfo(
    'Reagendamento',
    LucideIcons.calendar,
    'Alterando data e hora…',
  ),
  'listSoilAnalysesByField': ToolInfo(
    'Análises de solo',
    LucideIcons.microscope,
    'Buscando análises…',
  ),
  'extractSoilAnalysisData': ToolInfo(
    'Extração do PDF de solo',
    LucideIcons.fileText,
    'Extraindo dados do PDF…',
  ),
  'getUserGuide': ToolInfo(
    'Guia do usuário',
    LucideIcons.bookOpen,
    'Gerando guia de uso…',
  ),
};

/// O backend pode criar ferramenta nova sem avisar o app: o nome técnico vira o
/// rótulo e o ícone é genérico, em vez de quebrar o chat.
ToolInfo toolInfo(String technicalName) {
  final info = _tools[technicalName];
  return info ?? ToolInfo(technicalName, _fallback.icon, _fallback.loadingText);
}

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
      byName[tool.name] = ToolUse(tool.name, tool.state);
    }
  }
  return byName.values.toList();
}

/// Aplica um evento de ferramenta ao registro da resposta. Fechamento (feito ou
/// falha) fecha a ÚLTIMA entrada "rodando" do mesmo nome: o modelo chama a mesma
/// ferramenta duas vezes e fechar a primeira deixaria o cartão errado girando.
List<ToolUse> applyToolEvent(List<ToolUse> tools, ToolEvent event) {
  if (event.state != ToolState.running) {
    final index = tools.lastIndexWhere(
      (t) => t.name == event.name && t.state == ToolState.running,
    );
    if (index >= 0) {
      return [...tools]..[index] = ToolUse(event.name, event.state);
    }
  }
  return [...tools, ToolUse(event.name, event.state)];
}

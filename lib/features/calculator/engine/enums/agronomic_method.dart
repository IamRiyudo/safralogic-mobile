/// Tradução de `AgronomicMethod.java` (backend): método agronômico de cada
/// cálculo, com a referência bibliográfica e as premissas assumidas. A fonte
/// faz parte do resultado: dose sem o manual que a sustenta não é auditável.
library;

enum AgronomicMethod {
  soilFertilityIndices(
    "SOIL_FERTILITY_INDICES",
    "Índices do complexo sortivo (SB, CTC efetiva, CTC total, V%, m% e PST)",
    "SB = Ca + Mg + K + Na | t = SB + Al | T = SB + (H+Al) | V% = 100 x SB/T | m% = 100 x Al/t | PST = 100 x Na/T",
    "EMBRAPA SOLOS. Manual de Métodos de Análise de Solo. 3. ed. rev. ampl. Brasília, 2017. "
        "Parte II, cap. 6 - Complexo sortivo do solo e cap. 7 - Percentagem de saturação "
        "por alumínio. "
        "Classes de m%: EMBRAPA. Conceitos de fertilidade do solo e manejo adequado para as "
        "regiões tropicais. Boletim de Pesquisa e Desenvolvimento 8, 2010, Tabela 4 "
        "(adaptada de Osaki, 1991). "
        "PST e suas classes: EMBRAPA. Guia prático para interpretação de resultados "
        "de análises de solos. Aracaju: Embrapa Tabuleiros Costeiros, 2015. "
        "(Documentos, 206), Tabelas 2 e 4.",
    [
      "Teores trocáveis da camada arável informados pelo laudo, em cmolc/dm3 ou mmolc/dm3",
      "Sódio é opcional e entra na soma de bases quando informado",
      "Sem Al trocável no laudo (padrão IAC/SP, que determina H+Al em conjunto), "
          "a CTC efetiva e o m% não são calculados",
      "PST sobre a CTC potencial (T); sem sódio no laudo, não é calculada",
      "Classes de PST: NORMAL abaixo de 6%, ATTENTION de 6% a 15% e SODIC a "
          "partir de 15%. SODIC é alerta, não diagnóstico: a classificação de "
          "solo sódico exige também condutividade elétrica do extrato de "
          "saturação, RAS e pH (Tabela 2 do Doc. 206)",
    ],
  ),
  limingBaseSaturation(
    "LIMING_BASE_SATURATION",
    "Necessidade de calagem pelo método da saturação por bases",
    "NC (t/ha) = T x (V2 - V1) / 100 x f, onde f = 100 / PRNT; quantidade aplicada "
        "QC = NC x SC/100 x PF/20",
    "SOUSA, D. M. G. de; LOBATO, E. Correção do solo e adubação da cultura da soja. "
        "Planaltina: EMBRAPA-CPAC, 1996. (Circular Técnica, 33). "
        "Mesmo método em EMBRAPA, Boletim de Pesquisa e Desenvolvimento 8, 2010. "
        "Ajuste de profundidade e superfície (QC = NC x SC/100 x PF/20, NC para 0-20 cm): "
        "BORGES, A. L.; GIRARDI, E. A.; SOUZA, L. da S. Calagem e adubação para os citros. In: "
        "BORGES, A. L. (ed.). Recomendações de calagem e adubação para abacaxi, acerola, banana, "
        "citros, mamão, mandioca, manga e maracujá. Brasília, DF: Embrapa, 2021. Cap. 9, p. 170; "
        "mesma regra da 5ª Aproximação (CFSEMG, 1999, cap. 8).",
    [
      "A NC vale para a camada de 0-20 cm em área total; a quantidade aplicada se "
          "ajusta pela profundidade de incorporação (PF/20) e pela superfície coberta "
          "(SC/100), conforme Embrapa (2021, cap. 9, p. 170) e a 5ª Aproximação (CFSEMG, 1999)",
      "V2 é definido pelo agrônomo conforme a cultura e o manual da região: no Cerrado, "
          "50% atende a maioria das culturas de sequeiro (Circular Técnica 33); "
          "no RS e em SC, o manual de 2016 associa os pH de referência 5,5, 6,0 e "
          "6,5 a V2 de 65, 75 e 85%",
      "Na soja do Cerrado, V acima de 60% tende a reduzir a produção por deficiência "
          "induzida de Zn, Cu e Mn (Circular Técnica 33)",
      "Dose zero quando a saturação atual já alcança a desejada",
    ],
  ),
  gypsumClayContent(
    "GYPSUM_CLAY_CONTENT",
    "Necessidade de gesso agrícola em função do teor de argila",
    "DG (kg/ha) = 50 x argila(%) para culturas anuais | 75 x argila(%) para culturas perenes",
    "SOUSA, D. M. G. de; LOBATO, E.; REIN, T. A. Uso de gesso agrícola nos solos do Cerrado. "
        "Planaltina: Embrapa Cerrados, 2005. (Circular Técnica, 32).",
    [
      "Gesso agrícola com 15% de enxofre, aplicado a lanço",
      "Indicação quando a camada subsuperficial apresenta m% acima de 20% "
          "ou cálcio abaixo de 0,5 cmolc/dm3",
      "Amostragem de 20-40 e 40-60 cm para anuais, acrescida de 60-80 cm para perenes",
    ],
  ),
  limingSmpIndex(
    "LIMING_SMP_INDEX",
    "Necessidade de calagem pelo índice SMP (método oficial do RS e de SC)",
    "Dose tabelada pelo índice SMP e pelo pH em água desejado (Tabela 5.2), corrigida por "
        "100 / PRNT; quantidade aplicada QC = dose x SC/100 x PF/20 | solo pouco tamponado "
        "(SMP > 6,3): NC = a + b x MO + c x Al, lado a lado com a tabela",
    "COMISSÃO DE QUÍMICA E FERTILIDADE DO SOLO - RS/SC. Manual de calagem e adubação "
        "para os Estados do Rio Grande do Sul e de Santa Catarina. 11. ed. "
        "Porto Alegre: SBCS - Núcleo Regional Sul, 2016. Tabela 5.2 (mesmos valores "
        "da Tabela 6.2 da 10. ed., 2004). Proporção da profundidade: mesmo manual, cap. 3 "
        "(0-30 cm = 1,5 × a dose de 0-20 cm).",
    [
      "Índice SMP pela solução tampão SMP (Shoemaker et al., 1961) ou pelo Tampão "
          "Santa Maria, que o manual considera equivalentes para a tabela",
      "Dose tabelada para a camada de 0-20 cm com calcário de PRNT 100%, corrigida "
          "pelo PRNT informado; para outra profundidade ou aplicação em faixa, ajustada "
          "por PF/20 e SC/100 (o manual usa 1,5 × a dose para corrigir 0-30 cm, cap. 3)",
      "pH de referência conforme a cultura (Tabela 5.1): 6,0 para soja, milho, trigo, "
          "feijão e a maioria dos grãos; 5,5 ou 6,5 para outras culturas",
      "Grãos (Tabela 5.3): calagem indicada com pH em água abaixo de 5,5. Em plantio "
          "direto consolidado sem restrição na camada de 10-20 cm (amostra de 0-10 cm), "
          "1/4 da dose indicada para pH 6,0, em superfície e limitada a 5 t/ha (PRNT "
          "100%); não aplicar quando V for 65% ou mais e a saturação por Al menor que 10%. "
          "Com restrição na camada de 10-20 cm (pH abaixo de 5,5 e Al de 30% ou mais), "
          "dose cheia para pH 6,0 incorporada, pelo SMP médio das camadas 0-10 e 10-20 cm",
      "Em solos pouco tamponados (arenosos ou pobres em matéria orgânica, em geral SMP "
          "acima de 6,3) o índice SMP pode subestimar a dose; com MO (%) e Al (cmolc/dm3) "
          "informados, a dose sai também pelas equações do item 5.2.1 (pH 5,5: -0,653 + "
          "0,480 MO + 1,937 Al; pH 6,0: -0,516 + 0,805 MO + 2,435 Al; pH 6,5: -0,122 + "
          "1,193 MO + 2,713 Al), com os mesmos ajustes de PRNT e aplicação. As duas doses "
          "saem lado a lado: a textura, que decide, quem confere é o agrônomo; resultado "
          "negativo vale zero",
      "Calibrado para os solos do RS e de SC",
    ],
  ),
  limingAluminumCalciumMagnesium(
    "LIMING_ALUMINUM_CALCIUM_MAGNESIUM",
    "Necessidade de calagem pela neutralização do Al³⁺ e elevação dos teores de Ca²⁺ + Mg²⁺",
    "NC (t/ha, PRNT 100%) = CA + CD, com CA = Y x [Al - (mt x t / 100)] e CD = X - (Ca + Mg), "
        "cada uma igual a zero quando negativa; Y interpolado no quadro do manual pelo "
        "P-remanescente ou pela argila; dose = NC x 100/PRNT; QC = dose x SC/100 x PF/20",
    "ALVAREZ V., V. H.; RIBEIRO, A. C. Calagem. In: RIBEIRO, A. C.; GUIMARÃES, P. T. G.; "
        "ALVAREZ V., V. H. (Ed.). Recomendações para o uso de corretivos e fertilizantes em "
        "Minas Gerais: 5ª Aproximação. Viçosa, MG: CFSEMG, 1999. Cap. 8, item 8.2.1 (fórmula, "
        "observações sobre CA e CD negativos e quadros de Y), Quadro 8.1 (mt e X por cultura) "
        "e exemplo resolvido do cafeeiro (argila 60%, P-rem 9,4 mg/L -> NC 4,94 e 4,92 t/ha).",
    [
      "Método da 5ª Aproximação (Minas Gerais), indicado ao lado da saturação por bases; "
          "exige o Al trocável separado no laudo (t = SB + Al)",
      "CA e CD negativos valem zero, como manda o manual: Al abaixo do tolerado não "
          "desconta o Ca+Mg que falta, e Ca+Mg acima de X não desconta a correção da acidez",
      "Y pelo P-remanescente quando informado (o manual o prefere: capta a mineralogia e a "
          "matéria orgânica, não só a argila); sem P-rem, pela argila. Y é interpolado "
          "linearmente nas faixas dos quadros do manual, como no exemplo resolvido; as "
          "equações contínuas que o manual também oferece dariam até 0,04 de diferença "
          "no Y e não reproduzem o exemplo",
      "mt (saturação por Al máxima tolerada) e X (Ca+Mg exigido) da cultura pelo Quadro 8.1; "
          "sem mt, vale a forma simplificada Y x Al + [X - (Ca + Mg)]",
      "A NC é de carbonato de cálcio com PRNT 100% para 0-20 cm em área total; a dose se "
          "corrige pelo PRNT e se ajusta pela profundidade e pela superfície (5ª Aproximação)",
    ],
  ),
  cationBalance(
    "CATION_BALANCE",
    "Balanço de cátions: relações entre bases e participação de Ca, Mg e K na CTC a pH 7,0",
    "Ca/Mg | Ca/K | Mg/K | (Ca+Mg)/K | %Ca = 100 x Ca/T | %Mg = 100 x Mg/T | %K = 100 x K/T, "
        "com T = SB + (H+Al)",
    "LOPES, A. S.; GUILHERME, L. R. G. Interpretação de análise de solo: conceitos e "
        "aplicações. Ed. rev. São Paulo: ANDA, 2004. (Boletim Técnico, 2). "
        "Participações: balanço teórico ideal de saturação de cátions da CTC a pH 7,0 "
        "(Ca 60-70%, Mg 10-20%, K 2-5%). Relações: Tabela 5A do anexo, coluna "
        "\"Adequado\" (adaptada de SOUSA & LOBATO, 2002): Ca/Mg 2-10, Ca/K 15-25, "
        "Mg/K 5-15, (Ca+Mg)/K 20-30. Participação do K também pela Tabela 5A: "
        "\"Adequado\" 2 a 3% (\"Alto\" acima de 3%).",
    [
      "Teores trocáveis da camada arável em cmolc/dm3 ou mmolc/dm3; as relações "
          "independem da unidade e as participações usam a CTC a pH 7,0 (T)",
      "ADEQUATE é a faixa \"Adequado\" da fonte; abaixo dela ficam os níveis "
          "\"Baixo\" e \"Médio\" da Tabela 5A (BELOW_RANGE) e acima, o "
          "\"Alto\" (ABOVE_RANGE)",
      "Relação com divisor zero (Mg ou K ausentes na amostra) vem nula, com o "
          "motivo, em vez de erro",
      "Participação do K classificada pelas duas faixas do boletim, cada uma com a "
          "sua fonte: balanço teórico ideal (2-5%) e Tabela 5A do Cerrado (2-3%)",
      "A fonte ressalva que a relação Ca:Mg deve ficar entre 1:1 e 10:1, "
          "respeitando-se sempre o teor mínimo de 0,5 cmolc/dm3",
    ],
  ),
  gypsumBoletim100(
    "GYPSUM_BOLETIM_100",
    "Necessidade de gesso agrícola pelo teor de argila (Boletim 100, São Paulo)",
    "NG (kg/ha) = 6 x argila (g/kg)",
    "RAIJ, B. van; CANTARELLA, H.; QUAGGIO, J. A.; FURLANI, A. M. C. (Ed.). Recomendações de "
        "adubação e calagem para o Estado de São Paulo. 2. ed. rev. atual. Campinas: Instituto "
        "Agronômico/Fundação IAC, 1996. (Boletim Técnico, 100). Item 6.4 (redução da acidez do "
        "subsolo) e recomendações de café, cana-de-açúcar e forrageiras.",
    [
      "Amostra da camada de 20-40 cm; a argila é a da mesma amostra",
      "Indicação com cálcio abaixo de 4 mmolc/dm3 e/ou saturação por alumínio acima de 40% "
          "(texto geral e cana-de-açúcar) ou de 50% (café, alfafa e leguminosas "
          "forrageiras do Grupo I)",
      "O manual ressalva que o efeito se espera \"desde que os teores de alumínio não sejam "
          "muito elevados\"; como ele não dá o número, a calculadora não aplica esse limite",
      "Gesso distribuído na superfície, sem incorporação profunda (é solúvel em água); o "
          "efeito perdura por vários anos",
      "Conferido na 2ª edição (1996); a edição de 2022 não estava acessível para conferência",
    ],
  );

  const AgronomicMethod(this.code, this.methodName, this.formula, this.source, this.assumptions);

  /// Nome da constante no Java (o código que viaja no JSON).
  final String code;
  final String methodName;
  final String formula;
  final String source;
  final List<String> assumptions;

  static AgronomicMethod fromCode(String code) =>
      values.firstWhere((m) => m.code == code, orElse: () => throw ArgumentError('Método desconhecido: $code'));
}

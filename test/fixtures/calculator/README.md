# Vetores de paridade da calculadora offline

Cada arquivo `*.json.gz` é a saída do **Java** (o backend SafraLogic) para um
conjunto de entradas: o pedido e a resposta JSON completa, com a escala dos
números. Os testes em `test/calculator/` rodam as mesmas entradas pelo motor
Dart (`lib/features/calculator/engine/`) e comparam o JSON inteiro. Divergência
nunca se resolve ajustando o teste: ou o Dart está errado, ou a regra mudou no
Java (regere os vetores), ou o Java está errado (relate, não corrija aqui).

| Arquivo | Gerador (backend, `src/test/.../agrocalculator/parity/`) |
|---|---|
| `java_decimal.json.gz` | `JavaDecimalVectorsTest` (operações do `BigDecimal`) |
| `agronomic_format.json.gz` | `AgronomicFormatVectorsTest` (texto da fita, NBR 5891) |
| `indices.json.gz` | `IndicesVectorsTest` (índices do complexo sortivo e balanço de cátions) |
| `liming.json.gz` | `LimingVectorsTest` (calagem V%, SMP e Al/Ca+Mg; regiões; culturas) |
| `gypsum.json.gz` | `GypsumVectorsTest` (Circular Técnica 32 e Boletim 100) |
| `interpretation.json.gz` | `InterpretationVectorsTest` (quatro manuais regionais) |
| `fertilization.json.gz` | `FertilizationVectorsTest` (soja e milho) |
| `diagnosis.json.gz` | `DiagnosisVectorsTest` (diagnóstico do laudo: o que calcular e as pendências) |
| `csv.json.gz` | `CsvVectorsTest` (CSV do histórico de cálculos, texto exato) |
| `rules_version.json.gz` | `RulesVersionVectorsTest` (a `AgronomicRules.RULES_VERSION` do servidor) |

## Como regerar

Na pasta do backend (`safralogic-backend`), com o app ao lado (`../safralogic-mobile`):

```sh
./mvnw test -Dtest='*VectorsTest' \
  -Dcalculator.vectors.dir=../safralogic-mobile/test/fixtures/calculator
```

As sementes são fixas em cada teste: a mesma regra gera os mesmos arquivos (o
cabeçalho do gzip não leva data). Mudou regra no Java? Regere, rode
`flutter test test/calculator` e traduza a mudança para o Dart até ficar verde;
suba o `rulesVersion` nos dois lados.

Sem `-Dcalculator.vectors.dir`, os arquivos saem em `target/calculator-vectors`
do backend.

## Formato

- `java_decimal`, `agronomic_format`: `{"seed", "cases": [{"op", ...}]}`.
- `csv`: `{"cases": [{"name", "documents", "expected"}]}` com o texto do CSV.
- Os demais: `{"seed", "cases": [{"name", "endpoint", "request", "expected"}]}`,
  com `expected.status` em `ok` (`body` = resposta JSON), `business` (`code` e
  `message` do erro de regra) ou `invalid` (`violations` = mensagens do Bean
  Validation, ordenadas). Endpoints `get:*` são as consultas sem corpo.
- Números do pedido vão como texto para guardar a escala digitada (o app
  entrega `double`, que o Jackson lê pelo `toString`).

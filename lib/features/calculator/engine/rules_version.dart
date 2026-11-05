/// Versão das regras agronômicas, igual à do backend
/// (`AgronomicRules.RULES_VERSION`, domínio do módulo `agrocalculator`).
///
/// Sobe sempre que uma tabela, fórmula, texto ou arredondamento muda, nos dois
/// lados juntos. `test/calculator/rules_version_test.dart` compara com o valor
/// que o Java gravou nos vetores: se um lado muda sem o outro, o teste fica
/// vermelho. Com sinal e app defasado, a tela deve avisar e preferir o servidor.
const String rulesVersion = '2026.11.05-1';

/// Unidade da federação: a sigla que o servidor guarda e o nome que a pessoa lê.
class BrazilianState {
  const BrazilianState(this.code, this.name);

  final String code;
  final String name;
}

/// As 27 UFs, em ordem alfabética do nome (a ordem que a pessoa procura).
const brazilianStates = <BrazilianState>[
  BrazilianState('AC', 'Acre'),
  BrazilianState('AL', 'Alagoas'),
  BrazilianState('AP', 'Amapá'),
  BrazilianState('AM', 'Amazonas'),
  BrazilianState('BA', 'Bahia'),
  BrazilianState('CE', 'Ceará'),
  BrazilianState('DF', 'Distrito Federal'),
  BrazilianState('ES', 'Espírito Santo'),
  BrazilianState('GO', 'Goiás'),
  BrazilianState('MA', 'Maranhão'),
  BrazilianState('MT', 'Mato Grosso'),
  BrazilianState('MS', 'Mato Grosso do Sul'),
  BrazilianState('MG', 'Minas Gerais'),
  BrazilianState('PA', 'Pará'),
  BrazilianState('PB', 'Paraíba'),
  BrazilianState('PR', 'Paraná'),
  BrazilianState('PE', 'Pernambuco'),
  BrazilianState('PI', 'Piauí'),
  BrazilianState('RJ', 'Rio de Janeiro'),
  BrazilianState('RN', 'Rio Grande do Norte'),
  BrazilianState('RS', 'Rio Grande do Sul'),
  BrazilianState('RO', 'Rondônia'),
  BrazilianState('RR', 'Roraima'),
  BrazilianState('SC', 'Santa Catarina'),
  BrazilianState('SP', 'São Paulo'),
  BrazilianState('SE', 'Sergipe'),
  BrazilianState('TO', 'Tocantins'),
];

/// O estado da sigla (sem diferenciar maiúsculas), ou nulo se não existir.
BrazilianState? stateByCode(String? code) {
  final wanted = code?.trim().toUpperCase();
  for (final s in brazilianStates) {
    if (s.code == wanted) return s;
  }
  return null;
}

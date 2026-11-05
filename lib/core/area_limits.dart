/// Maior área, em hectares, que o servidor guarda (coluna `numeric(12,4)`:
/// 99.999.999,9999). Acima disso o cadastro falharia no banco; o formulário
/// recusa antes, no campo.
const maxAreaHectares = 99999999.9999;

const maxAreaMessage = 'A área máxima é 99.999.999,9999 ha.';

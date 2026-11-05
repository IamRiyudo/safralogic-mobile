import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/auth/auth_validators.dart';

void main() {
  group('usuário e senha do login', () {
    test('vazios são recusados com a mensagem do web', () {
      expect(requireUsername(''), 'Digite o seu usuário.');
      expect(requirePassword(''), 'Digite a sua senha.');
    });

    test('preenchidos passam', () {
      expect(requireUsername('maria'), isNull);
      expect(requirePassword('x'), isNull);
    });
  });

  group('validateEmail', () {
    test('vazio ou só espaços pede o e-mail', () {
      expect(validateEmail(''), 'Digite o seu e-mail.');
      expect(validateEmail('   '), 'Digite o seu e-mail.');
    });

    test('sem @ ou sem domínio é recusado', () {
      const message =
          'Confira o e-mail: precisa ter @ e o domínio, como nome@fazenda.com.br.';
      expect(validateEmail('maria'), message);
      expect(validateEmail('maria@fazenda'), message);
      expect(validateEmail('maria@@fazenda.com'), message);
      expect(validateEmail('ma ria@fazenda.com'), message);
    });

    test('e-mail válido passa, mesmo com espaços nas pontas', () {
      expect(validateEmail('maria@fazenda.com.br'), isNull);
      expect(validateEmail('  maria@fazenda.com.br '), isNull);
    });
  });

  group('validateResetCode', () {
    const message = 'Digite os 6 números do código que chegou no seu e-mail.';

    test('6 dígitos passa', () => expect(validateResetCode('123456'), isNull));

    test('5 dígitos é recusado', () {
      expect(validateResetCode('12345'), message);
    });

    test('7 dígitos, letras e vazio são recusados', () {
      expect(validateResetCode('1234567'), message);
      expect(validateResetCode('12345a'), message);
      expect(validateResetCode(''), message);
    });
  });

  group('validateResetPassword (redefinição por código)', () {
    test('menos de 6 caracteres é recusado', () {
      expect(validateResetPassword('12345'), 'Use pelo menos 6 caracteres.');
    });

    test('6 caracteres basta, sem exigir símbolo', () {
      expect(validateResetPassword('abcdef'), isNull);
    });
  });

  group('validateStrongPassword', () {
    const rule =
        'Use letra maiúscula, minúscula, número e um destes símbolos: @ \$ ! % * ? &';

    test('menos de 8 caracteres', () {
      expect(validateStrongPassword('Ab1@'), 'Use pelo menos 8 caracteres.');
    });

    test('sem símbolo é recusada', () {
      expect(validateStrongPassword('Senha1234'), rule);
    });

    test('sem maiúscula, sem minúscula ou sem número é recusada', () {
      expect(validateStrongPassword('senha123@'), rule);
      expect(validateStrongPassword('SENHA123@'), rule);
      expect(validateStrongPassword('Senhaaaa@'), rule);
    });

    test('símbolo fora da lista (#) é recusado', () {
      expect(validateStrongPassword('Senha123#'), rule);
    });

    test('senha forte passa', () {
      expect(validateStrongPassword('Senha123@'), isNull);
      expect(validateStrongPassword('Nova\$enha9'), isNull);
    });
  });

  group('senha temporária e confirmação', () {
    test('temporária vazia pede a senha do e-mail', () {
      expect(validateTemporaryPassword(''),
          'Digite a senha temporária que chegou por e-mail.');
      expect(validateTemporaryPassword('Temp@123'), isNull);
    });

    test('confirmação vazia pede para digitar de novo', () {
      expect(validatePasswordConfirmation('', 'Senha123@'),
          'Digite a nova senha de novo, para conferir.');
    });

    test('confirmação diferente é recusada', () {
      expect(validatePasswordConfirmation('Senha123!', 'Senha123@'),
          'As duas senhas novas estão diferentes. Digite igual nos dois campos.');
    });

    test('confirmação igual passa', () {
      expect(validatePasswordConfirmation('Senha123@', 'Senha123@'), isNull);
    });
  });
}

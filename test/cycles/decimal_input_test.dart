import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/cycles/decimal_input.dart';

void main() {
  group('readBrazilianDecimal (ponto é milhar, vírgula é decimal)', () {
    test('lê milhar e decimal do jeito brasileiro', () {
      expect(readBrazilianDecimal('1.234,50').value, 1234.5);
      expect(readBrazilianDecimal('9.100').value, 9100);
      expect(readBrazilianDecimal('9100').value, 9100);
      expect(readBrazilianDecimal('0,5').value, 0.5);
    });
    test('ponto que não forma milhar segue decimal (teclado em inglês)', () {
      expect(readBrazilianDecimal('2.5').value, 2.5);
      expect(readBrazilianDecimal('12.3456').value, 12.3456);
    });
    test('vazio não é zero; lixo e mistura são inválidos', () {
      expect(readBrazilianDecimal('   ').isEmpty, isTrue);
      expect(readBrazilianDecimal('abc').isInvalid, isTrue);
      expect(readBrazilianDecimal('1,234.5').isInvalid, isTrue);
    });
  });

  group('readCost (CostValue do servidor: >= 0, 10 inteiros, 2 casas)', () {
    test('em branco é sem custo, nunca zero', () {
      final r = readCost('');
      expect(r.isEmpty, isTrue);
      expect(r.value, isNull);
      expect(r.error, isNull);
    });
    test('zero vale: declara que não custou nada', () => expect(readCost('0').value, 0));
    test('negativo e texto avisam no campo', () {
      expect(readCost('-1').error, 'Digite um valor em reais, igual ou maior que zero.');
      expect(readCost('abc').error, 'Digite um valor em reais, igual ou maior que zero.');
    });
    test('mais de 2 casas e mais de 10 inteiros avisam', () {
      expect(readCost('1,234').error, 'Use até 2 casas depois da vírgula.');
      expect(readCost('12345678901').error, 'Use até 10 dígitos antes da vírgula.');
      expect(readCost('1.533,95').value, 1533.95);
    });
  });

  group('readExpectedPrice (ExpectedPriceRequest: > 0, 8 inteiros, 2 casas; vazio apaga)', () {
    test('em branco apaga o preço', () => expect(readExpectedPrice('').isEmpty, isTrue));
    test('zero e negativo avisam', () {
      const msg = 'Digite um preço maior que zero, ou deixe em branco para apagar.';
      expect(readExpectedPrice('0').error, msg);
      expect(readExpectedPrice('-3').error, msg);
    });
    test('limites de casas e dígitos', () {
      expect(readExpectedPrice('10,999').error, 'Use até 2 casas depois da vírgula.');
      expect(readExpectedPrice('123456789').error, 'Use até 8 dígitos antes da vírgula.');
      expect(readExpectedPrice('120,5').value, 120.5);
    });
  });

  group('colheita (RecordHarvestRequest)', () {
    test('sacas: aceita zero, 2 casas, 10 inteiros', () {
      expect(readHarvestBags('0').value, 0);
      expect(readHarvestBags('-1').error, 'Digite um número igual ou maior que zero.');
      expect(readHarvestBags('1,234').error, 'Use até 2 casas decimais.');
      expect(readHarvestBags('12345678901').error, 'Use até 10 dígitos antes da vírgula.');
    });
    test('área colhida: opcional, maior que zero, 4 casas, 8 inteiros', () {
      expect(readHarvestArea('').isEmpty, isTrue);
      expect(readHarvestArea('0').error, 'Digite uma área maior que zero, ou deixe vazio.');
      expect(readHarvestArea('1,23456').error, 'Use até 4 casas decimais.');
      expect(readHarvestArea('123456789').error, 'Use até 8 dígitos antes da vírgula.');
      expect(readHarvestArea('9,5').value, 9.5);
    });
    test('preço da saca: opcional, maior que zero, 2 casas, 8 inteiros', () {
      expect(readSalePrice('').isEmpty, isTrue);
      expect(readSalePrice('0').error, 'Digite um preço maior que zero, ou deixe vazio.');
      expect(readSalePrice('1,234').error, 'Use até 2 casas decimais.');
      expect(readSalePrice('70').value, 70);
    });
  });

  test('decimalText devolve o valor ao campo com vírgula e sem milhar', () {
    expect(decimalText(1234.5, 2), '1234,50');
    expect(decimalText(10.0, 4), '10,00');
    expect(decimalText(1.2345, 4), '1,2345');
    expect(decimalText(null, 2), '');
  });
}

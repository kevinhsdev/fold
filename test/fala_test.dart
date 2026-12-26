// O que se fala, o que se pergunta e o que a câmera lê na etiqueta.

import 'package:controle_gastos/fala.dart';
import 'package:controle_gastos/planejamento.dart';
import 'package:controle_gastos/simulador.dart';
import 'package:controle_gastos/transacao.dart';
import 'package:flutter_test/flutter_test.dart';

final hoje = DateTime(2026, 12, 27, 10);

Transacao gasto(
  String nome,
  int reais,
  int dia, {
  String categoria = 'Outros',
  String? devedor,
}) => Transacao(
  descricao: nome,
  centavos: reais * 100,
  ehEntrada: false,
  categoria: categoria,
  data: DateTime(2026, 12, dia, 9),
  devedor: devedor,
);

final lista = [
  gasto('Mercado Dia', 100, 27, categoria: 'Alimentação'),
  gasto('Padaria', 30, 26, categoria: 'Alimentação'),
  gasto('Cinema', 50, 10, devedor: 'Ana'),
];

Pedido? dizer(String texto) => entender(
  texto,
  Simulador(
    Panorama(
      lista: lista,
      fixas: const [],
      cartoes: [CartaoDeCredito(nome: 'Nubank', fechamento: 1, vencimento: 8)],
      hoje: hoje,
    ),
    const [],
  ),
  lista,
  hoje,
);

void main() {
  test('números por extenso', () {
    for (final (dito, escrito) in [
      ('gastei trinta na padaria', 'gastei 30 na padaria'),
      ('trinta e dois reais e cinquenta centavos', '32,50 reais'),
      ('32 reais e 5 centavos', '32,05 reais'),
      ('mil e duzentos de aluguel', '1200 de aluguel'),
      ('dois mil trezentos e quarenta e cinco', '2345'),
      ('um café de sete', 'um café de 7'),
      ('três pães', '3 pães'),
      ('cem reais', '100 reais'),
      ('cinquenta centavos', '0,50'),
    ]) {
      expect(trocarNumeros(dito), escrito);
    }
  });

  test('gastos', () {
    for (final (texto, nome, centavos) in [
      ('gastei trinta na padaria', 'Padaria', 3000),
      ('paguei R\$ 32,50 no mercado ontem', 'Mercado', 3250),
      ('comprei um tênis de duzentos reais em três vezes', 'Tênis', 20000),
    ]) {
      final p = dizer(texto) as Lancar;
      expect((p.frase.descricao, p.frase.centavos), (nome, centavos));
    }
    expect(
      (dizer('recebi mil e quinhentos do João') as Lancar).frase.ehEntrada,
      isTrue,
    );
  });

  test('o cartão também se fala', () {
    for (final (texto, temCartao) in [
      ('gastei 30 na padaria no nubank', true),
      ('30 na padaria no cartão', true),
      ('30 na padaria', false),
    ]) {
      final p = dizer(texto) as Lancar;
      expect((p.cartao != null, p.frase.descricao), (temCartao, 'Padaria'));
    }
  });

  test('"posso comprar" abre o simulador', () {
    final p =
        dizer('posso comprar um tênis de duzentos em 3 vezes?') as Comprar;
    expect((p.centavos, p.vezes), (20000, 3));
    expect(
      (dizer('dá para levar uma TV de 1.500 reais?') as Comprar).centavos,
      150000,
    );
  });

  test('perguntas', () {
    String r(String t) => (dizer(t) as Responder).titulo;
    expect(r('quanto gastei hoje?'), 'Você gastou R\$ 100,00 hoje');
    expect(
      r('quanto eu gastei com alimentação esse mês'),
      'Alimentacao: R\$ 130,00 em dezembro',
    );
    expect(r('quanto gastei na padaria ontem'), 'Padaria: R\$ 30,00 ontem');
    expect(r('quanto a Ana me deve?'), 'Ana deve R\$ 50,00');
    expect(r('quanto posso gastar hoje?'), startsWith('Hoje dá para gastar'));
    expect(dizer('bom dia'), isNull);
  });

  group('etiqueta', () {
    ({int centavos, int vezes})? ler(List<Lido> l) => lerEtiqueta(l);

    test('o preço é o que está escrito maior', () {
      expect(
        ler([
          (texto: 'TÊNIS CORRIDA', altura: 20),
          (texto: 'DE: R\$ 299,90', altura: 14),
          (texto: 'R\$ 199,90', altura: 60),
          (texto: '10x de R\$ 19,99', altura: 18),
        ]),
        (centavos: 19990, vezes: 1),
      );
    });

    test('centavos pequenos ao lado do número grande', () {
      expect(
        ler([
          (texto: 'R\$', altura: 12),
          (texto: '1.249', altura: 80),
          (texto: ',00', altura: 25),
        ]),
        (centavos: 124900, vezes: 1),
      );
    });

    test('só a parcela: soma todas', () {
      expect(ler([(texto: '10x de 49,90', altura: 40)]), (
        centavos: 49900,
        vezes: 10,
      ));
    });

    test('o quilo e o código de barras não são o preço', () {
      expect(
        ler([
          (texto: 'R\$ 39,80 o kg', altura: 30),
          (texto: '7891000100103', altura: 22),
          (texto: 'R\$ 7,96', altura: 28),
        ]),
        (centavos: 796, vezes: 1),
      );
      expect(ler([(texto: 'PROMOÇÃO', altura: 50)]), isNull);
    });
  });
}

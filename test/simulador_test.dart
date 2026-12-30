// "Livre para gastar hoje" e "E se eu comprar?".

import 'package:controle_gastos/planejamento.dart';
import 'package:controle_gastos/simulador.dart';
import 'package:controle_gastos/transacao.dart';
import 'package:flutter_test/flutter_test.dart';

final hoje = DateTime(2026, 12, 27, 10); // faltam 5 dias, contando hoje
final dez = DateTime(2026, 12), jan = DateTime(2027), fev = DateTime(2027, 2);

Transacao lancar(
  int reais,
  DateTime data, {
  bool entrada = false,
  String? cartao,
  String nome = 'Compra',
}) => Transacao(
  descricao: nome,
  centavos: reais * 100,
  ehEntrada: entrada,
  categoria: 'Outros',
  data: data,
  cartao: cartao,
);

Fixa fixa(int reais, int dia, {bool entrada = false, DateTime? inicio}) => Fixa(
  descricao: entrada ? 'Salário' : 'Aluguel',
  categoria: 'Outros',
  centavos: reais * 100,
  dia: dia,
  ehEntrada: entrada,
  inicio: inicio ?? jan,
);

CartaoDeCredito cartao({int fecha = 20, int vence = 28, int? limite}) =>
    CartaoDeCredito(
      nome: 'Cartão',
      fechamento: fecha,
      vencimento: vence,
      limite: limite == null ? null : limite * 100,
    );

Simulador ver({
  List<Transacao> lista = const [],
  List<Fixa> fixas = const [],
  List<CartaoDeCredito> cartoes = const [],
  List<Meta> metas = const [],
  DateTime? em,
  int? porMes, // o gasto médio, em reais: sem ele o simulador não responde
}) => Simulador(
  Panorama(lista: lista, fixas: fixas, cartoes: cartoes, hoje: em ?? hoje),
  metas,
  porMes == null ? null : porMes * 100,
);

void main() {
  final saldo = lancar(1000, DateTime(2026, 11, 1), entrada: true);

  group('livre para gastar hoje', () {
    test('sem nada por vir, o dinheiro dura até o fim do terceiro mês', () {
      final livre = ver(lista: [saldo]).livre;
      expect(livre.dias, 5 + 31 + 28);
      expect(livre.mes, fev);
      expect(livre.hoje, 100000 ~/ 64);
    });

    test('último dia do mês não libera tudo de uma vez', () {
      final livre = ver(lista: [saldo], em: DateTime(2026, 12, 31)).livre;
      expect(livre.hoje, 100000 ~/ (1 + 31 + 28));
    });

    test('a conta alta de um mês segura o gasto antes dela', () {
      final livre = ver(
        lista: [saldo],
        fixas: [
          fixa(900, 10),
          fixa(3000, 5, entrada: true, inicio: fev),
        ],
      ).livre;
      expect(livre.mes, jan);
      expect(livre.hoje, 10000 ~/ 36);
    });

    test('as linhas da explicação fecham com o total, ao centavo', () {
      final c = cartao();
      final livre = ver(
        lista: [
          saldo,
          lancar(77, DateTime(2026, 12, 5), cartao: c.codigo),
          lancar(33, hoje),
          lancar(40, DateTime(2027, 1, 15)),
        ],
        fixas: [fixa(200, 10), fixa(500, 5, entrada: true)],
        cartoes: [c],
        metas: [Meta(nome: 'Viagem', alvo: 30000, guardado: 5000, prazo: jan)],
      ).livre;
      expect(livre.naConta, 100000); // o gasto de hoje entra só no fim
      expect(livre.gastoHoje, 3300);
      expect(livre.faturas, 7700);
      expect(livre.porDia, livre.total ~/ livre.dias);
      expect(livre.hoje, livre.porDia - 3300 < 0 ? 0 : livre.porDia - 3300);
    });

    test('gastar hoje desconta de hoje, até no cartão que vence depois', () {
      final c = cartao();
      int livre(List<Transacao> mais) =>
          ver(lista: [saldo, ...mais], cartoes: [c]).livre.hoje;
      final antes = livre([]);
      expect(livre([lancar(5, hoje)]), antes - 500);
      expect(livre([lancar(5, hoje, cartao: c.codigo)]), antes - 500);
    });

    test('nunca fica negativo', () {
      expect(ver(lista: [lancar(50, DateTime(2026, 12, 1))]).livre.hoje, 0);
      expect(ver().livre.hoje, 0);
    });
  });

  group('dia a dia', () {
    test('média dos meses completos, sem conta fixa nem parcela', () {
      final f = fixa(900, 5, inicio: DateTime(2026, 10));
      final s = ver(
        fixas: [f],
        lista: [
          lancar(300, DateTime(2026, 10, 3)),
          lancar(100, DateTime(2026, 11, 3)),
          f.em(DateTime(2026, 10)),
          ...parcelar(lancar(600, DateTime(2026, 10, 9)), 3),
          lancar(999, DateTime(2026, 12, 2)), // o mês ainda não acabou
        ],
      );
      expect(s.diaADia, 20000);
    });

    test('sem mês completo, não inventa', () {
      expect(ver(lista: [lancar(10, hoje)]).diaADia, null);
      final acerto = lancar(10, DateTime(2026, 11, 30), nome: nomeDoAcerto);
      expect(ver(lista: [acerto]).diaADia, null);
    });
  });

  group('e se eu comprar', () {
    final renda = [fixa(1000, 5, entrada: true), fixa(900, 10)];

    test('cabe, aperta e não cabe', () {
      final s = ver(lista: [saldo], fixas: renda, porMes: 0);
      expect(s.simular(50000, 1).veredito, Veredito.cabe);
      expect(s.simular(105000, 1).veredito, Veredito.naoCabe);
      expect(s.simular(105000, 1).sobra, -5000);
      final aperta = ver(
        lista: [saldo],
        fixas: [fixa(1000, 5, entrada: true), fixa(1000, 10)],
        porMes: 0,
      );
      final r = aperta.simular(95000, 2);
      expect((r.veredito, r.mes), (Veredito.aperta, jan));
    });

    test('sugere o menor parcelamento e o primeiro mês que cabem', () {
      final s = ver(lista: [saldo], fixas: renda, porMes: 0);
      final r = s.simular(120000, 1);
      expect(r.vezesQueCabem, 3); // em 2x, janeiro ficaria com 1100 - 1200
      expect(r.quandoCabe, fev); // 1000 + 100 + 100
    });

    test('no cartão que já fechou, a primeira parcela cai lá na frente', () {
      final c = cartao(); // fecha 20, vence 28: compra do dia 27 vence em jan
      final s = ver(lista: [saldo], cartoes: [c]);
      expect(s.simular(40000, 2, c).meses.map((m) => m.depois), [
        100000,
        80000,
        60000,
      ]);
    });

    test('doze parcelas atravessam o ano', () {
      final c = cartao();
      final r = ver(lista: [saldo], cartoes: [c]).simular(120000, 12, c);
      expect(r.meses, hasLength(13));
      expect(r.mes, DateTime(2027, 12));
      expect(r.sobra, -20000);
    });

    test('compra no dia do fechamento vai para a próxima fatura', () {
      final c = cartao(fecha: 27, vence: 28);
      expect(ver(cartoes: [c]).prazo(c), 32);
    });

    test('melhor cartão: mais prazo, desde que tenha limite', () {
      final longe = cartao(fecha: 26, vence: 10, limite: 100);
      final perto = cartao(fecha: 30, vence: 5);
      final s = ver(cartoes: [perto, longe]);
      expect(s.melhorCartao(5000), longe);
      expect(s.melhorCartao(20000), perto);
    });

    test('diz quando o buraco já existia, e quanto a meta atrasa', () {
      final meta = Meta(nome: 'Viagem', alvo: 60000, prazo: fev);
      final s = ver(
        lista: [saldo],
        metas: [
          meta,
          Meta(nome: 'X', alvo: 100),
        ],
      );
      // Sobram 400 depois da meta: faltam 100, meio mês do que ela guarda.
      final r = s.simular(50000, 1);
      expect((r.veredito, r.jaFaltava, r.atraso), (Veredito.naoCabe, false, 1));
      final ruim = ver(lista: [lancar(10, hoje)]).simular(100, 1);
      expect(ruim.jaFaltava, true);
      expect(ruim.quandoCabe, null);
    });
  });
}

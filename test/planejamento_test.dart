// Regras de contas fixas, cartões, metas, dívidas e previsão.

import 'package:controle_gastos/planejamento.dart';
import 'package:controle_gastos/transacao.dart';
import 'package:flutter_test/flutter_test.dart';

final hoje = DateTime(2026, 12, 20, 10);
final dez = DateTime(2026, 12), jan = DateTime(2027), fev = DateTime(2027, 2);

Transacao gasto(int centavos, DateTime data, {String? cartao, String? de}) =>
    Transacao(
      descricao: 'Compra',
      centavos: centavos,
      ehEntrada: false,
      categoria: 'Outros',
      data: data,
      cartao: cartao,
      devedor: de,
    );

Fixa fixa(int dia, {bool entrada = false, String? cartao, DateTime? fim}) =>
    Fixa(
      descricao: 'Aluguel',
      categoria: 'Moradia',
      centavos: 90000,
      dia: dia,
      ehEntrada: entrada,
      inicio: dez,
      fim: fim,
      cartao: cartao,
    );

Panorama ver({
  List<Transacao> lista = const [],
  List<Fixa> fixas = const [],
  List<CartaoDeCredito> cartoes = const [],
  DateTime? em,
}) => Panorama(lista: lista, fixas: fixas, cartoes: cartoes, hoje: em ?? hoje);

void main() {
  group('conta fixa', () {
    test('dia 31 vira o último dia dos meses curtos', () {
      expect(fixa(31).vencimento(fev), DateTime(2027, 2, 28));
    });

    test('fica atrasada até ser paga, e aparece no mês seguinte', () {
      final f = fixa(5);
      final aberto = ver(fixas: [f]).compromissos(dez).single;
      expect(aberto.atrasado(hoje), isTrue);
      expect(aberto.situacao(hoje), 'Atrasado há 15 dias');

      final virou = ver(fixas: [f], em: DateTime(2027, 1, 2)).compromissos(jan);
      expect(virou.map((c) => c.mes), [dez, jan]);

      final pago = ver(lista: [f.em(dez)], fixas: [f]).compromissos(dez).single;
      expect(pago.pago, isTrue);
      expect(pago.situacao(hoje), 'Pago em 5/12');
    });

    test('respeita o fim e os meses pulados', () {
      final f = fixa(5, fim: jan).comPulados({dez});
      expect(ver(fixas: [f]).previstos(fev).map((t) => mesDe(t.data)), [jan]);
    });

    test('vai e volta do formato da API sem perder nada', () {
      final f = fixa(5, fim: fev, cartao: 'x').comPulados({jan});
      expect(Fixa.deMapa(f.paraMapa()).paraMapa(), f.paraMapa());
    });
  });

  group('cartão', () {
    final fecha3 = CartaoDeCredito(nome: 'A', fechamento: 3, vencimento: 10);
    final fecha25 = CartaoDeCredito(nome: 'B', fechamento: 25, vencimento: 5);

    test('a compra cai na fatura certa, inclusive na virada do ano', () {
      expect(fecha3.faturaDe(DateTime(2026, 12, 2)), dez);
      expect(fecha3.faturaDe(DateTime(2026, 12, 3)), jan);
      expect(fecha25.faturaDe(DateTime(2026, 12, 24)), jan);
      expect(fecha25.faturaDe(DateTime(2026, 12, 25)), fev);
      expect(fecha25.fechamentoDa(jan), DateTime(2026, 12, 25));
    });

    test('cada parcela cai em uma fatura, mesmo comprando no dia 31', () {
      final cartao = CartaoDeCredito(nome: 'C', fechamento: 30, vencimento: 8);
      final parcelas = parcelar(
        gasto(30000, DateTime(2027, 1, 31), cartao: cartao.codigo),
        3,
      );
      final meses = ver(
        lista: parcelas,
        cartoes: [cartao],
      ).faturas().map((f) => f.mes).toList();
      expect(meses, [for (var i = 3; i < 6; i++) DateTime(2027, i)]);
    });

    test('só sai do saldo quando a fatura é paga', () {
      final lista = [
        gasto(1000, DateTime(2026, 12, 1)),
        gasto(5000, DateTime(2026, 12, 2), cartao: fecha3.codigo),
      ];
      final aberta = ver(lista: lista, cartoes: [fecha3]);
      expect(aberta.saldoHoje, -1000);
      expect(aberta.usado(fecha3), 5000);

      final paga = fecha3.comPagas({dez});
      final depois = ver(lista: lista, cartoes: [paga]);
      expect(depois.saldoHoje, -6000);
      expect(depois.usado(paga), 0);
    });

    test('assinatura no cartão entra na fatura, e não nas contas', () {
      final f = fixa(28, cartao: fecha3.codigo);
      final p = ver(fixas: [f], cartoes: [fecha3]);
      expect(p.compromissos(dez), isEmpty);
      final fatura = p.compromissos(jan).single;
      expect(fatura.titulo, 'Fatura A');
      expect(fatura.centavos, 90000);
    });

    test('cartão apagado não esconde o gasto', () {
      final lista = [
        gasto(700, DateTime(2026, 12, 2), cartao: 'não existe mais'),
      ];
      expect(ver(lista: lista).saldoHoje, -700);
    });
  });

  test('previsão soma mês a mês o que entra, as contas e as faturas', () {
    final cartao = CartaoDeCredito(nome: 'A', fechamento: 3, vencimento: 10);
    final salario = fixa(10, entrada: true); // 900 por mês
    final lista = [
      salario.em(dez),
      ...parcelar(
        gasto(20000, DateTime(2026, 12, 15), cartao: cartao.codigo),
        2,
      ),
      gasto(10000, DateTime(2026, 12, 18)),
    ];
    final p = ver(lista: lista, fixas: [salario], cartoes: [cartao]);
    final meses = p.previsao(3);
    expect(meses.map((m) => m.entradas), [90000, 90000, 90000]);
    expect(meses.map((m) => m.contas), [10000, 0, 0]);
    expect(meses.map((m) => m.cartoes), [0, 10000, 10000]);
    expect(meses.map((m) => m.acumulado), [80000, 160000, 240000]);
    expect(p.saldoHoje, 80000);
  });

  test('dívida some quando a pessoa devolve e volta se desfizer', () {
    final luz = gasto(8000, hoje, de: 'Ana');
    final depois = gasto(9000, DateTime(2027, 1, 5), de: 'Ana');
    expect(dividas([luz, depois], dez).single.total, 8000);
    expect(dividas([luz, depois], jan).single.total, 17000);
    final volta = reembolsar(luz, hoje);
    expect(volta.codigo, isNot(luz.codigo));
    expect(dividas([luz, volta], dez), isEmpty);
    expect(saldo([luz, volta]), 0);
  });

  test('meta diz quanto guardar por mês até o prazo', () {
    final meta = Meta(
      nome: 'Viagem',
      alvo: 200000,
      guardado: 50000,
      prazo: fev,
    );
    expect(meta.porMes(hoje), 50000); // dezembro, janeiro e fevereiro
    expect(meta.com(guardado: 200000).porMes(hoje), isNull);
    expect(meta.com(guardado: -5).guardado, 0);
  });
}

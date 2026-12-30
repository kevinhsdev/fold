// O que o Fold percebe sozinho, e a separação entre a casa e o negócio.

import 'package:controle_gastos/carteira.dart';
import 'package:controle_gastos/descobertas.dart';
import 'package:controle_gastos/planejamento.dart';
import 'package:controle_gastos/simulador.dart';
import 'package:controle_gastos/transacao.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final hoje = DateTime(2026, 12, 27, 10);

Transacao gasto(
  String nome,
  int reais,
  DateTime data, {
  bool entrada = false,
  bool trabalho = false,
  String? cartao,
  String? devedor,
  Detalhes? detalhes,
}) => Transacao(
  descricao: nome,
  centavos: reais * 100,
  ehEntrada: entrada,
  categoria: 'Outros',
  data: data,
  trabalho: trabalho,
  cartao: cartao,
  devedor: devedor,
  detalhes: detalhes,
);

DateTime dia(int d, [int mes = 12]) => DateTime(2026, mes, d, 9);

void main() {
  group('casa e consultório', () {
    final lista = [
      gasto('Consultas', 5000, dia(5), entrada: true, trabalho: true),
      gasto('Aluguel da sala', 1200, dia(6), trabalho: true),
      retirar(200000, dia(10)),
      gasto('Mercado', 300, dia(12)),
    ];

    test('a retirada sai de um lado, entra no outro e some no total', () {
      expect(saldo(verDe(lista, Lado.trabalho)), 180000);
      expect(saldo(verDe(lista, Lado.pessoal)), 170000);
      expect(saldo(verDe(lista, Lado.tudo)), 350000);
      expect(verDe(lista, Lado.tudo), hasLength(3));
    });

    test('vista da casa e guardada de novo, continua sendo a mesma', () {
      final vista = verDe(lista, Lado.pessoal).first;
      expect(vista.ehEntrada, isTrue);
      expect(vista.codigo, lista[2].codigo);
      expect(vista.real.ehEntrada, isFalse);
      expect(vista.real.trabalho, isTrue);
    });

    test('o salário fixo entra na previsão da casa', () {
      final salario = Fixa(
        descricao: 'Retirada',
        categoria: categoriaDaRetirada,
        centavos: 200000,
        dia: 5,
        ehEntrada: false,
        inicio: DateTime(2027),
        trabalho: true,
      );
      expect(verFixasDe([salario], Lado.pessoal).single.ehEntrada, isTrue);
      expect(verFixasDe([salario], Lado.trabalho).single.ehEntrada, isFalse);
      expect(verFixasDe([salario], Lado.tudo), isEmpty);
      expect(Fixa.deMapa(salario.recebida.real.paraMapa()).trabalho, isTrue);
    });

    test('cada lado tem o seu acerto de saldo, e o limite é um só', () async {
      SharedPreferences.setMockInitialValues({});
      final c = Carteira();
      await c.carregar();
      final cartao = CartaoDeCredito(
        nome: 'Cartão',
        fechamento: 1,
        vencimento: 8,
        limite: 100000,
      );
      c
        ..guardarCartao(cartao)
        ..separarTrabalho('Consultório')
        ..guardarTodos([
          gasto('Luvas', 100, hoje, trabalho: true, cartao: cartao.codigo),
          gasto('Pão', 20, hoje, cartao: cartao.codigo),
        ])
        ..acertarSaldo(300000, hoje, Lado.trabalho)
        ..acertarSaldo(50000, hoje, Lado.pessoal);
      expect(c.lado, Lado.pessoal);
      expect(c.panorama(hoje, Lado.trabalho).saldoHoje, 300000);
      expect(c.panorama(hoje, Lado.pessoal).saldoHoje, 50000);
      expect(c.panorama(hoje, Lado.tudo).saldoHoje, 350000);
      expect(c.panorama(hoje, Lado.pessoal).usado(cartao), 12000);
      expect(c.simulador(hoje).livre.naConta, 50000);
      expect(c.podeJuntar, isFalse);
    });

    test('salário próprio: 90% da média, com colchão para o mês fraco', () {
      final negocio = [
        for (final (mes, lucro) in [(9, 4000), (10, 1000), (11, 4000)])
          gasto('Consultas', lucro, dia(3, mes), entrada: true, trabalho: true),
        gasto('Consultas', 9999, dia(3), entrada: true, trabalho: true),
        retirar(100000, dia(20, 11)), // retirar não é custo
      ];
      final s = salarioProprio(negocio, hoje)!;
      expect(s.media, 300000); // dezembro ainda não acabou
      expect(s.sugerido, 270000);
      // set +1300, out −1700: faltariam 400 no fim de outubro.
      expect(s.colchao, 40000);
      expect((s.pior, s.mesPior.month), (100000, 10));
      expect(salarioProprio(negocio.skip(1), hoje), isNull); // só dois meses
    });
  });

  group('compra estranha', () {
    List<Estranha> ver(List<Transacao> l) => acharEstranhas(l, const [], hoje);

    test('a mesma cobrança duas vezes no dia avisa uma vez só', () {
      final dupla = [gasto('Loja', 80, dia(26)), gasto('Loja', 80, dia(26))];
      expect(ver(dupla).single.alarme, Alarme.repetida);
      expect(ver(dupla).single.t.id, dupla.last.id);
      expect(
        ver([gasto('Ônibus', 5, dia(26)), gasto('Ônibus', 5, dia(26))]),
        isEmpty,
      );
      expect(
        acharEstranhas(dupla, const [], hoje, conhecidos: {dupla.last.codigo}),
        isEmpty,
      );
    });

    test('muito acima do que costuma ser naquele lugar', () {
      final antes = [
        for (final (i, v) in [60, 70, 50].indexed)
          gasto('Padaria', v, dia(i + 1)),
      ];
      final e = ver([...antes, gasto('Padaria', 400, dia(25))]).single;
      expect((e.alarme, e.comum), (Alarme.acima, 6000));
      expect(ver([...antes, gasto('Padaria', 90, dia(25))]), isEmpty);
    });

    test('lugar novo com o maior valor de todos, só com histórico', () {
      final antes = [
        for (var i = 1; i <= 20; i++) gasto('Lugar $i x' * 1, 30 + i, dia(i)),
      ];
      // Os nomes viram a mesma chave sem os números; troca por letras.
      final varios = [
        for (final (i, t) in antes.indexed)
          t.com({'descricao': 'Lugar ${String.fromCharCode(97 + i)}'}),
      ];
      final novo = gasto('Desconhecida', 900, dia(26));
      expect(ver([...varios, novo]).single.alarme, Alarme.lugarNovo);
      expect(ver([...varios.take(5), novo]), isEmpty);
    });

    test('o prazo do Pix é de 80 dias', () {
      expect(restaParaContestar(gasto('Pix', 10, dia(27)), hoje), 80);
      expect(restaParaContestar(gasto('Pix', 10, dia(8, 10)), hoje), 0);
    });
  });

  test('calendário da liberdade: quando acaba e quanto sobra', () {
    final sofa = parcelar(gasto('Sofá', 540, dia(10)), 3); // dez, jan, fev
    final curso = Fixa(
      descricao: 'Curso',
      categoria: 'Estudos',
      centavos: 10000,
      dia: 5,
      ehEntrada: false,
      inicio: DateTime(2026, 10),
      fim: DateTime(2027, 1),
    );
    final fins = calendarioDaLiberdade(
      Panorama(lista: sofa, fixas: [curso], cartoes: const [], hoje: hoje),
    );
    expect(
      [for (final f in fins) (f.nome, f.livre, f.porMes, f.faltam)],
      [
        ('Curso', DateTime(2027, 2), 10000, 2),
        ('Sofá', DateTime(2027, 3), 18000, 2), // a de dezembro já foi
      ],
    );
  });

  test('prazos: some quando vence, o mais urgente primeiro', () {
    final l = [
      gasto(
        'Fone',
        200,
        dia(24),
        detalhes: Detalhes(
          devolverAte: DateTime(2026, 12, 31),
          garantiaAte: DateTime(2027, 12, 24),
        ),
      ),
      gasto('Velho', 10, dia(1), detalhes: Detalhes(devolverAte: dia(8))),
    ];
    final p = prazosAbertos(l, hoje);
    expect([for (final x in p) (x.troca, x.dias)], [(true, 4), (false, 362)]);
  });

  test('quem demora: média de dias e o que ainda deve', () {
    final a = gasto('Cinema', 50, dia(1, 10), devedor: 'Ana');
    final b = gasto('Pizza', 40, dia(1, 11), devedor: 'ana');
    final l = [
      a,
      b,
      reembolsar(a, dia(11, 10)), // 10 dias
      reembolsar(b, dia(21, 11)), // 20 dias
      gasto('Show', 90, dia(5), devedor: 'Ana'),
    ];
    expect(historicoDe('Ana', l, hoje), (deve: 9000, dias: 15, vezes: 2));
  });

  test('luz: separa o que é consumo do que é tarifa', () {
    Transacao luz(int reais, int kwh, int mes) => gasto(
      'Conta de luz',
      reais,
      dia(6, mes),
      detalhes: Detalhes(consumo: kwh * 100),
    );
    final contas = contasComConsumo([luz(100, 100, 11), luz(132, 120, 12)]);
    final c = Consumo(contas.single[1], contas.single[0]);
    expect((c.diferenca, c.porUso, c.porPreco), (3200, 2000, 1200));
    expect(c.tarifa, 10);
    expect(unidadeDe('Conta de luz'), 'kWh');
    expect(unidadeDe('Sabesp água'), 'm³');
    expect(unidadeDe('Aluguel'), isNull);
  });

  test('conta do ano: pagar lança o gasto e recomeça', () async {
    SharedPreferences.setMockInitialValues({});
    final c = Carteira();
    await c.carregar();
    final ipva = Meta(
      nome: 'IPVA',
      alvo: 120000,
      guardado: 120000,
      prazo: DateTime(2027),
      anual: true,
    );
    c.guardarMeta(ipva);
    c.pagarAnual(ipva, 125000, 'Transporte', hoje);
    expect(c.lista.single.centavos, 125000);
    expect(c.metas.single.guardado, 0);
    expect(c.metas.single.prazo, DateTime(2028));
    // O IPVA não é gasto do dia a dia: não puxa a média para cima.
    expect(c.simulador(DateTime(2027, 1, 10)).diaADia, null);
    c.guardarTodos([gasto('Pão', 100, DateTime(2026, 12, 2))]);
    expect(c.simulador(DateTime(2027, 1, 10)).diaADia, 10000);
  });

  group('no simulador', () {
    final cartao = CartaoDeCredito(nome: 'C', fechamento: 30, vencimento: 7);
    Simulador ver(List<Transacao> l, [List<Fixa> f = const []]) => Simulador(
      Panorama(lista: l, fixas: f, cartoes: [cartao], hoje: hoje),
      const [],
    );

    test('esperar três dias joga a compra para a outra fatura', () {
      final e = ver([]).espera(cartao)!;
      expect(
        (e.dias, e.dia, e.vence),
        (3, DateTime(2026, 12, 30), DateTime(2027, 2, 7)),
      );
      final longe = CartaoDeCredito(nome: 'L', fechamento: 20, vencimento: 28);
      expect(ver([]).espera(longe), isNull);
    });

    test('sem renda, conta os meses inteiros que o dinheiro paga', () {
      Fixa fixa(int reais, {bool entrada = false}) => Fixa(
        descricao: 'x',
        categoria: 'Outros',
        centavos: reais * 100,
        dia: 5,
        ehEntrada: entrada,
        inicio: DateTime(2027),
      );
      final l = [gasto('Saldo', 3500, DateTime(2026, 12, 1), entrada: true)];
      final s = ver(l, [fixa(1000), fixa(5000, entrada: true)]);
      expect((s.aguenta.meses, s.aguenta.porMes), (3, 100000));
      expect(ver(l).aguenta.meses, Simulador.maximoDeMeses);
    });
  });
}

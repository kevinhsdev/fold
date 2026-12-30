// Etapa 3: um jeito só de somar os gastos do mês e uma previsão que diz
// quando ainda não sabe.

import 'dart:convert';

import 'package:controle_gastos/carteira.dart';
import 'package:controle_gastos/copia.dart';
import 'package:controle_gastos/fala.dart';
import 'package:controle_gastos/graficos.dart';
import 'package:controle_gastos/planejamento.dart';
import 'package:controle_gastos/simulador.dart';
import 'package:controle_gastos/tela_inicio.dart';
import 'package:controle_gastos/transacao.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_test.dart' show abrir, achar, botao, digitar, tocar;

final hoje = DateTime(2026, 12, 29, 10);
final nov = DateTime(2026, 11), dez = DateTime(2026, 12);
final jan = DateTime(2027);

Transacao gasto(
  int reais,
  DateTime data, {
  String nome = 'Compra',
  String categoria = 'Alimentação',
  String? cartao,
  bool entrada = false,
}) => Transacao(
  descricao: nome,
  centavos: reais * 100,
  ehEntrada: entrada,
  categoria: categoria,
  data: data,
  cartao: cartao,
);

// Fecha dia 28 e vence dia 5: a compra de hoje vence em fevereiro.
CartaoDeCredito cartao({int fecha = 28, int vence = 5}) =>
    CartaoDeCredito(nome: 'Nubank', fechamento: fecha, vencimento: vence);

Fixa salario(int reais, {DateTime? inicio}) => Fixa(
  descricao: 'Salário',
  categoria: 'Salário',
  centavos: reais * 100,
  dia: 5,
  ehEntrada: true,
  inicio: inicio ?? jan,
);

Transacao saldoInformado(int reais) =>
    gasto(reais, DateTime(2026, 11, 30, 12), nome: nomeDoAcerto, entrada: true);

Simulador ver({
  List<Transacao> lista = const [],
  List<Fixa> fixas = const [],
  List<CartaoDeCredito> cartoes = const [],
  int? porMes,
}) => Simulador(
  Panorama(lista: lista, fixas: fixas, cartoes: cartoes, hoje: hoje),
  const [],
  porMes,
);

Map<String, Object> guardar({
  List<Transacao> lista = const [],
  List<Cadastro> cartoes = const [],
  List<Cadastro> fixas = const [],
  Map<String, int> limites = const {},
}) => {
  'transacoes': jsonEncode([for (final t in lista) t.paraMapa()]),
  'cartoes': jsonEncode([for (final c in cartoes) c.paraMapa()]),
  'fixas': jsonEncode([for (final f in fixas) f.paraMapa()]),
  'limites': jsonEncode(limites),
};

void main() {
  setUpAll(() async {
    final fonte = FontLoader('Manrope');
    for (final peso in ['Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
      fonte.addFont(rootBundle.load('assets/fonts/Manrope-$peso.ttf'));
    }
    await fonte.load();
  });
  setUp(() => relogio = () => hoje);
  tearDown(() => relogio = DateTime.now);

  group('um jeito só de somar', () {
    final c = cartao();
    final lista = [
      gasto(60, hoje, cartao: c.codigo), // vence em fevereiro
      gasto(100, DateTime(2026, 12, 10), cartao: c.codigo), // janeiro
      gasto(40, DateTime(2026, 11, 10), cartao: c.codigo), // dezembro
      gasto(15, DateTime(2026, 12, 3)),
      saldoInformado(500),
    ];
    final p = Panorama(lista: lista, fixas: [], cartoes: [c], hoje: hoje);

    test('Saiu, categorias, ritmo e limite dão o mesmo número', () {
      for (final (mes, total) in [(dez, 5500), (jan, 10000)]) {
        expect(p.movimento(mes).saiu, total);
        expect(p.porCategoria(mes).single.value, total);
        expect(p.gastoDe('Alimentação', mes), total);
        expect(p.acumulado(mes).last, total);
      }
    });

    test('a compra de cartão de antes do mês entra no dia 1º', () {
      expect(p.acumulado(dez).take(3), [4000, 4000, 5500]);
      expect(p.acumulado(dez), hasLength(29)); // só até hoje
    });

    test('estorno diminui a categoria dele e o total continua batendo', () {
      final com = Panorama(
        lista: [
          ...lista,
          gasto(30, DateTime(2026, 11, 12), cartao: c.codigo, entrada: true),
          gasto(
            10,
            DateTime(2026, 11, 13),
            cartao: c.codigo,
            entrada: true,
            categoria: 'Reembolso',
          ),
        ],
        fixas: [],
        cartoes: [c],
        hoje: hoje,
      );
      expect(com.movimento(dez).saiu, 1500);
      expect(com.gastoDe('Alimentação', dez), 2500);
      expect(com.porCategoria(dez).single.value, 2500);
      expect(com.devolvido(dez), 1000); // a linha que fecha a conta
      expect(com.acumulado(dez).last, 1500);
    });

    test('o "Saldo inicial" negativo não é gasto de ninguém', () {
      final devendo = Panorama(
        lista: [gasto(200, DateTime(2026, 12, 1), nome: nomeDoAcerto)],
        fixas: [],
        cartoes: [],
        hoje: hoje,
      );
      expect(devendo.porCategoria(dez), isEmpty);
      expect(devendo.acumulado(dez).last, 0);
    });

    test('a fala responde com o mesmo total do mês', () {
      final s = Simulador(p, const []);
      final r = entender('quanto gastei esse mês?', s, lista, hoje);
      expect((r as Responder).titulo, 'Você gastou R\$ 55,00 em dezembro');
    });
  });

  group('sem saber quanto a pessoa gasta', () {
    final lista = [saldoInformado(2435)];
    final fixas = [salario(4200)];

    test('compra de R\$ 20.000 não ganha selo verde', () {
      final r = ver(lista: lista, fixas: fixas).simular(200000, 10);
      expect(r.veredito, Veredito.naoSei);
      expect(r.vezesQueCabem, isNull);
    });

    test('o que já não cabe nem sem o dia a dia continua não cabendo', () {
      final r = ver(lista: lista, fixas: fixas).simular(9000000, 1);
      expect(r.veredito, Veredito.naoCabe);
    });

    test('um mês sem nenhum gasto anotado não é um mês de gasto zero', () {
      final f = salario(4200, inicio: nov);
      final s = ver(lista: [...lista, f.em(nov), f.em(dez)], fixas: [f]);
      expect(s.diaADia, isNull);
      expect(s.sabe, isFalse);
    });

    test('mês que ela começou no fim não serve de média', () {
      final s = ver(lista: [...lista, gasto(30, DateTime(2026, 11, 28))]);
      expect(s.diaADia, isNull);
    });

    test('sem saldo, não responde nem com o gasto médio', () {
      final s = ver(fixas: fixas, porMes: 150000);
      expect(s.falta, Falta.saldo);
      expect(s.simular(100, 1).veredito, Veredito.naoSei);
    });
  });

  group('com o gasto médio informado', () {
    final lista = [saldoInformado(2435)];
    final fixas = [salario(4200)];

    test('entra em todas as contas: compra, próximos meses e reserva', () {
      final s = ver(lista: lista, fixas: fixas, porMes: 310000);
      expect(s.sabe, isTrue);
      expect(s.diaADia, 310000);
      // 2435 - 3 dias de dezembro (300) + 4200 - 3100 = 3235
      expect(s.proximos[1].sobra, 323500);
      expect(s.simular(0, 1).meses[1].antes, s.proximos[1].sobra);
      expect(s.aguenta, (meses: 0, porMes: 310000));
      expect(s.simular(200000, 1).veredito, isNot(Veredito.naoSei));
    });

    test('a média de verdade vai tomando o lugar do chute', () {
      final um = [...lista, gasto(900, DateTime(2026, 11, 3))];
      expect(ver(lista: um, porMes: 150000).diaADia, 130000);
      expect(ver(lista: um).diaADia, 90000);
      final tres = [
        for (final m in [9, 10, 11]) gasto(900, DateTime(2026, m, 3)),
      ];
      expect(ver(lista: tres, porMes: 150000).diaADia, 90000);
    });

    test('fica guardado, vai na cópia e tem desfazer', () async {
      SharedPreferences.setMockInitialValues({});
      final a = Carteira();
      await a.carregar();
      a.guardarTodos(lista);
      a.informarGasto(150000);
      expect(a.simulador(hoje).diaADia, 150000);
      await pumpEventQueue();

      final b = Carteira();
      await b.carregar();
      expect(b.gastoPorMes, 150000);

      final copia = lerCopia(utf8.encode(jsonEncode(b.paraCopia(hoje)))).copia!;
      SharedPreferences.setMockInitialValues({});
      final nova = Carteira();
      await nova.carregar();
      final voltar = nova.trazerCopia(copia, trocar: false);
      expect(nova.gastoPorMes, 150000);
      voltar();
      expect(nova.gastoPorMes, isNull);
    });
  });

  group('nas telas', () {
    testWidgets('o Início não inventa: pergunta e depois responde', (t) async {
      await abrir(
        t,
        salvo: guardar(lista: [saldoInformado(2435)], fixas: [salario(4200)]),
      );
      expect(find.text('Livre para gastar hoje'), findsNothing);
      expect(find.text('Ainda não sei quanto está livre'), findsOneWidget);
      await tocar(t, botao('Informar quanto gasto por mês'));
      await digitar(t, '155000');
      await tocar(t, botao('Salvar'));
      expect(find.text('Livre para gastar hoje'), findsOneWidget);
    });

    testWidgets('E se eu comprar: diz o que falta e resolve ali', (t) async {
      await abrir(
        t,
        salvo: guardar(lista: [saldoInformado(2435)], fixas: [salario(4200)]),
      );
      await tocar(t, botao('E se eu comprar? Veja se cabe antes de pagar'));
      await digitar(t, '200000');
      expect(find.text('Ainda não sei dizer'), findsOneWidget);
      expect(find.text('Cabe'), findsNothing);
      await tocar(t, botao('Informar quanto gasto por mês'));
      // A folha do gasto está por cima da outra: vale o teclado dela.
      for (final tecla in '30000'.split('')) {
        await t.tap(botao(tecla).last);
      }
      await t.pump();
      await tocar(t, botao('Salvar'));
      expect(find.text('Ainda não sei dizer'), findsNothing);
      expect(find.text('Cabe'), findsOneWidget);
    });

    testWidgets('Análise: sem histórico não mostra previsão', (t) async {
      await abrir(
        t,
        salvo: guardar(lista: [saldoInformado(2435)], fixas: [salario(4200)]),
      );
      await t.tap(botao('Análise'));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.text('Próximos meses'),
        200,
        scrollable: find.byType(Scrollable).hitTestable().first,
      );
      expect(find.byType(LinhaDosMeses), findsNothing);
      expect(find.textContaining('você chegaria'), findsNothing);
    });

    testWidgets('lançar no cartão diz em qual fatura entrou', (t) async {
      final c = cartao(fecha: 30, vence: 5); // hoje ainda entra em janeiro
      await abrir(
        t,
        salvo: guardar(lista: [saldoInformado(2435)], cartoes: [c]),
      );
      await t.tap(botao('Novo lançamento'));
      await t.pumpAndSettle();
      await digitar(t, '6000');
      await t.enterText(find.byType(EditableText), 'Padaria');
      await tocar(t, botao('Cartão'));
      await tocar(t, botao('Nubank'));
      expect(find.text('Entra na fatura de janeiro'), findsOneWidget);
      await tocar(t, botao('Salvar'));
      expect(find.textContaining('fatura de janeiro'), findsWidgets);
      // Não some: continua à vista, mesmo sem pesar em dezembro.
      await achar(t, find.text('Últimos lançamentos'));
      expect(find.text('Padaria'), findsWidgets);
    });

    testWidgets('Início: Saiu e o gráfico mostram o mesmo total', (t) async {
      final c = cartao();
      await abrir(
        t,
        salvo: guardar(
          lista: [
            gasto(180, DateTime(2026, 12, 20), cartao: c.codigo),
            gasto(15, DateTime(2026, 12, 3)),
            saldoInformado(900),
          ],
          cartoes: [c],
        ),
      );
      await achar(t, find.byType(CartaoRitmo));
      expect(
        find.descendant(
          of: find.byType(CartaoRitmo),
          matching: find.text('R\$ 15,00'),
        ),
        findsOneWidget,
      );
      expect(find.byType(TelaInicio), findsOneWidget);
    });
  });
}

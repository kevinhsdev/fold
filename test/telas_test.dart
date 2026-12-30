// Etapa 4: o que mudou nas telas. A data é fixa, para o teste dizer a mesma
// coisa em qualquer dia.

import 'dart:convert';
import 'package:controle_gastos/assinaturas.dart';
import 'package:controle_gastos/carteira.dart';
import 'package:controle_gastos/componentes.dart';
import 'package:controle_gastos/folha_compras.dart';
import 'package:controle_gastos/planejamento.dart';
import 'package:controle_gastos/tela_analise.dart';
import 'package:controle_gastos/tema.dart';
import 'package:controle_gastos/transacao.dart';
import 'package:controle_gastos/tutorial.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_test.dart'
    show abrir, achar, ajuste, botao, digitar, item, linhaQue, salvos, tocar;

final hoje = DateTime(2026, 6, 15, 12);

Transacao gasto(
  String nome,
  int reais, {
  int meses = 0,
  int dia = 10,
  String categoria = 'Alimentação',
  bool entrada = false,
  String? cartao,
  bool exemplo = false,
}) => Transacao(
  descricao: nome,
  centavos: reais * 100,
  ehEntrada: entrada,
  categoria: categoria,
  data: DateTime(2026, 6 - meses, dia, 12),
  cartao: cartao,
  exemplo: exemplo,
);

Map<String, Object> guardado(
  List<Transacao> lista, {
  List<CartaoDeCredito> cartoes = const [],
}) => {
  'transacoes': jsonEncode([for (final t in lista) t.paraMapa()]),
  'cartoes': jsonEncode([for (final c in cartoes) c.paraMapa()]),
};

double contraste(Color a, Color b) {
  final (x, y) = (a.computeLuminance(), b.computeLuminance());
  return ((x > y ? x : y) + 0.05) / ((x > y ? y : x) + 0.05);
}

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

  test('botão cinza se separa do fundo (M17)', () {
    for (final c in [Cores.claro, Cores.escuro]) {
      expect(contraste(c.contorno, c.superficie), greaterThanOrEqualTo(3));
      expect(contraste(c.contorno, c.fundo), greaterThanOrEqualTo(3));
    }
  });

  test('o nome do Pix perde a parte que se repete', () {
    expect(
      nomeCurto('Transferência enviada pelo Pix - Maria Souza - 123'),
      'Maria Souza',
    );
    expect(nomeCurto('Pão de queijo - lanche'), 'Pão de queijo - lanche');
  });

  test('aluguel e Pix de todo mês não são assinatura', () {
    List<Assinatura> achar(String nome, int reais) => acharAssinaturas(
      [for (var m = 0; m < 5; m++) gasto(nome, reais, meses: m)],
      const [],
      hoje,
    );
    expect(achar('Aluguel', 1200), isEmpty);
    expect(achar('Transferência enviada pelo Pix - Maria Souza', 300), isEmpty);
    expect(achar('Clube do vinho', 90), hasLength(1));
  });

  test('busca sem acento, em qualquer ordem, por nome ou valor', () {
    final lista = [
      gasto('Pão de açúcar', 32),
      gasto('Uber', 15, categoria: 'Transporte', dia: 12),
    ];
    expect(buscar(lista, 'acucar pao').single.descricao, 'Pão de açúcar');
    expect(buscar(lista, 'transp').single.descricao, 'Uber');
    expect(buscar(lista, '32,00').single.descricao, 'Pão de açúcar');
    expect(buscar(lista, '  '), isEmpty);
    expect(buscar(lista, 'cinema'), isEmpty);
  });

  test('saldo zero também é resposta, e sobrevive a fechar o app', () async {
    SharedPreferences.setMockInitialValues({'apresentado': true});
    final c = Carteira();
    await c.carregar();
    expect(c.saldosInformados, isEmpty);
    c.acertarSaldo(0, hoje, Lado.pessoal);
    expect(c.saldosInformados, contains(Lado.pessoal));
    await Future<void>.delayed(Duration.zero);
    final outra = Carteira();
    await outra.carregar();
    expect(outra.saldosInformados, contains(Lado.pessoal));
  });

  test('o costume é a média dos meses completos', () async {
    SharedPreferences.setMockInitialValues({
      'apresentado': true,
      ...guardado([
        gasto('Mercado', 900), // este mês não entra: ainda não acabou
        gasto('Mercado', 300, meses: 1),
        gasto('Mercado', 100, meses: 2),
      ]),
    });
    final c = Carteira();
    await c.carregar();
    final panorama = c.panorama(hoje);
    expect(panorama.costume('Alimentação'), 20000);
    expect(panorama.costume('Lazer'), 0);
  });

  testWidgets('tocar na categoria mostra as compras dela', (t) async {
    await abrir(
      t,
      salvo: guardado([
        gasto('Padaria', 20),
        gasto('Uber', 15, categoria: 'Transporte'),
      ]),
    );
    await tocar(t, botao('Análise'));
    await tocar(t, linhaQue('Alimentação:'));
    expect(find.byType(FolhaCompras), findsOneWidget);
    expect(linhaQue('Padaria,'), findsWidgets);
    expect(
      find.descendant(
        of: find.byType(FolhaCompras),
        matching: linhaQue('Uber,'),
      ),
      findsNothing,
    );
    await tocar(
      t,
      find.descendant(
        of: find.byType(FolhaCompras),
        matching: linhaQue('Padaria,'),
      ),
    );
    expect(botao('Apagar lançamento'), findsOneWidget);
  });

  testWidgets('buscar no Início acha um gasto antigo', (t) async {
    await abrir(
      t,
      salvo: guardado([
        for (var i = 0; i < 5; i++) gasto('Mercado $i', 10 + i),
        gasto('Sapato', 180, meses: 3),
      ]),
    );
    await tocar(t, botao('Buscar lançamento'));
    await t.enterText(find.byType(EditableText), 'sapat');
    await t.pumpAndSettle();
    await tocar(t, linhaQue('Sapato,'));
    expect(botao('Apagar lançamento'), findsOneWidget);
  });

  testWidgets('o costume aparece ao criar um limite', (t) async {
    await abrir(
      t,
      salvo: guardado([
        gasto('Mercado', 300, meses: 1),
        gasto('Mercado', 100, meses: 2),
      ]),
    );
    await tocar(t, botao('Análise'));
    await t.scrollUntilVisible(
      botao('Novo limite'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(TelaAnalise),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tocar(t, botao('Novo limite'));
    expect(find.text(r'Você costuma gastar R$ 200,00 por mês'), findsOneWidget);
  });

  testWidgets('"Isto é seu?" no singular e no plural', (t) async {
    // O cartão nasceu dos exemplos, mas tem uma compra de verdade nele.
    SharedPreferences.setMockInitialValues({});
    final base = Carteira()..adicionarExemplos(hoje);
    await t.idle(); // ela acaba de salvar antes de o app abrir
    final cartao = base.cartoes.single;
    final luz = base.fixas.firstWhere((f) => f.descricao == 'Conta de luz');
    for (final (outro, manter) in [
      (gasto('Pão', 5), 'É meu, manter'),
      (luz.em(mesDe(hoje)).com({'centavos': 18790}), 'São meus, manter'),
    ]) {
      await abrir(
        t,
        salvo: guardado(
          [gasto('Tênis', 200, cartao: cartao.codigo), outro],
          cartoes: [cartao],
        ),
      );
      await achar(t, botao(manter));
      expect(botao(manter), findsOneWidget);
      await tocar(t, botao(manter));
      expect(botao(manter), findsNothing);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('fatura vencida aparece no Início e em Cartões', (t) async {
    final cartao = CartaoDeCredito(
      nome: 'Roxinho',
      fechamento: 1,
      vencimento: 10,
      cor: 0,
    );
    await abrir(
      t,
      salvo: guardado(
        [gasto('Tênis', 200, meses: 1, dia: 20, cartao: cartao.codigo)],
        cartoes: [cartao],
      ),
    );
    await achar(t, find.text('Fatura venceu em 10/6'));
    expect(find.text('Fatura venceu em 10/6'), findsOneWidget);
    await tocar(t, find.text('Fatura venceu em 10/6'));
    expect(find.text('Venceu em 10 de jun'), findsOneWidget);
    await tocar(t, linhaQue('Paguei'));
    expect(find.text('Venceu em 10 de jun'), findsNothing);
  });

  testWidgets('o primeiro acesso retoma onde parou, com o nome', (t) async {
    await abrir(t, salvo: {'apresentado': false});
    await tocar(t, botao('Começar'));
    await t.enterText(find.byType(EditableText), 'Rosa');
    await tocar(t, botao('Continuar'));
    expect(find.textContaining('Rosa, você também'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    final salvo = {for (final k in prefs.getKeys()) k: prefs.get(k)!};
    await t.pumpWidget(const SizedBox());
    await abrir(t, salvo: salvo);
    expect(find.textContaining('Rosa, você também'), findsOneWidget);
    await tocar(t, botao('Voltar'));
    expect(find.text('Rosa'), findsWidgets);
  });

  testWidgets('a renda no primeiro acesso é só valor, nome e dia', (t) async {
    await abrir(t, salvo: {'apresentado': false, 'etapaDoInicio': 6});
    await tocar(t, botao('Informar a renda'));
    expect(find.text('Quanto entra por mês'), findsOneWidget);
    expect(botao('Entrada'), findsNothing);
    expect(botao('Mais opções'), findsNothing);
    expect(botao('Criar categoria'), findsNothing);
    await digitar(t, '200000');
    await tocar(t, linhaQue('Cai todo dia'));
    await tocar(t, botao('5'));
    await tocar(t, botao('Salvar'));
    expect(find.textContaining('dia 5'), findsOneWidget);
  });

  testWidgets('quem já usava não vê dica; quem começa vê uma vez só', (
    t,
  ) async {
    await abrir(t);
    await tocar(t, botao('Contas'));
    expect(botao('Entendi'), findsNothing);
    await t.pumpWidget(const SizedBox());

    await abrir(
      t,
      salvo: {
        'dicas': ['1', '2', '3', '4'],
      },
    );
    await tocar(t, botao('Contas'));
    expect(find.text('O que vence no mês'), findsOneWidget);
    await tocar(t, botao('Entendi'));
    expect(find.text('O que vence no mês'), findsNothing);
    expect((await SharedPreferences.getInstance()).getStringList('dicas'), [
      '1',
      '3',
      '4',
    ]);
  });

  testWidgets('Voltar no tutorial refaz o passo', (t) async {
    await abrir(t);
    await ajuste(t, 'Como usar o Fold');
    expect(find.text('Olhe aqui primeiro'), findsOneWidget);
    expect(botao('Voltar'), findsNothing);
    await tocar(t, botao('Próximo'));
    await tocar(t, botao('Voltar'));
    expect(find.text('Olhe aqui primeiro'), findsOneWidget);
    await tocar(t, botao('Próximo'));
    await tocar(t, botao('Novo lançamento'));
    expect(find.text('Digite o valor'), findsOneWidget);
    await tocar(t, botao('Voltar'));
    expect(find.text('Anote um gasto'), findsOneWidget);
    expect(find.byType(Tutorial), findsOneWidget);
    expect(botao('Salvar'), findsNothing);
  });

  testWidgets('com letra grande, o tutorial mostra o botão sem rolar', (
    t,
  ) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await abrir(t, tela: const Size(360, 640));
    await ajuste(t, 'Como usar o Fold');
    expect(t.getRect(botao('Próximo')).bottom, lessThanOrEqualTo(640 - 12));
    expect(botao('Próximo').hitTestable(), findsOneWidget);
  });

  testWidgets('o leitor de tela separa o botão do texto ao lado', (t) async {
    final leitor = t.ensureSemantics();
    await abrir(t, salvo: {'nomeDaPessoa': 'Rosa', 'apresentado': true});
    expect(find.semantics.byLabel('Ajustes'), findsOne);
    leitor.dispose();
  });

  testWidgets('salvar fica à vista em tela baixa com letra grande', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await abrir(t, tela: const Size(360, 640));
    await t.tap(botao('Novo lançamento'));
    await t.pumpAndSettle();
    final salvar = t.getRect(botao('Salvar'));
    expect(salvar.bottom, lessThanOrEqualTo(640));
    expect(t.takeException(), isNull);
  });

  testWidgets('"Mais" guarda o que quase ninguém usa', (t) async {
    await abrir(t);
    await t.tap(botao('Novo lançamento'));
    await t.pumpAndSettle();
    await digitar(t, '20000');
    expect(botao('Troca e garantia'), findsNothing);
    await tocar(t, botao('Mais opções'));
    expect(botao('Troca e garantia'), findsOneWidget);
    expect(botao('Mais opções'), findsNothing);
  });

  testWidgets('o Pix escolhido no simulador não é perguntado de novo', (
    t,
  ) async {
    await abrir(t);
    await tocar(t, botao('Ver com exemplos'));
    final antes = (await salvos()).length;
    await tocar(t, botao('E se eu comprar? Veja se cabe antes de pagar'));
    await digitar(t, '3000');
    await tocar(t, linhaQue('Pagamento:'));
    await tocar(t, botao('Dinheiro, Pix ou débito'));
    await tocar(t, botao('Comprei'));
    expect(botao('Pagamento: Dinheiro, Pix ou débito'), findsOneWidget);
    await tocar(t, botao('Salvar'));
    expect(await salvos(), hasLength(antes + 1));
  });

  testWidgets('PDF tem mensagem própria', (t) async {
    await abrir(t, arquivo: utf8.encode('%PDF-1.7 qualquer coisa'));
    await ajuste(t, 'Importar extrato ou planilha');
    await tocar(t, botao('Escolher arquivo'));
    expect(find.textContaining('Isso é um PDF'), findsOneWidget);
  });

  testWidgets('Falar não perde a primeira letra', (t) async {
    // No computador o campo já abre pronto; no celular, quem abre é a voz.
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    await abrir(t, salvo: guardado([gasto('Pão', 5)]));
    await tocar(t, botao('Falar'));
    final campo = t.state<EditableTextState>(find.byType(EditableText));
    expect(campo.widget.focusNode.hasFocus, isTrue);
    t.testTextInput.enterText('Gastei 60 na padaria');
    await t.pumpAndSettle();
    await tocar(t, find.byTooltip('Enviar'));
    expect(find.textContaining('Padaria'), findsWidgets);
    expect(find.textContaining('Astei'), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a categoria nova nasce com cor que ninguém usa', (t) async {
    await abrir(t);
    await t.tap(botao('Novo lançamento'));
    await t.pumpAndSettle();
    await tocar(t, botao('Criar categoria'));
    await t.enterText(find.byType(EditableText).last, 'Cachorro');
    await tocar(t, botao('Criar categoria').last);
    await tocar(t, botao('Criar categoria'));
    // Pets já é a cor do Cachorro: a próxima sugerida é outra.
    final marcado = find.byWidgetPredicate(
      (w) => w is Toque && w.rotulo.startsWith('Ícone') && (w.marcado ?? false),
    );
    expect(t.widget<Toque>(marcado).rotulo, isNot('Ícone pets'));
    expect(botao('Ícone música'), findsOneWidget);
    expect(item('Cachorro'), findsNothing);
  });
}

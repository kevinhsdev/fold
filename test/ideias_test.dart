// As ideias da versão 3.1 pela tela: consultório, fala, alarmes e prazos.

import 'package:controle_gastos/transacao.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'dart:convert';
import 'app_test.dart'
    show
        abrir,
        achar,
        botao,
        digitar,
        item,
        lancar,
        rolarAte,
        salvos,
        semCartao,
        tocar;

final hoje = DateTime.now();
Transacao gasto(
  String nome,
  int reais, {
  int dias = 0,
  bool entrada = false,
  bool trabalho = false,
}) => Transacao(
  descricao: nome,
  centavos: reais * 100,
  ehEntrada: entrada,
  categoria: entrada ? 'Outros' : 'Lazer',
  data: DateTime(hoje.year, hoje.month, hoje.day - dias, 0, 1),
  trabalho: trabalho,
);

Map<String, Object> salvo(List<Transacao> l) => {
  'transacoes': jsonEncode([for (final t in l) t.paraMapa()]),
};

void main() {
  setUpAll(() async {
    final fonte = FontLoader('Manrope');
    for (final peso in ['Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
      fonte.addFont(rootBundle.load('assets/fonts/Manrope-$peso.ttf'));
    }
    await fonte.load();
  });

  testWidgets('em "Tudo", o saldo avisa que soma o negócio', (t) async {
    await abrir(
      t,
      salvo: {
        ...salvo([gasto('Salário', 1000, entrada: true)]),
        'saldosDitos': ['pessoal'],
      },
    );
    expect(find.textContaining('Saldo total'), findsOneWidget);
    await tocar(t, botao('Contas'));
    await rolarAte(t, find.text('Casa e negócio'));
    await tocar(t, find.text('Casa e negócio'));
    await t.enterText(find.byType(EditableText), 'Consultório');
    await tocar(t, botao('Separar'));
    await tocar(t, botao('Início'));
    expect(find.textContaining('Saldo total'), findsOneWidget);
    await tocar(t, botao('Tudo'));
    expect(find.textContaining('Saldo com Consultório'), findsOneWidget);
  });

  testWidgets('separa o consultório, lança nele e retira', (t) async {
    await abrir(t, salvo: salvo([gasto('Salário', 1000, entrada: true)]));
    await tocar(t, botao('Contas'));
    final entrada = find.text('Casa e negócio');
    await rolarAte(t, entrada);
    await t.tap(entrada);
    await t.pumpAndSettle();
    await t.enterText(find.byType(EditableText), 'Consultório');
    await tocar(t, botao('Separar'));
    await tocar(t, botao('Início'));
    await tocar(t, botao('Consultório'));
    expect(find.text('Saldo de Consultório'), findsOneWidget);

    await lancar(t, '50000', 'Luvas');
    await tocar(t, botao('Retirar'));
    await digitar(t, '20000');
    await tocar(t, botao('Salvar'));
    expect((await salvos()).where((x) => x['trabalho'] == true), hasLength(2));

    // O gasto do consultório não aparece em casa; a retirada vira renda.
    final topo = find.byType(Scrollable).first;
    t.state<ScrollableState>(topo).position.jumpTo(0);
    await t.pumpAndSettle();
    await tocar(t, botao('Pessoal'));
    expect(
      find.text('Saldo total  R\$ 1.200,00'),
      findsOneWidget,
      reason: '1.000 do salário mais 200 da retirada',
    );
    await achar(t, item('Retirada'));
    expect(item('Luvas'), findsNothing);
  });

  testWidgets('falar: anota direto, desfaz e responde', (t) async {
    await abrir(t, salvo: salvo([gasto('Salário', 900, entrada: true)]));
    Future<void> dizer(String texto) async {
      await tocar(t, botao('Falar'));
      await t.enterText(find.byType(EditableText), texto);
      await t.testTextInput.receiveAction(TextInputAction.send);
      await t.pumpAndSettle();
    }

    await dizer('gastei trinta na padaria');
    expect(find.text('Padaria: R\$ 30,00'), findsOneWidget);
    expect(await salvos(), hasLength(2));
    await t.tap(find.text('Desfazer'));
    await t.pumpAndSettle();
    expect(await salvos(), hasLength(1));

    await dizer('quanto gastei esse mês?');
    expect(find.textContaining('Você gastou R\$ 0,00'), findsOneWidget);
    await t.tap(botao('Fechar'));
    await t.pumpAndSettle();

    await dizer('posso comprar um tênis de 200 em 3x?');
    expect(find.text('E se eu comprar?'), findsWidgets);
    expect(botao('Parcelas: 3x'), findsOneWidget);
  });

  testWidgets('cobrança repetida: avisa, e "foram duas" cala', (t) async {
    await abrir(
      t,
      salvo: salvo([
        gasto('Renda', 900, entrada: true),
        gasto('Loja', 80),
        gasto('Loja', 80),
      ]),
    );
    await tocar(t, find.text('Cobrança repetida?'));
    expect(find.text('Você reconhece?'), findsOneWidget);
    await tocar(t, botao('Foram duas mesmo'));
    expect(find.text('Cobrança repetida?'), findsNothing);
  });

  testWidgets('golpe: do lançamento ao prazo no Início', (t) async {
    await abrir(
      t,
      salvo: salvo([
        gasto('Renda', 900, entrada: true),
        gasto('Pix estranho', 300, dias: 5),
      ]),
    );
    if (DateTime(hoje.year, hoje.month, hoje.day - 5).month != hoje.month) {
      await tocar(t, botao('Mês anterior'));
    }
    await tocar(t, item('Pix estranho'));
    await tocar(t, botao('Mais opções'));
    await tocar(t, botao('Não reconheço'));
    expect(find.text('Faltam 75 dias para contestar'), findsOneWidget);
    await tocar(t, botao('Acompanhar o prazo'));
    final topo = find.byType(Scrollable).first;
    t.state<ScrollableState>(topo).position.jumpTo(0);
    await t.pumpAndSettle();
    expect(find.text('Faltam 75 dias para contestar'), findsOneWidget);
  });

  testWidgets('compra pela internet e conta do ano', (t) async {
    await abrir(t, salvo: salvo([gasto('Renda', 900, entrada: true)]));
    await t.tap(botao('Novo lançamento'));
    await t.pumpAndSettle();
    await digitar(t, '20000');
    await tocar(t, botao('Mais opções'));
    await tocar(t, botao('Troca e garantia'));
    await tocar(t, botao('Comprei pela internet'));
    await tocar(t, botao('1 ano'));
    await semCartao(t);
    await tocar(t, botao('Salvar'));
    final detalhes = (await salvos()).first['detalhes'] as Map;
    expect(
      detalhes['devolverAte'],
      diaIso(DateTime(hoje.year, hoje.month, hoje.day + 7)),
    );
    expect(detalhes['garantiaAte'], isNotNull);

    await tocar(t, botao('Contas'));
    await rolarAte(t, find.text('Uma vez por ano'));
    await tocar(t, find.text('Uma vez por ano'));
    final ipva = botao('IPVA');
    await rolarAte(t, ipva);
    await t.tap(ipva);
    await t.pumpAndSettle();
    await digitar(t, '120000');
    await tocar(t, botao('Salvar'));
    expect(item('IPVA'), findsOneWidget);
    await rolarAte(t, find.text('Trocas e garantias'));
    // Não se mistura com as metas.
    await tocar(t, botao('Metas'));
    expect(find.text('IPVA'), findsNothing);
  });

  testWidgets('luz: anota o consumo e explica a diferença', (t) async {
    await abrir(t);
    await tocar(t, botao('Ver com exemplos'));
    await tocar(t, botao('Contas'));
    await rolarAte(t, find.text('Luz e água'));
    await tocar(t, find.text('Luz e água'));
    await rolarAte(t, find.textContaining('kWh'));
    await t.tap(find.textContaining('kWh').first);
    await t.pumpAndSettle();
    expect(find.text('Consumo'), findsWidgets);
    expect(find.text('Preço'), findsWidgets);
  });

  for (final tela in const [Size(352, 339), Size(320, 640)]) {
    testWidgets('cabe em ${tela.width.toInt()}x${tela.height.toInt()}', (
      t,
    ) async {
      await abrir(
        t,
        salvo: {
          ...salvo([
            gasto('Renda', 12345, entrada: true),
            gasto('Consulta', 300, entrada: true, trabalho: true),
          ]),
          'lado': 'pessoal',
        },
        tela: tela,
      );
      await tocar(t, botao('Falar'));
      await t.tap(botao('Fechar'));
      await t.pumpAndSettle();
      if (tela.height < 480) {
        expect(find.byType(EditableText), findsNothing);
        await tocar(t, botao('Posso?'));
        return;
      }
      await tocar(t, botao('Negócio')); // sem nome escolhido
      await tocar(t, find.text('Salário próprio'));
      await t.tap(botao('Fechar'));
      await t.pumpAndSettle();
      for (final aba in ['Análise', 'Contas']) {
        await tocar(t, botao(aba));
      }
      await rolarAte(t, find.text('Casa e negócio'));
      expect(t.takeException(), isNull);
    });
  }
}

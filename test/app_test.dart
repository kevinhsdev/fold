// Usa o app como uma pessoa usaria: abre, lança, edita, apaga e desfaz.

import 'dart:convert';
import 'dart:io';
import 'package:controle_gastos/casca.dart';
import 'package:controle_gastos/componentes.dart';
import 'package:controle_gastos/main.dart';
import 'package:controle_gastos/tela_analise.dart';
import 'package:controle_gastos/pilha_de_cartoes.dart';
import 'package:controle_gastos/tela_contas.dart';
import 'package:controle_gastos/tela_inicio.dart';
import 'package:controle_gastos/transacao.dart' show relogio;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Finder botao(String rotulo) =>
    find.byWidgetPredicate((w) => w is Toque && w.rotulo == rotulo);
Finder item(String nome) =>
    find.byWidgetPredicate((w) => w is Toque && w.rotulo.startsWith('$nome,'));

Finder valorDe(String nome, String valor) =>
    find.descendant(of: item(nome), matching: find.text(valor));

Future<void> abrir(
  WidgetTester t, {
  Map<String, Object> salvo = const {},
  Size tela = const Size(390, 844),
  http.Client? cliente,
  String? extrato,
  List<int>? arquivo,
  bool mandaEmail = true,
}) async {
  t.view.physicalSize = tela;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  // Um aparelho que responde, mas sem cofre: a chave fica nas preferências.
  final canais = t.binding.defaultBinaryMessenger;
  if (canais.checkMockMessageHandler('fold/aparelho', null)) {
    canais.setMockMethodCallHandler(
      const MethodChannel('fold/aparelho'),
      (_) async => null,
    );
  }
  SharedPreferences.setMockInitialValues({'apresentado': true, ...salvo});
  await t.pumpWidget(
    MeuApp(
      api: cliente == null ? '' : 'http://teste',
      cliente: cliente,
      mandaEmail: mandaEmail,
      escolherArquivo: () async => arquivo ?? utf8.encode(extrato!),
    ),
  );
  await t.pumpAndSettle();
}

// O Início é comprido e só monta o que está perto da vista: rola até achar.
Future<void> achar(WidgetTester t, Finder alvo) async {
  final lista = find.descendant(
    of: find.byType(TelaInicio),
    matching: find.byType(Scrollable),
  );
  if (alvo.evaluate().isNotEmpty || lista.evaluate().isEmpty) return;
  final posicao = t.state<ScrollableState>(lista.first).position;
  for (var y = 0.0; alvo.evaluate().isEmpty; y += 300) {
    if (y > posicao.maxScrollExtent + 300) break;
    posicao.jumpTo(y.clamp(0, posicao.maxScrollExtent));
    await t.pumpAndSettle();
  }
}

Future<void> tocar(WidgetTester t, Finder alvo) async {
  await achar(t, alvo);
  await t.ensureVisible(alvo);
  await t.pumpAndSettle();
  await t.tap(alvo);
  await t.pumpAndSettle();
}

// A lista só monta o que está perto da vista: rola até achar.
Future<void> rolarAte(WidgetTester t, Finder alvo, {double passo = 300}) async {
  await t.scrollUntilVisible(
    alvo,
    passo,
    scrollable: find
        .descendant(
          of: find.byType(TelaContas),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await t.pumpAndSettle();
}

// Conta, importar, cópia e ajuda moram dentro de Ajustes.
Future<void> ajuste(WidgetTester t, String rotulo) async {
  await tocar(t, botao('Ajustes'));
  await tocar(t, botao(rotulo));
}

Finder linhaQue(String comeco) =>
    find.byWidgetPredicate((w) => w is Toque && w.rotulo.startsWith(comeco));

// "Contas fixas" abre ali mesmo, e o botão de criar está dentro.
Future<void> novaFixa(WidgetTester t) async {
  await rolarAte(t, linhaQue('Contas fixas'));
  if (botao('Nova conta fixa').evaluate().isEmpty) {
    await tocar(t, linhaQue('Contas fixas'));
  }
  await tocar(t, botao('Nova conta fixa'));
}

Future<void> digitar(WidgetTester t, String teclas) async {
  for (final tecla in teclas.split('')) {
    await t.ensureVisible(botao(tecla)); // em tela baixa o teclado rola
    await t.tap(botao(tecla));
    await t.pump();
  }
}

Future<void> semCartao(WidgetTester t) async {
  await tocar(t, botao('Cartão'));
  await tocar(t, botao('Dinheiro, Pix ou débito'));
}

Future<void> lancar(WidgetTester t, String teclas, String nome) async {
  await t.tap(botao('Novo lançamento'));
  await t.pumpAndSettle();
  for (final tecla in teclas.split('')) {
    await t.tap(botao(tecla));
    await t.pump();
  }
  await t.enterText(find.byType(EditableText), nome);
  await semCartao(t);
  await tocar(t, botao('Salvar'));
  await achar(t, item(nome));
}

Future<List> salvos() async =>
    jsonDecode((await SharedPreferences.getInstance()).getString('transacoes')!)
        as List;

void main() {
  // Sem isto os testes medem o texto com uma fonte falsa, bem mais larga.
  setUpAll(() async {
    final fonte = FontLoader('Manrope');
    for (final peso in ['Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
      fonte.addFont(rootBundle.load('assets/fonts/Manrope-$peso.ttf'));
    }
    await fonte.load();
  });

  testWidgets('abre vazio e convida a lançar', (t) async {
    await abrir(t);
    expect(find.text('Para onde vai o seu dinheiro?'), findsOneWidget);
  });

  testWidgets('150000 vira R\$ 1.500,00, na tela e no aparelho', (t) async {
    await abrir(t);
    await lancar(t, '150000', 'Aluguel');
    expect(valorDe('Aluguel', '− R\$ 1.500,00'), findsOneWidget);
    expect((await salvos()).single['centavos'], 150000);
  });

  testWidgets('teclado do computador digita o valor, mas não na descrição', (
    t,
  ) async {
    await abrir(t);
    await t.tap(botao('Novo lançamento'));
    await t.pumpAndSettle();
    for (final tecla in [
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit7,
      LogicalKeyboardKey.backspace,
    ]) {
      await t.sendKeyEvent(tecla);
    }
    await t.pump();
    expect(find.textContaining('0,42', findRichText: true), findsOneWidget);
    await t.tap(find.byType(EditableText));
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.digit9);
    await t.pump();
    expect(find.textContaining('0,42', findRichText: true), findsOneWidget);
  });

  testWidgets('não salva sem valor e avisa', (t) async {
    await abrir(t);
    await t.tap(botao('Novo lançamento'));
    await t.pumpAndSettle();
    await tocar(t, botao('Salvar'));
    expect(find.text('Digite um valor para salvar'), findsOneWidget);
  });

  testWidgets(
    'sem descrição, usa o nome da categoria; entrada troca as categorias',
    (t) async {
      await abrir(t);
      await t.tap(botao('Novo lançamento'));
      await t.pumpAndSettle();
      await t.tap(botao('5'));
      await t.tap(botao('Entrada'));
      await t.pumpAndSettle();
      expect(botao('Alimentação'), findsNothing);
      // Sem dizer onde entrou, não salva: pergunta.
      await tocar(t, botao('Salvar'));
      expect(find.text('Escolha uma opção para salvar'), findsOneWidget);
      await tocar(t, botao('Dinheiro ou Pix'));
      await tocar(t, botao('Salvar'));
      expect((await salvos()).single, containsPair('descricao', 'Outros'));
    },
  );

  testWidgets('editar muda o mesmo lançamento', (t) async {
    await abrir(t);
    await lancar(t, '1000', 'Pão');
    await tocar(t, item('Pão'));
    await t.tap(botao('0'));
    await tocar(t, botao('Salvar'));
    expect(valorDe('Pão', '− R\$ 100,00'), findsOneWidget);
    expect(await salvos(), hasLength(1));
  });

  testWidgets('escolher outra data leva para o mês dela', (t) async {
    await abrir(t);
    await t.tap(botao('Novo lançamento'));
    await t.pumpAndSettle();
    await t.tap(botao('7'));
    await t.tap(
      find.byWidgetPredicate((w) => w is Toque && w.rotulo.startsWith('Data')),
    );
    await t.pumpAndSettle();
    await t.tap(botao('Mês anterior').last);
    await t.pumpAndSettle();
    await t.tap(
      find.byWidgetPredicate((w) => w is Toque && w.rotulo.startsWith('3 de ')),
    );
    await t.pumpAndSettle();
    await semCartao(t);
    await tocar(t, botao('Salvar'));
    final agora = DateTime.now();
    final data = DateTime.parse((await salvos()).single['data'] as String);
    expect(
      DateTime(data.year, data.month, data.day),
      DateTime(agora.year, agora.month - 1, 3),
    );
    await achar(t, item('Outros'));
    expect(
      valorDe('Outros', '− R\$ 0,07'),
      findsOneWidget,
    ); // a tela foi para esse mês
  });

  testWidgets('apagar dois seguidos e desfazer devolve os dois', (t) async {
    await abrir(t);
    for (final nome in ['A', 'B', 'C']) {
      await lancar(t, '100', nome);
    }
    for (final nome in ['A', 'B']) {
      await t.ensureVisible(item(nome));
      await t.pumpAndSettle();
      await t.drag(item(nome), const Offset(-380, 0));
      await t.pump(const Duration(milliseconds: 400));
      await t.pump(const Duration(milliseconds: 400));
      await t.pump(const Duration(milliseconds: 400));
    }
    expect(find.text('2 lançamentos apagados'), findsOneWidget);
    expect(await salvos(), hasLength(1));
    await t.tap(find.text('Desfazer'));
    await t.pumpAndSettle();
    expect(await salvos(), hasLength(3));
    for (final nome in ['A', 'B', 'C']) {
      expect(item(nome), findsOneWidget);
    }
  });

  testWidgets('dados ilegíveis não travam o app nem se perdem', (t) async {
    await abrir(t, salvo: {'transacoes': '{quebrado'});
    expect(find.text('Para onde vai o seu dinheiro?'), findsOneWidget);
    final guardados = (await SharedPreferences.getInstance()).getStringList(
      'ilegiveis',
    )!;
    expect(guardados.single, contains('{quebrado'));
    await achar(t, find.text('Parte dos seus dados não abriu'));
    expect(find.text('Parte dos seus dados não abriu'), findsOneWidget);
  });

  // Em várias telas, com exemplos, sem nenhum texto estourando.
  for (final tela in const [Size(320, 568), Size(390, 844), Size(1280, 800)]) {
    testWidgets(
      'exemplos, análise e folha cabem em ${tela.width.toInt()}x${tela.height.toInt()}',
      (t) async {
        await abrir(t, tela: tela);
        await tocar(t, botao('Ver com exemplos'));
        expect(find.text('Você está vendo exemplos'), findsOneWidget);
        await tocar(t, botao('Análise'));
        await t.scrollUntilVisible(
          find.text('Últimos seis meses'),
          300,
          scrollable: find
              .descendant(
                of: find.byType(TelaAnalise),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await t.tap(botao('Novo lançamento'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await tocar(t, botao('Fechar'));
        if (tela.width < 960) await tocar(t, botao('Início'));
        await tocar(t, botao('Limpar exemplos'));
        expect(await salvos(), isEmpty);
      },
    );
  }

  testWidgets('editar já mostra a categoria escolhida, mesmo a última', (
    t,
  ) async {
    await abrir(t);
    await lancar(t, '1000', 'Vela');
    await tocar(t, item('Vela'));
    await tocar(t, botao('Outros'));
    await tocar(t, botao('Salvar'));
    await tocar(t, item('Vela'));
    expect(t.getRect(botao('Outros')).right, lessThanOrEqualTo(390));
    expect(t.getSize(botao('Outros')).height, 44);
  });

  testWidgets('aguenta texto ampliado em 1,6x', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await abrir(t);
    await tocar(t, botao('Ver com exemplos'));
    await t.tap(botao('Novo lançamento'));
    await t.pumpAndSettle();
    await tocar(t, botao('Fechar'));
    await tocar(t, botao('Análise'));
    expect(t.takeException(), isNull);
  });

  testWidgets('botões têm nome e contraste nos dois temas', (t) async {
    final leitor = t.ensureSemantics();
    for (final escuro in [false, true]) {
      t.platformDispatcher.platformBrightnessTestValue = escuro
          ? Brightness.dark
          : Brightness.light;
      // Alta o bastante para conferir o Início inteiro, sem texto pela
      // metade debaixo da barra.
      await abrir(t, tela: const Size(390, 2600));
      expect(find.byType(Casca), findsOneWidget);
      await tocar(t, botao('Ver com exemplos'));
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(t, meetsGuideline(textContrastGuideline));
      await tocar(t, botao('Limpar exemplos'));
      await t.pumpWidget(const SizedBox());
    }
    t.platformDispatcher.clearPlatformBrightnessTestValue();
    leitor.dispose();
  });

  testWidgets('3x vira três meses; apagar uma apaga a compra, e desfaz', (
    t,
  ) async {
    await abrir(t);
    await t.tap(botao('Novo lançamento'));
    await t.pumpAndSettle();
    await t.tap(botao('Parcelas: À vista'));
    await t.pumpAndSettle();
    await t.tap(botao('3x'));
    await t.pumpAndSettle();
    for (final tecla in ['1', '00', '00']) {
      await t.tap(botao(tecla));
      await t.pump();
    }
    expect(find.text('1x de R\$ 33,34 e 2x de R\$ 33,33'), findsOneWidget);
    await t.enterText(find.byType(EditableText), 'Fone');
    await semCartao(t);
    await tocar(t, botao('Salvar'));
    // Só a parcela que já venceu entra no mês.
    await achar(t, item('Fone'));
    expect(valorDe('Fone', '− R\$ 33,34'), findsOneWidget);
    await tocar(t, botao('Próximo mês'));
    await achar(t, item('Fone'));
    expect(valorDe('Fone', 'Outros · 2 de 3'), findsOneWidget);
    await tocar(t, item('Fone'));
    await tocar(t, botao('Apagar lançamento'));
    expect(await salvos(), isEmpty);
    expect(find.text('"Fone" apagado (3 parcelas)'), findsOneWidget);
    await t.tap(find.text('Desfazer'));
    await t.pumpAndSettle();
    expect(await salvos(), hasLength(3));
  });

  testWidgets('limite: definir, avisar quando passa e tirar', (t) async {
    await abrir(t);
    await tocar(t, botao('Análise'));
    await tocar(t, botao('Novo limite'));
    for (final tecla in ['1', '00', '00']) {
      await t.tap(botao(tecla));
      await t.pump();
    }
    await tocar(t, botao('Salvar limite'));
    expect(find.text('Restam R\$ 100,00'), findsOneWidget);
    await lancar(t, '12000', 'Mercado');
    expect(find.text('Alimentação passou do limite'), findsOneWidget);
    expect(find.text('Passou R\$ 20,00'), findsOneWidget);
    final linha = find.byWidgetPredicate(
      (w) => w is Toque && w.rotulo.startsWith('Limite de Alimentação'),
    );
    await t.pumpAndSettle(const Duration(seconds: 6));
    await tocar(t, linha);
    await tocar(t, botao('Tirar limite'));
    expect(linha, findsNothing);
  });

  testWidgets('conta fixa: cadastrar, pagar, desfazer e mudar o valor', (
    t,
  ) async {
    await abrir(t);
    await tocar(t, botao('Contas'));
    await novaFixa(t);
    await digitar(t, '9900');
    await t.enterText(find.byType(EditableText), 'Internet');
    await semCartao(t);
    await tocar(t, botao('Salvar'));
    await rolarAte(t, find.text('Falta pagar'), passo: -300);
    expect(find.text('Falta pagar'), findsOneWidget);
    await tocar(t, botao('Marcar Internet como pago'));
    await rolarAte(t, find.text('Tudo pago'), passo: -300);
    expect(find.text('Tudo pago'), findsOneWidget);
    expect(await salvos(), hasLength(1));
    await tocar(t, botao('Desfazer Internet'));
    expect(await salvos(), isEmpty);

    // Abrindo a linha, dá para pagar outro valor.
    await tocar(t, item('Internet').first);
    await t.tap(botao('Apagar algarismo'));
    await tocar(t, botao('Salvar'));
    expect((await salvos()).single['centavos'], 990);
    await rolarAte(t, find.text('Tudo pago'), passo: -300);
    expect(find.text('Tudo pago'), findsOneWidget);
  });

  testWidgets('cartão: a compra cai na fatura e não sai do saldo', (t) async {
    await abrir(t);
    await tocar(t, botao('Cartões'));
    await tocar(t, botao('Novo cartão'));
    await tocar(t, botao('Nubank'));
    expect(botao('Bandeira: Mastercard'), findsOneWidget);
    await tocar(t, botao('10')); // que dia vence
    await digitar(t, '100000');
    await t.enterText(find.byType(EditableText), 'Roxinho');
    await tocar(t, botao('Salvar'));
    expect(find.text('Roxinho'), findsWidgets);

    await tocar(t, botao('Novo lançamento'));
    await digitar(t, '5000');
    await tocar(t, botao('Cartão'));
    await tocar(t, botao('Roxinho'));
    await tocar(t, botao('Salvar'));
    await tocar(t, botao('Início'));
    // O saldo ainda é zero: informar 1.000 cria um acerto de 1.000 exatos.
    await tocar(t, botao('Informar quanto você tem no banco'));
    await digitar(t, '100000');
    await tocar(t, botao('Acertar saldo'));
    expect((await salvos()).last['centavos'], 100000);
    expect(find.textContaining('Roxinho'), findsWidgets);
    await tocar(t, item('Roxinho')); // do Início direto para a fatura
    expect(find.byType(PilhaDeCartoes), findsOneWidget);
    expect(t.takeException(), isNull);
    await tocar(t, botao('Editar cartão'));
    expect(find.text('Editar cartão'), findsOneWidget);
    await tocar(t, botao('Fechar'));
  });

  testWidgets('quem me deve: lançar para alguém e receber', (t) async {
    await abrir(t);
    await tocar(t, botao('Novo lançamento'));
    await digitar(t, '8000');
    await tocar(t, botao('Para quem: para mim'));
    await t.enterText(find.byType(EditableText).last, 'Ana');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(botao('Para quem: Ana me deve'), findsOneWidget);
    await semCartao(t);
    await tocar(t, botao('Salvar'));
    await tocar(t, botao('Contas'));
    await tocar(t, item('Ana'));
    await tocar(t, botao('Recebi tudo'));
    expect(find.text('Não deve mais nada'), findsOneWidget);
    await tocar(t, botao('Fechar').last);
    expect(item('Ana'), findsNothing);
    expect(await salvos(), hasLength(2));
  });

  testWidgets('meta: criar, guardar e não deixar tirar demais', (t) async {
    await abrir(t);
    await tocar(t, botao('Metas'));
    await tocar(t, botao('Criar meta'));
    await digitar(t, '100000');
    await t.enterText(find.byType(EditableText), 'Viagem');
    await tocar(t, botao('Salvar'));
    final meta = find.byWidgetPredicate(
      (w) => w is Toque && w.rotulo.startsWith('Meta Viagem'),
    );
    await tocar(t, meta);
    await digitar(t, '25000');
    await tocar(t, botao('Salvar'));
    expect(find.text('25%'), findsOneWidget);
    await tocar(t, meta);
    await tocar(t, botao('Tirar'));
    await digitar(t, '30000');
    await tocar(t, botao('Salvar'));
    expect(find.text('Só tem R\$ 250,00 guardado'), findsOneWidget);
  });

  testWidgets('escrever a frase preenche tudo', (t) async {
    await abrir(t);
    await lancar(t, '', 'uber 15,50 ontem');
    final salvo = (await salvos()).single;
    expect(salvo['descricao'], 'Uber');
    expect(salvo['centavos'], 1550);
    expect(salvo['categoria'], 'Transporte');
    final ontem = DateTime.now().subtract(const Duration(days: 1));
    expect(DateTime.parse(salvo['data'] as String).day, ontem.day);
  });

  testWidgets('categoria criada já fica escolhida', (t) async {
    await abrir(t);
    await tocar(t, botao('Novo lançamento'));
    await digitar(t, '3000');
    await tocar(t, botao('Criar categoria'));
    await t.enterText(find.byType(EditableText).last, 'Pets');
    await tocar(t, botao('Criar categoria').last);
    await semCartao(t);
    await tocar(t, botao('Salvar'));
    expect((await salvos()).single['categoria'], 'Pets');
    await achar(t, item('Pets'));
    expect(item('Pets'), findsOneWidget);
  });

  testWidgets('importar extrato: conferir, lançar e não repetir', (t) async {
    final d = DateTime.now();
    String dois(int n) => n.toString().padLeft(2, '0');
    final dia = '${dois(d.day)}/${dois(d.month)}/${d.year}';
    await abrir(
      t,
      extrato:
          'Data,Valor,Identificador,Descrição\n'
          '$dia,-27.90,a1,Uber Trip\n$dia,-45.00,a2,Farmácia Central\n',
    );
    await ajuste(t, 'Importar extrato ou planilha');
    await tocar(t, botao('Escolher arquivo'));
    expect(find.text('2 lançamentos novos'), findsOneWidget);
    await tocar(t, botao('Deixar de fora Farmácia Central'));
    await tocar(t, botao('Importar'));
    expect((await salvos()).single['categoria'], 'Transporte');
    expect(find.text('1 lançamento importado'), findsOneWidget);
    await ajuste(t, 'Importar extrato ou planilha');
    await tocar(t, botao('Escolher arquivo'));
    expect(find.text('1 lançamento novo · 1 já estavam aqui'), findsOneWidget);
  });

  for (final tela in const [Size(320, 568), Size(1280, 800)]) {
    testWidgets('telas novas legíveis em ${tela.width.toInt()}px', (t) async {
      final leitor = t.ensureSemantics();
      addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
      for (final claro in [true, false]) {
        t.platformDispatcher.platformBrightnessTestValue = claro
            ? Brightness.light
            : Brightness.dark;
        await abrir(t, tela: tela);
        await tocar(t, botao('Ver com exemplos'));
        for (final aba in ['Cartões', 'Contas', 'Metas']) {
          await tocar(t, botao(aba));
          // A aba inteira de uma vez: na beira de baixo o texto passa por
          // trás da barra e a conta do contraste mediria a barra.
          t.view.physicalSize = Size(tela.width, 2600);
          await t.pumpAndSettle();
          await expectLater(t, meetsGuideline(textContrastGuideline));
          await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
          t.view.physicalSize = tela;
          await t.pumpAndSettle();
        }
        await tocar(t, botao('Cartões'));
        await tocar(t, botao('Novo cartão'));
        await expectLater(t, meetsGuideline(textContrastGuideline));
        await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
        await tocar(t, botao('Fechar').first);
        await tocar(t, botao('Contas'));
        for (final folha in [item('Ana'), botao('Nova conta fixa')]) {
          if (folha.evaluate().isEmpty) {
            await rolarAte(t, linhaQue('Contas fixas'));
            await tocar(t, linhaQue('Contas fixas'));
          }
          await t.scrollUntilVisible(
            folha,
            150,
            scrollable: find
                .descendant(
                  of: find.byType(TelaContas),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
          await tocar(t, folha);
          await expectLater(t, meetsGuideline(textContrastGuideline));
          await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
          await tocar(t, botao('Fechar').first);
        }
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      }
      leitor.dispose();
    });
  }

  testWidgets('esqueci a senha: código por e-mail e senha nova', (t) async {
    final rotas = <String>[];
    await abrir(
      t,
      cliente: MockClient((p) async {
        rotas.add(p.url.path);
        return p.url.path == '/autenticacao/senha/codigo'
            ? http.Response('', 204)
            : http.Response('{"token": "abc", "lancamentos": []}', 200);
      }),
    );
    await ajuste(t, 'Entrar ou criar conta');
    await tocar(t, botao('Já tenho'));
    await t.enterText(find.byType(EditableText).first, 'kevin@teste.com');
    await tocar(t, botao('Esqueci a senha'));
    await tocar(t, botao('Enviar código'));
    await t.enterText(find.byType(EditableText).at(0), '123456');
    await t.enterText(find.byType(EditableText).at(1), 'senhanova1');
    await tocar(t, botao('Trocar a senha e entrar'));
    expect(rotas, [
      '/autenticacao/senha/codigo',
      '/autenticacao/senha',
      '/sincronizacao',
    ]);
    expect(find.text('Tudo salvo na sua conta.'), findsOneWidget);
  });

  testWidgets('sem endereço da API, o app não oferece conta', (t) async {
    await abrir(t);
    await tocar(t, botao('Ajustes'));
    expect(botao('Importar extrato ou planilha'), findsOneWidget);
    expect(botao('Entrar ou criar conta'), findsNothing);
  });

  for (final tela in const [Size(320, 568), Size(1280, 800)]) {
    testWidgets('criar conta pela tela em ${tela.width.toInt()}px', (t) async {
      final leitor = t.ensureSemantics();
      final cliente = MockClient(
        (p) async => http.Response(
          p.url.path == '/sincronizacao'
              ? '{"lancamentos": [], "limites": []}'
              : '{"token": "abc"}',
          200,
        ),
      );
      await abrir(t, tela: tela, cliente: cliente);
      await ajuste(t, 'Entrar ou criar conta');
      await tocar(t, botao('Criar minha conta'));
      expect(find.text('Diga como quer ser chamado(a).'), findsOneWidget);
      await t.enterText(find.byType(EditableText).at(0), 'Kevin');
      await t.enterText(find.byType(EditableText).at(1), 'kevin@teste.com');
      await t.enterText(find.byType(EditableText).at(2), 'segredo123');
      await expectLater(t, meetsGuideline(textContrastGuideline));
      await tocar(t, botao('Criar minha conta'));
      expect(find.text('kevin@teste.com'), findsOneWidget);
      expect(find.text('Tudo salvo na sua conta.'), findsOneWidget);
      await expectLater(t, meetsGuideline(textContrastGuideline));
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      await tocar(t, botao('Sair da conta'));
      await tocar(t, botao('Ajustes'));
      expect(botao('Entrar ou criar conta'), findsOneWidget);
      expect(t.takeException(), isNull);
      leitor.dispose();
    });
  }

  testWidgets('o aviso do banco chega, é conferido, lançado e desfeito', (
    t,
  ) async {
    var fila = <Map>[
      {
        'app': 'com.nu.production',
        'titulo': 'Compra no crédito aprovada',
        'texto': r'Compra de R$ 60,00 APROVADA em PADARIA, em 3x',
        'quando': DateTime.now().millisecondsSinceEpoch,
      },
    ];
    var ativo = false;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('fold/avisos'),
      (c) async {
        if (c.method == 'esquecer') fila = [];
        return switch (c.method) {
          'ativo' => ativo,
          'ler' => fila,
          'pedir' => ativo = true,
          _ => null,
        };
      },
    );
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('fold/avisos'),
        null,
      ),
    );
    await abrir(t);
    await tocar(t, item('Padaria'));
    expect(find.text('Alimentação · 3x · qual cartão?'), findsOneWidget);
    await tocar(t, botao('Lançar Padaria'));
    expect((await salvos()).length, 3);
    await achar(t, item('Padaria'));
    expect(item('Padaria').first, findsOneWidget);
    await tocar(t, find.text('Desfazer'));
    expect((await salvos()), isEmpty);
    expect(item('Padaria'), findsOneWidget);
    // Descartar traz de volta o convite para dar o acesso.
    await tocar(t, item('Padaria'));
    await tocar(t, item('Padaria').last);
    await tocar(t, botao('Descartar Padaria'));
    await tocar(t, botao('Dar acesso'));
    expect(ativo, true);
  });

  testWidgets('acha a assinatura dos exemplos e mostra o aumento', (t) async {
    await abrir(t);
    await tocar(t, botao('Ver com exemplos'));
    await tocar(t, botao('Contas'));
    await rolarAte(t, linhaQue('Assinaturas'));
    await tocar(t, linhaQue('Assinaturas'));
    await rolarAte(t, find.textContaining(r'Subiu R$ 3,10'));
    await tocar(t, find.textContaining(r'Subiu R$ 3,10'));
    // Na folha; a linha de trás mostra o mesmo total.
    expect(
      find.descendant(
        of: find.byType(Folha),
        matching: find.text(r'R$ 336,00'),
      ),
      findsOneWidget,
    );
    await tocar(t, botao('Não é assinatura'));
    expect(find.textContaining(r'Subiu R$ 3,10'), findsNothing);
  });

  testWidgets('informar o saldo libera o "livre para gastar hoje"', (t) async {
    await abrir(t);
    await lancar(t, '1000', 'Pão');
    await tocar(t, botao('Informar quanto você tem no banco'));
    await digitar(t, '99900');
    await tocar(t, botao('Acertar saldo'));
    // Só o saldo não basta: falta saber quanto a pessoa gasta por mês.
    expect(find.text('Livre para gastar hoje'), findsNothing);
    await tocar(t, botao('Informar quanto gasto por mês'));
    await digitar(t, '30000');
    await tocar(t, botao('Salvar'));
    expect(find.text('Livre para gastar hoje'), findsOneWidget);
    expect(find.text('Saldo total  R\$ 999,00'), findsOneWidget);
    // Mudou de ideia: acerta de novo, sem criar outro lançamento.
    await tocar(t, find.text('Por quê?'));
    expect(find.text('Já gastou hoje'), findsOneWidget);
    await tocar(t, botao('Meu saldo no banco é outro'));
    await digitar(t, '50000');
    await tocar(t, botao('Acertar saldo'));
    await tocar(t, botao('Fechar'));
    expect(find.text('Saldo total  R\$ 500,00'), findsOneWidget);
    expect(await salvos(), hasLength(2));
  });

  for (final tela in const [Size(320, 568), Size(390, 844), Size(1280, 800)]) {
    testWidgets('e se eu comprar, em ${tela.width.toInt()}px', (t) async {
      await abrir(t, tela: tela);
      await tocar(t, botao('Ver com exemplos'));
      await tocar(t, botao('E se eu comprar? Veja se cabe antes de pagar'));
      expect(find.text('Digite o valor e veja se cabe'), findsOneWidget);
      await digitar(t, '30000');
      await t.pumpAndSettle();
      expect(find.text('Cabe'), findsOneWidget);
      await tocar(t, botao('Parcelas: À vista'));
      await tocar(t, botao('3x'));
      expect(t.takeException(), isNull);
      await tocar(t, botao('Comprei'));
      // A folha de lançamento já abre com tudo preenchido.
      expect(botao('Parcelas: 3x de R\$ 100,00'), findsOneWidget);
      expect(botao('Pagamento: Roxinho'), findsOneWidget);
      final antes = (await salvos()).length;
      await tocar(t, botao('Salvar'));
      expect(await salvos(), hasLength(antes + 3));
    });
  }

  testWidgets('compra que não cabe diz quanto falta', (t) async {
    await abrir(t);
    await tocar(t, botao('Ver com exemplos'));
    await tocar(t, botao('E se eu comprar? Veja se cabe antes de pagar'));
    await digitar(t, '9999999');
    await t.pumpAndSettle();
    await tocar(t, botao('Pagamento: Dinheiro, Pix ou débito'));
    await tocar(t, botao('Roxinho'));
    expect(find.text('Passa do limite do cartão'), findsOneWidget);
    await tocar(
      t,
      find.byWidgetPredicate(
        (w) => w is Toque && w.rotulo.startsWith('Pagamento: Roxinho'),
      ),
    );
    await tocar(t, botao('Dinheiro, Pix ou débito'));
    expect(find.textContaining('Não cabe: faltam'), findsOneWidget);
    expect(find.textContaining('Melhor esperar'), findsOneWidget);
  });

  testWidgets('importar planilha: escolher a aba e lançar', (t) async {
    relogio = () => DateTime(2026, 12, 26, 10);
    addTearDown(() => relogio = DateTime.now);
    final arquivo = File('test/arquivos/planilha.xlsx').readAsBytesSync();
    await abrir(t, arquivo: arquivo);
    await tocar(t, botao('Trazer extrato ou planilha'));
    await tocar(t, botao('Escolher arquivo'));
    expect(find.text('Qual parte você quer trazer?'), findsOneWidget);
    await tocar(t, find.text('Mês a Mês'));
    // Um mês em cada coluna: são contas, e nenhuma foi paga ainda.
    expect(find.text('Isto vai para Contas'), findsOneWidget);
    await tocar(t, botao('Marcar o que já venceu'));
    await tocar(t, botao('Internet: já paguei em dezembro'));
    await tocar(t, botao('Trazer tudo'));
    expect(
      {for (final s in await salvos()) (s as Map)['descricao']},
      {'Consultório', 'Aluguel'},
    );
  });
}

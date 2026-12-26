// Usa o app como uma pessoa usaria: abre, lança, edita, apaga e desfaz.

import 'dart:convert';
import 'package:controle_gastos/casca.dart';
import 'package:controle_gastos/componentes.dart';
import 'package:controle_gastos/main.dart';
import 'package:controle_gastos/tela_analise.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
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
}) async {
  t.view.physicalSize = tela;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues(salvo);
  await t.pumpWidget(const MeuApp());
  await t.pumpAndSettle();
}

Future<void> tocar(WidgetTester t, Finder alvo) async {
  await t.ensureVisible(alvo);
  await t.pumpAndSettle();
  await t.tap(alvo);
  await t.pumpAndSettle();
}

Future<void> lancar(WidgetTester t, String teclas, String nome) async {
  await t.tap(botao('Novo lançamento'));
  await t.pumpAndSettle();
  for (final tecla in teclas.split('')) {
    await t.tap(botao(tecla));
    await t.pump();
  }
  await t.enterText(find.byType(EditableText), nome);
  await tocar(t, botao('Salvar'));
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
      await tocar(t, botao('Salvar'));
      expect((await salvos()).single, containsPair('descricao', 'Salário'));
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
    await tocar(t, botao('Salvar'));
    final agora = DateTime.now();
    final data = DateTime.parse((await salvos()).single['data'] as String);
    expect(
      DateTime(data.year, data.month, data.day),
      DateTime(agora.year, agora.month - 1, 3),
    );
    expect(
      valorDe('Alimentação', '− R\$ 0,07'),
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
    expect(
      (await SharedPreferences.getInstance()).getString('transacoes_ilegivel'),
      '{quebrado',
    );
  });

  // Em várias telas, com exemplos, sem nenhum texto estourando.
  for (final tela in const [Size(320, 568), Size(390, 844), Size(1280, 800)]) {
    testWidgets(
      'exemplos, análise e folha cabem em ${tela.width.toInt()}x${tela.height.toInt()}',
      (t) async {
        await abrir(t, tela: tela);
        await tocar(t, botao('Ver com exemplos'));
        expect(find.text('Você está vendo exemplos'), findsOneWidget);
        if (tela.width < 960) await tocar(t, botao('Análise'));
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
      await abrir(t);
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
}

// A primeira vez no app: as perguntas, o tutorial inteiro com um gasto de
// exemplo, e a certeza de que o exemplo não encosta nos dados da pessoa.

import 'dart:math';
import 'package:controle_gastos/abertura.dart';
import 'package:controle_gastos/folha_cartao.dart';
import 'package:controle_gastos/primeiro_acesso.dart';
import 'package:controle_gastos/tutorial.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_test.dart' show abrir, botao;

Future<void> tocar(WidgetTester t, String rotulo) async {
  await t.tap(botao(rotulo).last);
  await t.pumpAndSettle();
}

Future<void> percorrer(WidgetTester t, Size tela) async {
  await abrir(t, salvo: {'apresentado': false}, tela: tela);
  expect(find.byType(PrimeiroAcesso), findsOneWidget);
  await tocar(t, 'Começar');
  await t.enterText(find.byType(EditableText), 'Rosa');
  await tocar(t, 'Continuar');
  expect(find.textContaining('Rosa, você também'), findsOneWidget);
  await tocar(t, 'O meu e o do negócio');
  await tocar(t, 'Continuar');
  await tocar(t, 'Adicionar cartão');
  expect(find.byType(FolhaCartao), findsOneWidget);
  await tocar(t, 'Fechar');
  await tocar(t, 'Agora não');
  await tocar(t, 'Agora não'); // importar
  await tocar(t, 'Informar o saldo');
  for (final n in '150000'.split('')) {
    await tocar(t, n);
  }
  await tocar(t, 'Acertar saldo');
  expect(find.text('R\$ 1.500,00'), findsOneWidget);
  await tocar(t, 'Continuar');
  await tocar(t, 'Agora não'); // renda
  await tocar(t, 'Agora não'); // gasto por mês
  expect(find.text('Tudo pronto, Rosa'), findsOneWidget);
  await tocar(t, 'Mostrar como usar');
  expect(find.byType(Tutorial), findsOneWidget);

  // Cada passo aponta para algo que existe e a explicação cabe na tela.
  final passos = passosDoFold(lancou: () => false);
  for (final (i, p) in passos.indexed) {
    expect(find.text('${i + 1} de ${passos.length}'), findsOneWidget);
    // As opções de pagamento só existem depois de tocar em Cartão.
    for (final alvo in p.alvos.where((a) => a != 'pagamento')) {
      expect(Marco.visto(alvo), isTrue, reason: '${p.titulo}: $alvo');
      final area = t.getRect(
        find.byWidgetPredicate((w) => w is Marco && w.nome == alvo).last,
      );
      expect(area.top, inInclusiveRange(-1, tela.height), reason: p.titulo);
      // O destaque está à vista e a explicação não o cobre.
      final balao = t.getRect(find.text(p.titulo).last);
      expect(
        area.top,
        lessThan(tela.height - 60),
        reason: '${p.titulo}: fora da vista',
      );
      // Alvo mais alto que meia tela só acende no começo.
      final aceso =
          area.topLeft & Size(area.width, min(area.height, tela.height * 0.5));
      expect(aceso.overlaps(balao), isFalse, reason: '${p.titulo}: coberto');
    }
    final titulo = t.getRect(find.text(p.titulo).last);
    expect(titulo.top, greaterThan(0), reason: p.titulo);
    expect(titulo.bottom, lessThan(tela.height), reason: p.titulo);

    switch (p.titulo) {
      case 'Anote um gasto':
        await tocar(t, 'Novo lançamento');
      case 'Digite o valor':
        expect(botao('Próximo'), findsNothing); // sem valor não segue
        for (final n in '3000'.split('')) {
          await tocar(t, n);
        }
        await tocar(t, 'Próximo');
      case 'De onde saiu?':
        await tocar(t, 'Cartão');
        expect(Marco.visto('pagamento'), isTrue);
        await tocar(t, 'Itaú');
      case 'Salve':
        await tocar(t, 'Salvar');
      default:
        await tocar(t, p.botao);
    }
  }
  expect(find.byType(Tutorial), findsNothing);
  expect(find.byType(PrimeiroAcesso), findsNothing);

  // Só o que a pessoa informou ficou guardado.
  final prefs = await SharedPreferences.getInstance();
  expect(prefs.getBool('apresentado'), isTrue);
  expect(prefs.getString('nomeDoTrabalho'), 'Negócio');
  expect('descricao'.allMatches(prefs.getString('transacoes')!), hasLength(1));
  expect(prefs.getString('cartoes'), '[]');
}

void main() {
  // Com a fonte de verdade, para as larguras serem as do aparelho.
  setUpAll(() async {
    final fonte = FontLoader('Manrope');
    for (final peso in ['Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
      fonte.addFont(rootBundle.load('assets/fonts/Manrope-$peso.ttf'));
    }
    await fonte.load();
  });

  testWidgets('perguntas e tutorial, num celular comum', (t) async {
    await percorrer(t, const Size(390, 844));
  });

  testWidgets('perguntas e tutorial, num celular pequeno', (t) async {
    await percorrer(t, const Size(360, 640));
  });

  testWidgets('perguntas e tutorial, no computador', (t) async {
    await percorrer(t, const Size(1280, 800));
  });

  testWidgets('quem já usava o app não vê as perguntas, mas pode rever o '
      'tutorial e sair dele no meio', (t) async {
    await abrir(t, tela: const Size(320, 640));
    expect(find.byType(PrimeiroAcesso), findsNothing);
    await tocar(t, 'Ajustes');
    await tocar(t, 'Como usar o Fold');
    await tocar(t, 'Próximo');
    await tocar(t, 'Novo lançamento');
    await tocar(t, 'Pular tutorial');
    expect(find.byType(Tutorial), findsNothing);
    expect(botao('Salvar'), findsNothing); // a folha desceu junto
    await t.pump(const Duration(seconds: 2));
    expect((await SharedPreferences.getInstance()).get('transacoes'), isNull);
  });

  testWidgets('a abertura sai sozinha e respeita quem não quer animação', (
    t,
  ) async {
    Widget app({required bool parada}) => MediaQuery(
      data: MediaQueryData(disableAnimations: parada),
      child: const Directionality(
        textDirection: TextDirection.ltr,
        child: Abertura(ligada: true, child: Text('app')),
      ),
    );
    final logo = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is LogoPainter,
    );
    await t.pumpWidget(app(parada: false));
    await t.pump(const Duration(milliseconds: 600));
    expect(logo, findsOneWidget);
    await t.pumpAndSettle();
    expect(logo, findsNothing);
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(app(parada: true));
    expect(logo, findsNothing);
  });
}

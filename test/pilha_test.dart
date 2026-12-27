// Vários cartões na mesma tela: trocar de cartão troca a fatura embaixo.

import 'package:controle_gastos/carteira.dart';
import 'package:controle_gastos/pilha_de_cartoes.dart';
import 'package:controle_gastos/planejamento.dart';
import 'package:controle_gastos/tela_cartoes.dart';
import 'package:controle_gastos/tema.dart';
import 'package:controle_gastos/transacao.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_test.dart' show botao;

void main() {
  testWidgets('cada cartão mostra só a fatura dele', (t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    final hoje = DateTime.now();
    final carteira = Carteira();
    for (final (nome, reais) in [('Azul', 10), ('Verde', 20), ('Roxo', 30)]) {
      final c = CartaoDeCredito(nome: nome, fechamento: 28, vencimento: 5);
      carteira
        ..guardarCartao(c)
        ..guardarTodos([
          Transacao(
            descricao: 'Compra $nome',
            centavos: reais * 100,
            ehEntrada: false,
            categoria: 'Lazer',
            data: hoje,
            cartao: c.codigo,
          ),
        ]);
    }
    String? aberto;
    DateTime? mes;
    await t.pumpWidget(
      MaterialApp(
        theme: criarTema(Brightness.light),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (_, mudar) => TelaCartoes(
              carteira: carteira,
              aberto: aberto,
              mes: mes,
              hoje: hoje,
              comTitulo: true,
              aoVer: (c, m) => mudar(() {
                aberto = c.codigo;
                mes = m;
              }),
              aoCriar: () {},
              aoEditarCartao: (_) {},
              aoEditar: (_) {},
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Compra Azul'), findsOneWidget);
    expect(find.textContaining('R\$ 60,00'), findsOneWidget); // os três juntos

    await t.tap(botao('Ver Roxo'));
    await t.pumpAndSettle();
    expect(find.text('Compra Roxo'), findsOneWidget);
    expect(find.text('Compra Azul'), findsNothing);

    // Do último, arrastar para a esquerda volta ao primeiro.
    await t.fling(find.byType(PilhaDeCartoes), const Offset(-200, 0), 900);
    await t.pumpAndSettle();
    expect(find.text('Compra Azul'), findsOneWidget);

    // Devagar também vale, e trocar não tira o título da tela.
    // Começa embaixo, onde só existe o cartão da frente.
    await t.timedDragFrom(
      t.getTopLeft(find.byType(PilhaDeCartoes)) + const Offset(200, 260),
      const Offset(-120, 0),
      const Duration(seconds: 2),
    );
    await t.pumpAndSettle();
    expect(find.text('Compra Verde'), findsOneWidget);
    expect(t.getTopLeft(find.text('Cartões')).dy, greaterThan(0));
  });
}

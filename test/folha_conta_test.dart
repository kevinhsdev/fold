import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:controle_gastos/carteira.dart';
import 'package:controle_gastos/conta.dart';
import 'package:controle_gastos/folha_conta.dart';
import 'package:controle_gastos/tema.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

// O servidor grátis dorme: quem espera precisa saber que não travou.
void main() => testWidgets('avisa quando o servidor demora', (t) async {
  SharedPreferences.setMockInitialValues({});
  final resposta = Completer<http.Response>();
  final carteira = Carteira();
  final conta = Conta(
    carteira,
    api: 'http://api',
    cliente: MockClient((_) => resposta.future),
  );
  await t.pumpWidget(
    MaterialApp(
      theme: criarTema(Brightness.light),
      home: Scaffold(body: FolhaConta(conta, jaTenho: true)),
    ),
  );
  await t.enterText(find.byType(TextField).at(0), 'a@exemplo.com');
  await t.enterText(find.byType(TextField).at(1), 'senha-errada');
  await t.tap(find.text('Entrar'));
  await t.pump(const Duration(seconds: 1));
  expect(find.textContaining('Acordando'), findsNothing);
  await t.pump(const Duration(seconds: 20));
  expect(find.textContaining('Acordando'), findsOneWidget);

  resposta.complete(http.Response('{"detail": "Senha errada."}', 401));
  await t.pumpAndSettle();
  expect(find.textContaining('Acordando'), findsNothing);
  expect(find.text('Senha errada.'), findsOneWidget);
  conta.dispose();
});

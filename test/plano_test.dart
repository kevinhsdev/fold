// A planilha do ano inteiro, com cartões. Os números são inventados.

import 'dart:convert';
import 'package:controle_gastos/carteira.dart';
import 'package:controle_gastos/planejamento.dart';
import 'package:controle_gastos/planilha.dart';
import 'package:controle_gastos/plano.dart';
import 'package:controle_gastos/transacao.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Em dezembro sai mais do que entra: a sobra negativa já fez cartão e conta
// virarem "entrada".
final planilha = utf8.encode('''
MEU ANO;;;
Item;Dia;dez/26;jan/27
ENTRADAS;;;
Salário;5;3000;3000
Reembolsos de quem me deve;10;500;0
Total de entradas;;3500;3000
CARTÕES DE CRÉDITO;;;
Nubank;18;2500;1000
Cartão da Loja;5;900;300
Cartão Extra;1;;
Total dos cartões;;3400;1300
CONTAS;;;
Telefone;6;100;100
Empréstimo;28;700;700
Total das contas;;800;800
RESULTADO;;;
Total que sai no mês;;4200;2100
Sobra (ou falta) no mês;;-700;900
Saldo acumulado;;-700;200
Quanto da renda está comprometida;;1,2;0,7
''');

final hoje = DateTime(2026, 12, 26);
final dez = DateTime(2026, 12), jan = DateTime(2027);

Panorama ver(Carteira c) =>
    Panorama(lista: c.todas, fixas: const [], cartoes: c.cartoes, hoje: hoje);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('um número negativo não vira tudo de cabeça para baixo', () {
    final linhas = lerPlanilha(planilha, hoje).single.extrato.linhas;
    int soma(bool entrou) => linhas
        .where((l) => l.ehEntrada == entrou && l.data.month == 12)
        .fold(0, (s, l) => s + l.centavos);
    expect(soma(true), 350000);
    expect(soma(false), 420000);
  });

  test('cartões, dias e totais iguais aos da planilha', () {
    final p = lerPlano(planilha, hoje)!;
    expect(p.meses, [dez, jan]);
    expect(p.total(dez), (entra: 350000, sai: 420000));
    expect(p.total(jan), (entra: 300000, sai: 210000));
    expect(p.cartoes.map((c) => (c.nome, c.banco, c.vencimento)), [
      ('Nubank', 'nubank', 18),
      ('Cartão da Loja', null, 5),
    ]);
    final emprestimo = p.lancamentos.firstWhere(
      (t) => t.descricao == 'Empréstimo',
    );
    expect(emprestimo.data.day, 28);
  });

  test('trazer de novo troca, não soma; desfazer volta como era', () {
    final c = Carteira();
    // O estrago da versão antiga: linhas da planilha como entrada no dia 1.
    final antigas = [
      for (final l in lerPlanilha(planilha, hoje).single.extrato.linhas)
        Transacao(
          codigo: l.codigo,
          descricao: l.descricao,
          centavos: l.centavos,
          ehEntrada: true,
          categoria: 'Outros',
          data: DateTime(l.data.year, l.data.month),
        ),
    ];
    final digitada = Transacao(
      descricao: 'Telefone',
      centavos: 1000,
      ehEntrada: false,
      categoria: 'Moradia',
      data: DateTime(2026, 12, 20),
    );
    c.guardarTodos([...antigas, digitada]);

    final p = lerPlano(planilha, hoje)!;
    final desfazer = c.aplicarPlano(p, hoje);
    // O que a pessoa digitou fica; das contas da planilha, nada foi pago ainda.
    expect(ver(c).movimento(dez), (entrou: 0, saiu: 341000));
    expect(ver(c).movimento(jan), (entrou: 0, saiu: 130000));
    // Somando o que está em Contas, os meses batem com os da planilha.
    for (final (mes, entrou, saiu) in [
      (dez, 350000, 80000),
      (jan, 300000, 80000),
    ]) {
      final aVencer = doMes(c.tudo(hoje).previstos(jan), mes);
      expect(somar(aVencer, entrada: true), entrou);
      expect(somar(aVencer, entrada: false), saiu);
    }
    final quantas = c.todas.length;

    c.aplicarPlano(p, hoje);
    expect(c.todas, hasLength(quantas));
    expect(c.cartoes, hasLength(2));

    desfazer();
    expect(c.cartoes, isEmpty);
    expect(c.todasFixas, isEmpty);
    expect(c.todas, hasLength(antigas.length + 1));
  });

  test('a fatura já detalhada não conta duas vezes', () {
    final c = Carteira();
    final nubank = CartaoDeCredito(
      nome: 'Roxinho',
      banco: 'nubank',
      fechamento: 11,
      vencimento: 18,
    );
    c.guardarCartao(nubank);
    c.guardarTodos([
      Transacao(
        descricao: 'Sapato',
        centavos: 40000,
        ehEntrada: false,
        categoria: 'Compras',
        data: DateTime(2026, 12, 2),
        cartao: nubank.codigo,
      ),
    ]);
    c.aplicarPlano(lerPlano(planilha, hoje)!, hoje);
    expect(c.cartoes, hasLength(2)); // o Nubank dela continua sendo o dela
    expect(ver(c).fatura(nubank, dez).total, 250000);
  });

  test('o arquivo do Fold volta igual', () {
    final p = lerPlano(planilha, hoje)!;
    final q = lerPlano(utf8.encode(jsonEncode(p.paraMapa())), hoje)!;
    expect(q.total(dez), p.total(dez));
    expect(jsonEncode(q.paraMapa()), jsonEncode(p.paraMapa()));
    expect(lerPlano(utf8.encode('{"outro": 1}'), hoje), isNull);
  });
}

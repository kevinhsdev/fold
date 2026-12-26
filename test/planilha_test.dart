// A planilha da pessoa: lista de gastos ou um mês por coluna.
// arquivos/planilha.xlsx foi salva no formato do Excel, com dados inventados.

import 'dart:convert';
import 'dart:io';
import 'package:controle_gastos/planilha.dart';
import 'package:flutter_test/flutter_test.dart';

final hoje = DateTime(2026, 12, 26);

List<(String, String, int, String)> linhas(Aba a) => [
  for (final l in a.extrato.linhas)
    (
      '${l.data.day}/${l.data.month}/${l.data.year}',
      l.descricao,
      l.ehEntrada ? l.centavos : -l.centavos,
      l.categoria,
    ),
];

List<(String, String, int, String)> csv(String texto) =>
    lerPlanilha(utf8.encode(texto), hoje).expand(linhas).toList();

void main() {
  final abas = lerPlanilha(
    File('test/arquivos/planilha.xlsx').readAsBytesSync(),
    hoje,
  );

  test('só as abas à vista e com dinheiro dentro', () {
    expect(abas.map((a) => a.nome), ['Gastos', 'Mês a Mês']);
  });

  test('lista: datas do Excel, sem o título nem o total', () {
    expect(linhas(abas.first), [
      ('3/12/2026', 'Mercado', -15240, 'Alimentação'),
      ('5/12/2026', 'Ônibus', -880, 'transporte'),
      ('9/12/2026', 'Tinta para cabelo', -3990, 'Beleza'),
    ]);
  });

  test('um mês por coluna: vira o ano e separa entradas de contas', () {
    expect(linhas(abas.last), [
      ('1/12/2026', 'Consultório', 200000, ''),
      ('1/1/2027', 'Consultório', 200000, ''),
      ('1/2/2027', 'Consultório', 210000, ''),
      ('1/12/2026', 'Aluguel', -90000, ''),
      ('1/1/2027', 'Aluguel', -90000, ''),
      ('1/2/2027', 'Aluguel', -90000, ''),
      ('1/12/2026', 'Internet', -9990, ''),
      ('1/2/2027', 'Internet', -9990, ''),
    ]);
  });

  test('o mesmo arquivo dá sempre os mesmos códigos', () {
    final outra = lerPlanilha(
      File('test/arquivos/planilha.xlsx').readAsBytesSync(),
      hoje,
    );
    expect(
      outra.first.extrato.linhas.map((l) => l.codigo),
      abas.first.extrato.linhas.map((l) => l.codigo),
    );
  });

  test('CSV com coluna de tipo, ou com sinal de menos', () {
    expect(
      csv(
        'Data;Item;Tipo;Valor\n01/12/2026;Bolo;Receita;80,00\n02/12/2026;Farinha;Despesa;12,50',
      ),
      [('1/12/2026', 'Bolo', 8000, ''), ('2/12/2026', 'Farinha', -1250, '')],
    );
    expect(
      csv('Data;Item;Valor\n01/12/2026;Pix;80,00\n02/12/2026;Farinha;-12,50'),
      [('1/12/2026', 'Pix', 8000, ''), ('2/12/2026', 'Farinha', -1250, '')],
    );
  });

  test('arquivo que não é planilha não derruba o app', () {
    expect(lerPlanilha([], hoje), isEmpty);
    expect(lerPlanilha([0x50, 0x4b, 3, 4, 9, 9], hoje), isEmpty);
    expect(lerPlanilha(utf8.encode('nome;idade\nAna;20'), hoje), isEmpty);
  });
}

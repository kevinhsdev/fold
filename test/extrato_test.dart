// Extratos em vários formatos e frases escritas de jeitos diferentes.

import 'dart:convert';
import 'package:controle_gastos/extrato.dart';
import 'package:controle_gastos/planejamento.dart';
import 'package:controle_gastos/transacao.dart';
import 'package:flutter_test/flutter_test.dart';

const ofx = '''
OFXHEADER:100
<OFX><BANKMSGSRSV1><STMTTRNRS><STMTRS><BANKACCTFROM><ACCTID>123</BANKACCTFROM>
<BANKTRANLIST>
<STMTTRN>
<TRNTYPE>DEBIT
<DTPOSTED>20261205000000[-3:BRT]
<TRNAMT>-32.50
<FITID>a1
<MEMO>Compra no débito - PADARIA P&amp;B
</STMTTRN>
<STMTTRN><TRNTYPE>CREDIT</TRNTYPE><DTPOSTED>20261206</DTPOSTED><TRNAMT>1850,00</TRNAMT><FITID>a2</FITID><MEMO>Pix recebido - EMPRESA - •••.123.456-•• - BANCO X</MEMO></STMTTRN>
</BANKTRANLIST></STMTRS></STMTTRNRS></BANKMSGSRSV1></OFX>''';

final hoje = DateTime(2026, 12, 20, 10);

Panorama vazio({
  List<Transacao> lista = const [],
  List<Fixa> fixas = const [],
}) => Panorama(lista: lista, fixas: fixas, cartoes: const [], hoje: hoje);

void main() {
  test('OFX antigo e novo, com vírgula ou ponto, sem dados pessoais', () {
    final e = lerExtrato(utf8.encode(ofx))!;
    expect(e.ehCartao, isFalse);
    final [padaria, pix] = e.linhas;
    expect(padaria.descricao, 'Compra no débito - PADARIA P&B');
    expect((padaria.centavos, padaria.ehEntrada), (3250, false));
    expect(diaIso(padaria.data), '2026-12-05');
    expect((pix.centavos, pix.ehEntrada), (185000, true));
    expect(pix.descricao, 'Pix recebido - EMPRESA');
  });

  test('CSV de conta em português, com aspas e acentos antigos', () {
    const texto =
        'Banco Exemplo;Agência 1\nData;Histórico;Valor\n'
        '05/12/2026;"Mercado; loja 2";"-1.234,56"\n06/12/26;Salário;2.000,00\n';
    final e = lerExtrato(latin1.encode(texto))!;
    expect(e.linhas.map((l) => l.centavos), [123456, 200000]);
    expect(e.linhas.first.descricao, 'Mercado; loja 2');
    expect(e.linhas.last.ehEntrada, isTrue);
    expect(e.linhas.last.descricao, 'Salário');
  });

  test('na fatura em CSV, positivo é compra e negativo é estorno', () {
    const texto =
        'date,title,amount\n2026-12-05,Uber *Trip,23.90\n2026-12-06,Estorno,-10.00\n';
    final e = lerExtrato(utf8.encode(texto))!;
    expect(e.ehCartao, isTrue);
    expect(e.linhas.map((l) => l.ehEntrada), [false, true]);
  });

  test('arquivo que não é extrato devolve null', () {
    expect(lerExtrato(utf8.encode('nome,idade\nAna,20')), isNull);
    expect(lerExtrato([0xFF, 0xD8, 0x00, 0x10]), isNull);
    expect(lerExtrato([]), isNull);
  });

  test('importar de novo não traz nada; dois cafés iguais são dois', () {
    const texto =
        'Data,Valor,Identificador,Descrição\n05/12/2026,-5.00,,Café\n05/12/2026,-5.00,,Café\n';
    final e = lerExtrato(utf8.encode(texto))!;
    final itens = conferir(e, vazio());
    expect(itens, hasLength(2));
    final lista = [for (final i in itens) i.paraTransacao(null)];
    expect(lista.map((t) => t.codigo).toSet(), hasLength(2));
    expect(conferir(lerExtrato(utf8.encode(texto))!, vazio(lista: lista)), []);
  });

  test('desconfia do que já foi lançado à mão', () {
    final lancado = Transacao(
      descricao: 'Pão',
      centavos: 3250,
      ehEntrada: false,
      categoria: 'Alimentação',
      data: DateTime(2026, 12, 5, 8),
    );
    final itens = conferir(
      lerExtrato(utf8.encode(ofx))!,
      vazio(lista: [lancado]),
    );
    final padaria = itens.firstWhere((i) => !i.linha.ehEntrada);
    expect(padaria.motivo, Motivo.parecido);
    expect(padaria.marcado, isFalse);
  });

  test('o extrato dá baixa na conta fixa de mesmo valor', () {
    final salario = Fixa(
      descricao: 'Salário',
      categoria: 'Salário',
      centavos: 185000,
      dia: 5,
      ehEntrada: true,
      inicio: DateTime(2026, 12),
    );
    final itens = conferir(
      lerExtrato(utf8.encode(ofx))!,
      vazio(fixas: [salario]),
    );
    final pix = itens.firstWhere((i) => i.linha.ehEntrada);
    expect(pix.fixa, salario);
    expect(pix.categoria, 'Salário');
    final p = vazio(lista: [pix.paraTransacao(null)], fixas: [salario]);
    expect(p.compromissos(DateTime(2026, 12)).single.pago, isTrue);
  });

  test('categoria: primeiro a que a pessoa usou, depois as pistas', () {
    String de(String s, [List<Transacao> lista = const []]) =>
        adivinharCategoria(s, lista, ehEntrada: false);
    expect(de('FARMÁCIA SÃO JOÃO 12'), 'Saúde');
    expect(de('Uber *Trip'), 'Transporte');
    expect(de('Barbeiro'), 'Outros');
    final lazer = Transacao(
      descricao: 'Uber Trip 99',
      centavos: 1,
      ehEntrada: false,
      categoria: 'Lazer',
      data: hoje,
    );
    expect(de('Uber *Trip', [lazer]), 'Lazer');
  });

  test('frases viram lançamento', () {
    (String, int, bool, String, int) ler(String s) {
      final f = lerFrase(s, hoje)!;
      return (
        f.descricao,
        f.centavos,
        f.ehEntrada,
        diaIso(f.data).substring(5),
        f.vezes,
      );
    }

    expect(ler('mercado 32,50 ontem'), ('Mercado', 3250, false, '12-19', 1));
    expect(ler('gastei 30 reais no mercado'), (
      'Mercado',
      3000,
      false,
      '12-20',
      1,
    ));
    expect(ler('tênis 300 em 3x'), ('Tênis', 30000, false, '12-20', 3));
    expect(ler('aluguel R\$ 1.500 dia 5'), (
      'Aluguel',
      150000,
      false,
      '12-05',
      1,
    ));
    expect(ler('recebi 500 do site'), ('Site', 50000, true, '12-20', 1));
    expect(ler('uber 15.50 dia 28'), ('Uber', 1550, false, '11-28', 1));
    expect(ler('50'), ('', 5000, false, '12-20', 1));
    expect(lerFrase('mercado', hoje), isNull);
    expect(lerFrase('', hoje), isNull);
  });
}

// =====================================================================
// contador.dart: a planilha para o contador. Um arquivo CSV do jeito que o
// Excel em português espera: ponto e vírgula entre as colunas, vírgula nos
// centavos e um sinal no começo que faz os acentos saírem certos.
// =====================================================================

import 'planejamento.dart';
import 'transacao.dart';

// Os lançamentos que contam de um mês até o outro. O "Saldo inicial" fica de
// fora: é um acerto do app, e não dinheiro que entrou ou saiu.
List<(DateTime, Transacao)> doPeriodo(Panorama p, DateTime de, DateTime ate) =>
    [
      for (var m = de; !m.isAfter(ate); m = somarMeses(m, 1))
        for (final t in p.doMesQuePesa(m)) (m, t),
    ]..sort((a, b) => a.$2.data.compareTo(b.$2.data));

String planilhaDoContador(
  Panorama p,
  DateTime de,
  DateTime ate, {
  String? negocio, // null: ela não separa, e a coluna não faz falta
}) {
  final cartoes = {for (final c in p.cartoes) c.codigo: c.nome};
  final linhas = [
    [
      'Data',
      'Descrição',
      'Categoria',
      'Tipo',
      'Valor (R\$)',
      'Pago com',
      'Parcela',
      'Conta no mês',
      if (negocio != null) 'De quem',
    ],
    for (final (mes, t) in doPeriodo(p, de, ate))
      [
        _dia(t.data),
        textoSeguro(t.descricao),
        textoSeguro(t.categoria),
        !t.ehEntrada
            ? 'Saída'
            : cartoes.containsKey(t.cartao)
            ? 'Estorno'
            : 'Entrada',
        _valor(t.centavos),
        cartoes.containsKey(t.cartao)
            ? textoSeguro('Cartão ${cartoes[t.cartao]}')
            : 'Conta ou dinheiro',
        t.parcela == null ? '' : '${t.parcela!.numero} de ${t.parcela!.total}',
        '${_dois(mes.month)}/${mes.year}',
        if (negocio != null) t.trabalho ? textoSeguro(negocio) : 'Pessoal',
      ],
  ];
  return '\uFEFF${[for (final l in linhas) '${l.map(_celula).join(';')}\r\n'].join()}';
}

String _celula(String texto) => '"${texto.replaceAll('"', '""')}"';

// "=1+1" ou "@soma" na descrição seriam executados como fórmula. Com a aspa
// simples na frente, o Excel mostra como texto. Os sinais largos (＝) também
// contam, e quebra de linha viraria outra linha.
String textoSeguro(String texto) {
  final limpo = texto.replaceAll(RegExp(r'[\x00-\x1F\x7F]+'), ' ').trim();
  return RegExp(r'^[=+\-@＝＋－＠|%]').hasMatch(limpo) ? "'$limpo" : limpo;
}

String _dois(int n) => '$n'.padLeft(2, '0');
String _dia(DateTime d) => '${_dois(d.day)}/${_dois(d.month)}/${d.year}';
// Sem ponto de milhar: 1234,56 é número em qualquer Excel daqui.
String _valor(int centavos) =>
    '${centavos ~/ 100},${_dois(centavos.remainder(100).abs())}';

String nomeDaPlanilha(DateTime de, DateTime ate) {
  String mes(DateTime m) => '${m.year}-${_dois(m.month)}';
  return de == ate
      ? 'fold-contador-${mes(de)}.csv'
      : 'fold-contador-${mes(de)}-a-${mes(ate)}.csv';
}

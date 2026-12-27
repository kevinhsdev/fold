// =====================================================================
// plano.dart: traz de uma vez a planilha que tem o ano inteiro, com cada
// cartão numa linha e um mês em cada coluna. Dela saem os cartões, o total de
// cada fatura, as contas e o que entra.
//
// Também abre um arquivo .json do Fold, no mesmo formato, já com as compras de
// cada fatura.
// =====================================================================

import 'dart:convert';
import 'bancos.dart';
import 'extrato.dart';
import 'planejamento.dart';
import 'planilha.dart';
import 'transacao.dart';

typedef TotalDaFatura = ({String cartao, DateTime mes, int centavos});

class Plano {
  final List<CartaoDeCredito> cartoes;
  final List<Transacao> lancamentos;
  final List<TotalDaFatura> faturas;
  // Os nomes das linhas da planilha: trazer de novo troca o que veio antes,
  // em vez de somar por cima.
  final Set<String> nomes;
  Plano(this.cartoes, this.lancamentos, this.faturas, this.nomes);

  late final List<DateTime> meses = {
    for (final t in lancamentos)
      if (t.cartao == null) mesDe(t.data),
    for (final f in faturas) f.mes,
  }.toList()..sort();

  ({int entra, int sai}) total(DateTime mes) {
    // As compras do cartão já estão dentro da fatura.
    final fora = doMes(lancamentos.where((t) => t.cartao == null), mes);
    return (
      entra: somar(fora, entrada: true),
      sai:
          somar(fora, entrada: false) +
          faturas.where((f) => f.mes == mes).fold(0, (s, f) => s + f.centavos),
    );
  }

  Map<String, dynamic> paraMapa() => {
    'fold': 1,
    'cartoes': [for (final c in cartoes) c.paraMapa()],
    'lancamentos': [for (final t in lancamentos) t.paraMapa()..remove('id')],
    'faturas': [
      for (final f in faturas)
        {'cartao': f.cartao, 'mes': diaIso(f.mes), 'centavos': f.centavos},
    ],
    'nomes': nomes.toList(),
  };

  factory Plano.deMapa(Map<String, dynamic> m) {
    List<Map<String, dynamic>> parte(String nome) => (m[nome] as List).cast();
    return Plano(
      parte('cartoes').map(CartaoDeCredito.deMapa).toList(),
      parte('lancamentos').map(Transacao.deMapa).toList(),
      [
        for (final f in parte('faturas'))
          (
            cartao: f['cartao'] as String,
            mes: DateTime.parse(f['mes'] as String),
            centavos: f['centavos'] as int,
          ),
      ],
      (m['nomes'] as List).cast<String>().toSet(),
    );
  }

  // Esta linha da carteira veio desta planilha? Tudo o que é importado tem
  // código da versão 5, então o que a pessoa digitou nunca entra aqui.
  bool trouxe(Transacao t) =>
      t.codigo[14] == '5' && nomes.contains(simplificar(t.descricao));
}

// Null quando o arquivo não é uma planilha com cartões, nem um .json do Fold.
Plano? lerPlano(List<int> bytes, DateTime hoje) {
  if (bytes.isNotEmpty && bytes.first == 0x7b) {
    try {
      final mapa = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      return mapa['fold'] == 1 ? Plano.deMapa(mapa) : null;
    } catch (_) {
      return null;
    }
  }
  final abas = abrirPlanilha(bytes);
  for (final tabela in abas.values) {
    final linhas = linhasPorMes(tabela, hoje);
    if (linhas.any((l) => _ehCartao(l) && l.valor > 0)) {
      return _montar(linhas, abas);
    }
  }
  return null;
}

bool _ehCartao(Linha l) =>
    RegExp(r'\bcart(ao|oes)\b').hasMatch(simplificar(l.tipo)) && !ehConta(l);

Plano _montar(List<Linha> linhas, Map<String, Tabela> abas) {
  final cartoes = <String, CartaoDeCredito>{};
  final lancamentos = <Transacao>[];
  final faturas = <TotalDaFatura>[];
  final nomes = <String>{};
  final vezes = <String, int>{};
  for (final l in linhas) {
    final nome = limparNome(l.descricao);
    nomes.add(simplificar(nome));
    if (l.valor == 0 || ehConta(l)) continue;
    final mes = mesDe(l.data);
    if (_ehCartao(l)) {
      final cartao = cartoes[nome] ??= _cartao(nome, l.data.day, abas);
      faturas.add((cartao: cartao.codigo, mes: mes, centavos: l.valor.abs()));
      nomes.add(simplificar(nomeDaFatura(mes)));
      continue;
    }
    final entrou = ehEntrada(l);
    // Duas linhas "Outras entradas" no mesmo mês são duas.
    final chave = 'plano|$nome|${diaIso(mes)}';
    final n = vezes[chave] = (vezes[chave] ?? 0) + 1;
    lancamentos.add(
      Transacao(
        codigo: codigoDe('$chave|$n'),
        descricao: nome,
        centavos: l.valor.abs(),
        ehEntrada: entrou,
        categoria: entrou && simplificar(nome).contains('reembolso')
            ? 'Reembolso'
            : adivinharCategoria(nome, const [], ehEntrada: entrou),
        data: l.data,
      ),
    );
  }
  return Plano(cartoes.values.toList(), lancamentos, faturas, nomes);
}

String nomeDaFatura(DateTime mes) => 'Fatura de ${nomeDoMes(mes)}';

// Se o cartão tem uma aba só dele, ela diz o limite e o que já foi pago.
CartaoDeCredito _cartao(String nome, int vencimento, Map<String, Tabela> abas) {
  final aba = abas.entries
      .where((a) => simplificar(a.key) == simplificar(nome))
      .firstOrNull
      ?.value;
  int? limite;
  final pagas = <DateTime>{};
  var cMes = -1, cPago = -1;
  for (final (i, linha) in (aba ?? const <List<String>>[]).indexed) {
    final celulas = linha.map(simplificar).toList();
    final cLimite = celulas.indexWhere((c) => c.startsWith('limite'));
    if (cLimite >= 0 && i + 1 < aba!.length && cLimite < aba[i + 1].length) {
      limite ??= lerValor(aba[i + 1][cLimite]);
    }
    if (celulas.contains('mes') && celulas.contains('pagamento')) {
      cMes = celulas.indexOf('mes');
      cPago = celulas.indexOf('pagamento');
    } else if (cPago >= 0 && cPago < linha.length && celulas[cPago] == 'pago') {
      if (lerData(linha[cMes]) case final mes?) pagas.add(mesDe(mes));
    }
  }
  final banco = bancos.entries
      .where((b) => simplificar(nome).contains(simplificar(b.value.nome)))
      .firstOrNull;
  return CartaoDeCredito(
    codigo: codigoDe('cartao|${simplificar(nome)}'),
    nome: nome,
    banco: banco?.key,
    bandeira: banco?.value.bandeira,
    // A planilha só diz quando vence. O comum é fechar uma semana antes; dá
    // para acertar no cartão.
    fechamento: (vencimento - 8) % 30 + 1,
    vencimento: vencimento,
    limite: limite,
    pagas: pagas,
  );
}

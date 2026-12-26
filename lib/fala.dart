// =====================================================================
// fala.dart: entende o que a pessoa disse (ou escreveu) para o Fold.
// "gastei trinta na padaria", "posso comprar um tênis de 200?", "quanto
// gastei com mercado?". Só regra: ouvir é trabalho do Android (aparelho.dart).
// =====================================================================

import 'extrato.dart';
import 'planejamento.dart';
import 'simulador.dart';
import 'transacao.dart';

sealed class Pedido {}

class Lancar extends Pedido {
  final Frase frase;
  final String? cartao; // "no Nubank"
  Lancar(this.frase, [this.cartao]);
}

class Comprar extends Pedido {
  final int centavos, vezes;
  Comprar(this.centavos, this.vezes);
}

class Responder extends Pedido {
  final String titulo, detalhe;
  Responder(this.titulo, [this.detalhe = '']);
}

// ------------------------------ NÚMEROS ------------------------------

const _numeros = {
  'zero': 0, 'um': 1, 'uma': 1, 'dois': 2, 'duas': 2, 'tres': 3, //
  'quatro': 4, 'cinco': 5, 'seis': 6, 'sete': 7, 'oito': 8, 'nove': 9,
  'dez': 10, 'onze': 11, 'doze': 12, 'treze': 13, 'quatorze': 14,
  'catorze': 14, 'quinze': 15, 'dezesseis': 16, 'dezessete': 17,
  'dezoito': 18, 'dezenove': 19, 'vinte': 20, 'trinta': 30, 'quarenta': 40,
  'cinquenta': 50, 'sessenta': 60, 'setenta': 70, 'oitenta': 80,
  'noventa': 90, 'cem': 100, 'cento': 100, 'duzentos': 200, 'trezentos': 300,
  'quatrocentos': 400, 'quinhentos': 500, 'seiscentos': 600,
  'setecentos': 700, 'oitocentos': 800, 'novecentos': 900,
};

// "trinta e dois reais e cinquenta centavos" vira "32,50 reais". Quem escreve
// os números é o reconhecimento de voz, ora por extenso, ora em algarismos.
String trocarNumeros(String texto) {
  final palavras = texto.trim().split(RegExp(r'\s+'));
  final saida = <String>[];
  for (var i = 0; i < palavras.length;) {
    final (valor, fim) = _lerNumero(palavras, i);
    // "um café" não é o número 1; "um real" e "mil" são.
    final sozinho = fim == i + 1 && valor == 1;
    final depois = fim < palavras.length ? simplificar(palavras[fim]) : '';
    if (valor == null ||
        sozinho && !RegExp(r'^(real|reais|vez|x)$').hasMatch(depois)) {
      saida.add(palavras[i++]);
      continue;
    }
    saida.add('$valor');
    i = fim;
  }
  return saida
      .join(' ')
      .replaceAllMapped(
        RegExp(
          r'(\d+) rea(?:l|is) (?:e )?(\d{1,2})(?: centavos?)?(?=\s|$)',
          caseSensitive: false,
        ),
        (m) => '${m[1]},${m[2]!.padLeft(2, '0')} reais',
      )
      .replaceAllMapped(
        RegExp(r'(?<![\d,.])(\d{1,2}) centavos?', caseSensitive: false),
        (m) => '0,${m[1]!.padLeft(2, '0')}',
      );
}

// O número que começa na posição [i], e onde ele termina.
(int?, int) _lerNumero(List<String> palavras, int i) {
  var total = 0, parte = 0, fim = i;
  int? anterior; // o último valor somado: "vinte dois" junta, "dois três" não
  for (var j = i; j < palavras.length; j++) {
    final p = simplificar(palavras[j]);
    if (p == 'e' && fim == j && j > i) continue;
    if (p == 'mil' && total == 0) {
      total = (parte == 0 ? 1 : parte) * 1000;
      parte = 0;
      anterior = 1000;
    } else if (_numeros[p] case final n?) {
      if (anterior != null && (n == 0 || _casa(n) >= _casa(anterior))) break;
      parte += n;
      anterior = n;
    } else {
      break;
    }
    fim = j + 1;
  }
  return fim == i ? (null, i) : (total + parte, fim);
}

// De 10 a 19 ocupa a dezena e a unidade: nada se junta depois.
int _casa(int n) => n >= 1000
    ? 4
    : n >= 100
    ? 3
    : n >= 20
    ? 2
    : 1;

// ------------------------------ PEDIDOS ------------------------------

// Devolve null quando não entendeu.
Pedido? entender(
  String falado,
  Simulador simulador,
  List<Transacao> lista,
  DateTime hoje,
) {
  final texto = trocarNumeros(falado.replaceAll('?', ' ').trim());
  final simples = simplificar(texto);
  bool tem(String padrao) => RegExp(padrao).hasMatch(simples);

  if (tem(
    r'\b(posso|consigo|da para|da pra|dava|cabe|vale a pena|e se)\b.*\b(comprar?|levar|pagar|cabe)\b.*\d',
  )) {
    final frase = lerFrase(texto, hoje);
    if (frase != null) return Comprar(frase.centavos, frase.vezes);
  }
  final pergunta = tem(r'\b(quanto|quantos|qual|quem|sobra|sobrou)\b');
  if (pergunta) return _responder(simples, simulador, lista, hoje);
  final (semCartao, cartao) = _tirarCartao(texto, simulador.panorama.cartoes);
  final frase = lerFrase(semCartao, hoje);
  return frase == null ? null : Lancar(frase, cartao);
}

// "30 na padaria no Nubank" ou, para quem só tem um, "no cartão".
(String, String?) _tirarCartao(String texto, List<CartaoDeCredito> cartoes) {
  for (final c in cartoes) {
    for (final nome in [c.nome, if (cartoes.length == 1) 'cartão']) {
      final achado = RegExp(
        '\\s(?:no|na|com o|do)\\s(?:cart[ãa]o\\s)?(?:de cr[ée]dito\\s)?${RegExp.escape(nome)}(?: de cr[ée]dito)?(?=\\s|\$)',
        caseSensitive: false,
      ).firstMatch(texto);
      if (achado != null) {
        return (texto.replaceRange(achado.start, achado.end, ''), c.codigo);
      }
    }
  }
  return (texto, null);
}

Pedido? _responder(
  String simples,
  Simulador simulador,
  List<Transacao> lista,
  DateTime hoje,
) {
  bool tem(String padrao) => RegExp(padrao).hasMatch(simples);
  final panorama = simulador.panorama;

  if (tem(r'\bdev(e|em|endo)\b')) {
    final devem = dividas(lista, mesDe(hoje));
    final quem = devem
        .where((d) => simples.contains(simplificar(d.nome)))
        .firstOrNull;
    if (quem != null) {
      return Responder('${quem.nome} deve ${formatarDinheiro(quem.total)}');
    }
    return devem.isEmpty
        ? Responder('Ninguém deve nada a você')
        : Responder(
            'Devem ${formatarDinheiro(devem.fold(0, (s, d) => s + d.total))} a você',
            [
              for (final d in devem.take(3))
                '${d.nome}: ${formatarDinheiro(d.total)}',
            ].join(' · '),
          );
  }
  if (tem(r'\b(aguento|dura|sem renda|sem trabalhar)\b')) {
    final a = simulador.aguenta;
    return Responder(
      descreverMeses(a.meses),
      'Sem entrar mais nada, gastando ${formatarDinheiro(a.porMes)} por mês',
    );
  }
  if (tem(r'\b(posso gastar|livre|sobra|sobrou)\b')) {
    final livre = simulador.livre;
    return Responder(
      'Hoje dá para gastar ${formatarDinheiro(livre.hoje)}',
      livre.gastoHoje > 0
          ? 'Você já gastou ${formatarDinheiro(livre.gastoHoje)} hoje'
          : 'É o que cabe por dia até o fim de ${nomeDoMes(livre.mes)}',
    );
  }
  if (tem(r'\b(gastei|gasto|gastos|foi|paguei)\b')) {
    return _gasto(simples, lista, hoje);
  }
  if (tem(r'\b(tenho|saldo|conta)\b')) {
    return Responder(
      'Você tem ${formatarDinheiro(panorama.saldoHoje)}',
      'É o saldo de hoje, com o que está nas metas',
    );
  }
  return null;
}

Pedido _gasto(String simples, List<Transacao> lista, DateTime hoje) {
  final passado = simples.contains('mes passado');
  final mes = somarMeses(mesDe(hoje), passado ? -1 : 0);
  final ontem = DateTime(hoje.year, hoje.month, hoje.day - 1);
  final (quando, doPeriodo) = RegExp(r'\bhoje\b').hasMatch(simples)
      ? ('hoje', lista.where((t) => mesmoDia(t.data, hoje)))
      : RegExp(r'\bontem\b').hasMatch(simples)
      ? ('ontem', lista.where((t) => mesmoDia(t.data, ontem)))
      : ('em ${nomeDoMes(mes)}', doMes(lista, mes));
  final gastos = doPeriodo.where((t) => !t.ehEntrada).toList();
  // O que vem depois de "com", "no" ou "em": uma categoria ou um lugar.
  final assunto = RegExp(r'\b(?:com|em|no|na|de|do|da)\s+(.+)$')
      .firstMatch(
        simples.replaceAll(
          RegExp(
            r'\b(?:hoje|ontem|(?:n?esse|n?este|no|em)?\s*mes(?: passado)?)\b',
          ),
          ' ',
        ),
      )?[1]
      ?.trim();
  if (assunto == null || assunto.isEmpty) {
    return Responder(
      'Você gastou ${formatarDinheiro(somar(gastos, entrada: false))} $quando',
      porCategoria(gastos)
          .take(3)
          .map((c) => '${c.key}: ${formatarDinheiro(c.value)}')
          .join(' · '),
    );
  }
  final achados = gastos
      .where(
        (t) =>
            simplificar(t.descricao).contains(assunto) ||
            simplificar(t.categoria) == assunto,
      )
      .toList();
  final nome = assunto[0].toUpperCase() + assunto.substring(1);
  return Responder(
    '$nome: ${formatarDinheiro(somar(achados, entrada: false))} $quando',
    switch (achados.length) {
      0 => 'Não achei nenhum gasto com esse nome',
      1 => '1 lançamento',
      final n => '$n lançamentos',
    },
  );
}

String descreverMeses(int meses) => switch (meses) {
  0 => 'Não chega ao mês que vem',
  1 => 'Dura mais 1 mês',
  Simulador.maximoDeMeses => 'Dura mais de 2 anos',
  _ => 'Dura mais $meses meses',
};

// ----------------------------- ETIQUETA ------------------------------

// Um pedaço de texto que a câmera leu, com a altura da letra.
typedef Lido = ({String texto, double altura});

// Na etiqueta o preço é o que está escrito maior. Devolve null sem preço.
({int centavos, int vezes})? lerEtiqueta(List<Lido> linhas) {
  final completo = RegExp(
    r'(?<![\d.,])(\d{1,3}(?:\.\d{3})+|\d{1,5})\s?,\s?(\d{2})(?!\d)',
  );
  final parcela = RegExp(
    r'(\d{1,2})\s*x\s*(?:de|r\$|\d)',
    caseSensitive: false,
  );
  // Preço do quilo e de antes não são o que se paga.
  final naoEh = RegExp(
    r'\b(kg|quilo|100\s?g|litro|cada|antes|de:)|economize',
    caseSensitive: false,
  );
  int valor(String inteiro, String centavos) =>
      int.parse(inteiro.replaceAll('.', '')) * 100 + int.parse(centavos);

  final precos = <({int centavos, double altura, bool duvida})>[];
  for (final l in linhas) {
    for (final m in completo.allMatches(l.texto)) {
      precos.add((
        centavos: valor(m[1]!, m[2]!),
        altura: l.altura,
        duvida: naoEh.hasMatch(l.texto) || parcela.hasMatch(l.texto),
      ));
    }
  }
  // "19" gigante com um "90" pequeno ao lado: a câmera lê em dois pedaços.
  final inteiros = [
    for (final l in linhas)
      if (RegExp(
            r'^\s*(?:R\$)?\s*(\d{1,3}(?:\.\d{3})+|\d{1,5})\s*,?\s*$',
          ).firstMatch(l.texto)
          case final m?)
        (texto: m[1]!, altura: l.altura, comR: l.texto.contains(r'R$')),
  ]..sort((a, b) => b.altura.compareTo(a.altura));
  final centavos = linhas
      .map((l) => RegExp(r'^\s*,?\s*(\d{2})\s*$').firstMatch(l.texto)?[1])
      .nonNulls
      .toList();
  if (inteiros.firstOrNull case final i?) {
    final resto = centavos.where((c) => c != i.texto).firstOrNull;
    if (resto != null || i.comR) {
      precos.add((
        centavos: valor(i.texto, resto ?? '00'),
        altura: i.altura,
        duvida: false,
      ));
    }
  }
  if (precos.isEmpty) return null;
  precos.sort((a, b) {
    if (a.duvida != b.duvida) return a.duvida ? 1 : -1;
    return b.altura.compareTo(a.altura);
  });
  final melhor = precos.first;
  if (melhor.centavos == 0) return null;
  // Só achou "10x de 49,90": o preço é a soma das parcelas.
  final vezes = !melhor.duvida
      ? 1
      : linhas
                .where((l) => completo.hasMatch(l.texto))
                .map((l) => parcela.firstMatch(l.texto)?[1])
                .nonNulls
                .map(int.parse)
                .firstOrNull ??
            1;
  return (
    centavos: melhor.centavos * vezes,
    vezes: vezes.clamp(1, Simulador.maximoDeVezes),
  );
}

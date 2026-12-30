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
  // Tem cartão cadastrado e ela não disse de onde saiu: só salva depois de ela
  // escolher, como no lançamento normal.
  final bool perguntar;
  Lancar(this.frase, {this.cartao, this.perguntar = false});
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
  final palavras = texto
      .trim()
      .replaceAll(RegExp(r'R\$(?=\d)', caseSensitive: false), 'R\$ ')
      .replaceAllMapped(
        RegExp(r'(\d)mil\b', caseSensitive: false),
        (m) => '${m[1]} mil',
      )
      .split(RegExp(r'\s+'));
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
        RegExp(
          r'(?<![\d.,/]|entre |dia )(\d+) e (\d{1,2})( centavos?)?(?=\s|$)'
          r'(?! *(?:x|vez|vezes|parcelas)\b)',
          caseSensitive: false,
        ),
        // "25 e 90" é 25,90; "200 e 50" é 250; "2 e 3" são dois números.
        (m) => m[3] == null && m[2]!.length < 2
            ? m[0]!
            : m[3] == null && m[1]!.endsWith('00')
            ? '${int.parse(m[1]!) + int.parse(m[2]!)}'
            : '${m[1]},${m[2]!.padLeft(2, '0')}',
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
  (int, int)? semDezena; // "dois mil e cinquenta": até o "mil"
  String em(int j) => j < palavras.length ? simplificar(palavras[j]) : '';
  for (var j = i; j < palavras.length; j++) {
    final p = em(j);
    if (p == 'e' && fim == j && j > i) continue;
    // "dois mil 10 vezes" são dois números.
    if (j > i && RegExp(r'^(x|vez|vezes|parcelas)$').hasMatch(em(j + 1))) break;
    if (p == 'mil' && total == 0 && em(j + 1) != 'folhas') {
      total = (parte == 0 ? 1 : parte) * 1000;
      parte = 0;
      anterior = 1000;
    } else if (j == i && em(j + 1) == 'mil' && em(j + 2) != 'folhas') {
      // "2 mil", "1,5 mil": o algarismo e a palavra são um número só.
      final n = _numeros[p] ?? _algarismo(p);
      if (n == null || n == 0) break;
      total = (n * 1000).round();
      anterior = 1000;
      j++;
    } else if (_numeros[p] ??
            // Solto, o algarismo já está escrito. Depois de "mil" ele soma.
            (anterior != null && anterior >= 100 ? int.tryParse(p) : null)
        case final n?) {
      if (anterior != null && (n == 0 || _casa(n) >= _casa(anterior))) break;
      if (total > 0 && n < 100 && _casa(anterior!) > 2) {
        semDezena = (total + parte, fim);
      }
      parte += n;
      anterior = n;
    } else {
      break;
    }
    fim = j + 1;
  }
  // "Dois mil e cinquenta centavos" são R$ 2.000,50.
  if (semDezena != null && em(fim).startsWith('centavo')) return semDezena;
  return fim == i ? (null, i) : (total + parte, fim);
}

double? _algarismo(String p) => RegExp(r'^\d{1,3}([.,]\d{1,2})?$').hasMatch(p)
    ? double.parse(p.replaceAll(',', '.'))
    : null;

// De 10 a 19 ocupa a dezena e a unidade: nada se junta depois.
int _casa(int n) => n >= 1000
    ? 4
    : n >= 100
    ? 3
    : n >= 20
    ? 2
    : 1;

// ------------------------------ PEDIDOS ------------------------------

// Devolve null quando não entendeu. [valor] é o que a pessoa escolheu quando
// a frase tinha mais de um número possível.
Pedido? entender(
  String falado,
  Simulador simulador,
  List<Transacao> lista,
  DateTime hoje, {
  int? valor,
}) {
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
  final cartoes = simulador.panorama.cartoes;
  final (texto: semCartao, :cartao, :naHora) = _deOndeSaiu(texto, cartoes);
  final frase = lerFrase(semCartao, hoje, valor: valor);
  if (frase == null) return null;
  // "Recebi 50 no Nubank" pode ser a conta ou um estorno na fatura: pergunta.
  final qual = frase.ehEntrada ? null : cartao;
  return Lancar(
    frase,
    cartao: qual,
    perguntar: cartoes.isNotEmpty && !naHora && qual == null,
  );
}

// "30 na padaria no Nubank", "no pix" ou, para quem só tem um, "no cartão".
// Devolve também a frase sem esse pedaço, que não faz parte do nome do gasto.
({String texto, String? cartao, bool naHora}) _deOndeSaiu(
  String texto,
  List<CartaoDeCredito> cartoes,
) {
  var resto = texto;
  bool tirar(String padrao) {
    final m = RegExp(
      '\\s(?:no|na|com o|com|do|em|por|via|pelo)\\s(?:$padrao)(?=\\s|\$)',
      caseSensitive: false,
    ).firstMatch(resto);
    if (m != null) resto = resto.replaceRange(m.start, m.end, '');
    return m != null;
  }

  final naHora =
      tirar('(?:cart[ãa]o (?:de|no) )?(?:pix|d[ée]bito|dinheiro)') ||
      RegExp(r'\b(pix|debito)\b').hasMatch(simplificar(texto));
  String? cartao;
  // Do nome maior para o menor: "Nubank Ultra" não é o "Nubank".
  final porNome = [...cartoes]
    ..sort((a, b) => b.nome.length.compareTo(a.nome.length));
  for (final c in porNome) {
    if (tirar(
      '(?:cart[ãa]o )?(?:de cr[ée]dito )?${RegExp.escape(c.nome)}(?: de cr[ée]dito)?',
    )) {
      final xaras = cartoes.where(
        (x) => simplificar(x.nome) == simplificar(c.nome),
      );
      cartao = xaras.length == 1 ? c.codigo : null;
      break;
    }
  }
  if (tirar('cart[ãa]o(?: de cr[ée]dito)?|cr[ée]dito') && cartoes.length == 1) {
    cartao ??= cartoes.single.codigo;
  }
  return (texto: resto, cartao: naHora ? null : cartao, naHora: naHora);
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
    if (!simulador.sabe) return _naoSei(simulador.falta!);
    final a = simulador.aguenta;
    return Responder(
      descreverMeses(a.meses),
      'Sem entrar mais nada, gastando ${formatarDinheiro(a.porMes)} por mês',
    );
  }
  if (tem(r'\b(posso gastar|livre|sobra|sobrou)\b')) {
    final livre = simulador.livre;
    if (!simulador.sabe && livre.total > 0) return _naoSei(simulador.falta!);
    return Responder(
      'Hoje dá para gastar ${formatarDinheiro(livre.hoje)}',
      livre.gastoHoje > 0
          ? 'Você já gastou ${formatarDinheiro(livre.gastoHoje)} hoje'
          : 'É o que cabe por dia até o fim de ${nomeDoMes(livre.mes)}',
    );
  }
  if (tem(r'\b(gastei|gasto|gastos|foi|paguei)\b')) {
    return _gasto(simples, lista, panorama);
  }
  if (tem(r'\b(tenho|saldo|conta)\b')) {
    return Responder(
      'Você tem ${formatarDinheiro(panorama.saldoHoje)}',
      'É o saldo de hoje, com o que está nas metas',
    );
  }
  return null;
}

Responder _naoSei(Falta falta) => Responder(
  'Ainda não sei dizer',
  falta == Falta.saldo
      ? 'Falta o seu saldo de hoje. Informe no Início.'
      : 'Falta quanto você gasta por mês. Informe no Início.',
);

// "Esse mês" soma como as telas; "hoje" e "ontem" é o que ela comprou no dia.
Pedido _gasto(String simples, List<Transacao> lista, Panorama panorama) {
  final hoje = panorama.hoje;
  final passado = simples.contains('mes passado');
  final mes = somarMeses(mesDe(hoje), passado ? -1 : 0);
  final ontem = DateTime(hoje.year, hoje.month, hoje.day - 1);
  final (quando, doPeriodo) = RegExp(r'\bhoje\b').hasMatch(simples)
      ? ('hoje', lista.where((t) => mesmoDia(t.data, hoje)))
      : RegExp(r'\bontem\b').hasMatch(simples)
      ? ('ontem', lista.where((t) => mesmoDia(t.data, ontem)))
      : ('em ${nomeDoMes(mes)}', panorama.gastosDoMes(mes));
  final gastos = doPeriodo
      .where((t) => !t.ehEntrada && t.descricao != nomeDoAcerto)
      .toList();
  final doMes = !const ['hoje', 'ontem'].contains(quando);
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
      'Você gastou ${formatarDinheiro(doMes ? panorama.movimento(mes).saiu : somar(gastos, entrada: false))} $quando',
      (doMes ? panorama.porCategoria(mes) : porCategoria(gastos))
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

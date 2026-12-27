// =====================================================================
// extrato.dart: entende o que vem de fora do app.
//  - o extrato do banco, em OFX ou CSV;
//  - uma frase como "mercado 32,50 ontem".
// Também adivinha a categoria. Tudo acontece no aparelho: nenhum extrato é
// enviado para lugar algum para ser lido.
// =====================================================================

import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'planejamento.dart';
import 'transacao.dart';

class LinhaDoExtrato {
  final String codigo, descricao;
  final int centavos;
  final bool ehEntrada;
  final DateTime data;
  final String categoria; // o que a planilha dizia, ou vazio
  LinhaDoExtrato(
    this.codigo,
    this.descricao,
    this.centavos,
    this.data, {
    required this.ehEntrada,
    this.categoria = '',
  });
}

class Extrato {
  final List<LinhaDoExtrato> linhas;
  final bool ehCartao; // é uma fatura de cartão, não uma conta
  Extrato(this.linhas, {required this.ehCartao});
}

// ------------------------------ LEITURA ------------------------------

// Devolve null quando o arquivo não é um extrato que dê para entender.
Extrato? lerExtrato(List<int> bytes) {
  final texto = lerTexto(bytes);
  final extrato = texto.contains('<OFX>') ? _lerOfx(texto) : _lerCsv(texto);
  return extrato == null || extrato.linhas.isEmpty ? null : extrato;
}

String lerTexto(List<int> bytes) {
  String texto;
  try {
    texto = utf8.decode(bytes);
  } on FormatException {
    texto = latin1.decode(bytes); // muitos bancos ainda usam o formato antigo
  }
  return texto.replaceFirst('\uFEFF', '');
}

typedef Bruta = ({
  DateTime? data,
  int? valor,
  String descricao,
  String categoria,
  String id,
});

Extrato montarExtrato(
  Iterable<Bruta> brutas, {
  required bool ehCartao,
  String conta = '',
}) {
  // Dois cafés iguais no mesmo dia são dois lançamentos: o contador separa.
  final vezes = <String, int>{};
  final linhas = <LinhaDoExtrato>[];
  for (final b in brutas) {
    final (:data, :valor, :descricao, :categoria, :id) = b;
    if (data == null || valor == null || valor == 0) continue;
    final chave = '$conta|$id|${diaIso(data)}|$valor|$descricao';
    final n = vezes[chave] = (vezes[chave] ?? 0) + 1;
    linhas.add(
      LinhaDoExtrato(
        codigoDe('$chave|$n'),
        limparNome(descricao),
        valor.abs(),
        data,
        ehEntrada: valor > 0,
        categoria: categoria,
      ),
    );
  }
  return Extrato(linhas, ehCartao: ehCartao);
}

// O mesmo texto dá sempre o mesmo código (UUID versão 5). Por isso importar
// o mesmo extrato duas vezes, até em aparelhos diferentes, não duplica nada.
String codigoDe(String texto) {
  final b = sha1.convert(utf8.encode('fold:$texto')).bytes.sublist(0, 16);
  b[6] = b[6] & 0x0f | 0x50;
  b[8] = b[8] & 0x3f | 0x80;
  final h = b.map((n) => n.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}

// "Transferência enviada pelo Pix - ANA - •••.123.456-•• - BANCO" vira
// "Transferência enviada pelo Pix - ANA": sem CPF nem número de conta.
String limparNome(String texto) {
  final partes = texto.trim().split(RegExp(r'\s+-\s+')).take(2).join(' - ');
  final limpo = partes.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (limpo.isEmpty) return 'Sem descrição';
  return limpo.length <= 60 ? limpo : limpo.substring(0, 60).trim();
}

Extrato _lerOfx(String texto) {
  String campo(String bloco, String nome) =>
      (RegExp('<$nome>([^<\r\n]*)').firstMatch(bloco)?[1] ?? '')
          .replaceAll('&amp;', '&')
          .replaceAll('&lt;', '<')
          .replaceAll('&gt;', '>')
          .trim();
  return montarExtrato(
    texto.split('<STMTTRN>').skip(1).map((resto) {
      final bloco = resto.split('</STMTTRN>').first;
      final dia = campo(bloco, 'DTPOSTED');
      final memo = campo(bloco, 'MEMO');
      return (
        data: dia.length < 8
            ? null
            : lerData(
                '${dia.substring(0, 4)}-${dia.substring(4, 6)}-${dia.substring(6, 8)}',
              ),
        valor: lerValor(campo(bloco, 'TRNAMT')),
        descricao: memo.isEmpty ? campo(bloco, 'NAME') : memo,
        categoria: '',
        id: campo(bloco, 'FITID'),
      );
    }),
    ehCartao: texto.contains('<CCSTMTRS>'),
    conta: campo(texto, 'ACCTID'),
  );
}

Extrato? _lerCsv(String texto) {
  final tabela = separarCsv(texto);
  int coluna(List<String> linha, Pattern nome) =>
      linha.indexWhere((c) => simplificar(c).startsWith(nome));

  // Alguns bancos escrevem nome e agência antes da tabela.
  final topo = tabela.indexWhere(
    (l) =>
        coluna(l, RegExp('data|date')) >= 0 &&
        coluna(l, RegExp('valor|amount|credito|debito')) >= 0,
  );
  if (topo < 0) return null;
  final nomes = tabela[topo];
  final cData = coluna(nomes, RegExp('data|date'));
  final cValor = coluna(nomes, RegExp('valor|amount'));
  final cCredito = coluna(nomes, 'credito');
  final cDebito = coluna(nomes, 'debito');
  final cId = coluna(nomes, 'identificador');
  final cTexto = coluna(
    nomes,
    RegExp('descricao|historico|title|estabelecimento|lancamento|detalhe'),
  );
  // A fatura do Nubank (date,title,amount) traz as compras como positivas.
  final ehCartao =
      coluna(nomes, 'amount') >= 0 || coluna(nomes, 'estabelecimento') >= 0;
  final sinal = ehCartao ? -1 : 1;

  return montarExtrato(
    tabela.skip(topo + 1).map((l) {
      String celula(int c) => c >= 0 && c < l.length ? l[c].trim() : '';
      final credito = lerValor(celula(cCredito))?.abs();
      final debito = lerValor(celula(cDebito))?.abs();
      final valor = cValor >= 0
          ? lerValor(celula(cValor))
          : (credito ?? 0) - (debito ?? 0);
      return (
        data: lerData(celula(cData)),
        valor: valor == null ? null : valor * sinal,
        descricao: celula(cTexto),
        categoria: '',
        id: celula(cId),
      );
    }),
    ehCartao: ehCartao,
  );
}

// CSV de verdade: o separador pode aparecer dentro de aspas.
List<List<String>> separarCsv(String texto) {
  final primeiras = texto.split('\n').take(20).join();
  final separador = ';'.allMatches(primeiras).length >= 2 ? ';' : ',';
  final linhas = <List<String>>[];
  var linha = <String>[];
  final celula = StringBuffer();
  var entreAspas = false;
  void fechar() {
    linha.add(celula.toString());
    celula.clear();
  }

  for (var i = 0; i < texto.length; i++) {
    final c = texto[i];
    if (c == '"') {
      if (entreAspas && i + 1 < texto.length && texto[i + 1] == '"') {
        celula.write('"');
        i++;
      } else {
        entreAspas = !entreAspas;
      }
    } else if (!entreAspas && c == separador) {
      fechar();
    } else if (!entreAspas && c == '\n') {
      fechar();
      linhas.add(linha);
      linha = [];
    } else if (c != '\r') {
      celula.write(c);
    }
  }
  fechar();
  return linhas..add(linha);
}

DateTime? lerData(String texto) {
  final iso = RegExp(r'^(\d{4})-(\d\d)-(\d\d)').firstMatch(texto);
  final br = RegExp(r'^(\d\d?)[/.-](\d\d?)[/.-](\d{4}|\d\d)').firstMatch(texto);
  final (ano, mes, dia) = iso != null
      ? (int.parse(iso[1]!), int.parse(iso[2]!), int.parse(iso[3]!))
      : br != null
      ? (int.parse(br[3]!), int.parse(br[2]!), int.parse(br[1]!))
      : (0, 0, 0);
  if (mes < 1 || mes > 12 || dia < 1 || dia > 31) return null;
  return DateTime(ano < 100 ? 2000 + ano : ano, mes, dia, 12);
}

// "-1.234,56", "R$ 32,50" ou "-12.34" em centavos.
int? lerValor(String texto) {
  var t = texto.replaceAll(RegExp(r'[R$\s+]'), '').replaceAll('−', '-');
  if (t.contains(',')) {
    // O que vier por último separa os centavos: 1.234,56 ou 1,234.56.
    t = t.lastIndexOf(',') > t.lastIndexOf('.')
        ? t.replaceAll('.', '').replaceAll(',', '.')
        : t.replaceAll(',', '');
  }
  final valor = double.tryParse(t);
  return valor == null ? null : (valor * 100).round();
}

// ----------------------------- CONFERÊNCIA ---------------------------

enum Motivo { novo, parecido, faturaDoCartao }

class ItemParaImportar {
  final LinhaDoExtrato linha;
  final Motivo motivo;
  final Fixa? fixa; // esta linha é o pagamento de uma conta fixa
  String categoria;
  bool marcado;
  bool trabalho = false; // do negócio
  ItemParaImportar(this.linha, this.motivo, this.categoria, {this.fixa})
    : marcado = motivo == Motivo.novo;

  Transacao paraTransacao([String? cartao]) => Transacao(
    codigo: fixa?.codigoEm(mesDe(linha.data)) ?? linha.codigo,
    descricao: linha.descricao,
    centavos: linha.centavos,
    ehEntrada: linha.ehEntrada,
    categoria: categoria,
    data: linha.data,
    cartao: cartao,
    trabalho: fixa?.trabalho ?? trabalho,
  );
}

// Tira o que já foi importado e desconfia do que parece repetido.
List<ItemParaImportar> conferir(Extrato extrato, Panorama panorama) {
  final lista = panorama.lista;
  final codigos = {for (final t in lista) t.codigo};
  final itens = <ItemParaImportar>[];
  final usadas = <String>{};
  for (final l in extrato.linhas) {
    if (codigos.contains(l.codigo)) continue;
    final parecido = lista.any(
      (t) =>
          t.centavos == l.centavos &&
          t.ehEntrada == l.ehEntrada &&
          t.data.difference(l.data).inHours.abs() <= 36,
    );
    // O extrato confirma a conta fixa: mesmo valor, perto do vencimento.
    final mes = mesDe(l.data);
    Fixa? fixa;
    for (final f in panorama.fixas) {
      if (f.centavos == l.centavos &&
          f.ehEntrada == l.ehEntrada &&
          f.valeEm(mes) &&
          !codigos.contains(f.codigoEm(mes)) &&
          f.vencimento(mes).difference(l.data).inDays.abs() <= 7 &&
          usadas.add(f.codigoEm(mes))) {
        fixa = f;
        break;
      }
    }
    final texto = simplificar(l.descricao);
    // A fatura paga já está no app, compra por compra. E, na fatura, a linha
    // "pagamento recebido" não é dinheiro novo.
    final daFatura = extrato.ehCartao
        ? l.ehEntrada && texto.contains('pagamento')
        : panorama.cartoes.isNotEmpty && texto.contains('fatura');
    itens.add(
      ItemParaImportar(
        l,
        daFatura
            ? Motivo.faturaDoCartao
            : parecido
            ? Motivo.parecido
            : Motivo.novo,
        fixa?.categoria ??
            adivinharCategoria(l.descricao, lista, ehEntrada: l.ehEntrada),
        fixa: fixa,
      ),
    );
  }
  return itens..sort((a, b) => b.linha.data.compareTo(a.linha.data));
}

// ----------------------------- CATEGORIA -----------------------------

// Minúsculas, sem acento: "Farmácia São João" vira "farmacia sao joao".
String simplificar(String texto) {
  const de = 'áàâãäéèêëíìîïóòôõöúùûüç', para = 'aaaaaeeeeiiiiooooouuuuc';
  return texto.trim().toLowerCase().split('').map((c) {
    final i = de.indexOf(c);
    return i < 0 ? c : para[i];
  }).join();
}

// Começos de palavra: "farmac" serve para farmácia e farmacêutico.
const _pistas = {
  'Alimentação':
      'mercado supermercado padaria pao lanche almoco jantar cafe ifood pizza hamburg restaurante acougue feira atacad assai carrefour comida sorvete acai bar lanchonete rappi hortifruti burger mcdonald',
  'Transporte':
      'uber 99app 99 onibus metro trem gasolina posto combustivel estacionamento pedagio passagem taxi bilhete cptm sptrans ipva oficina',
  'Moradia':
      'aluguel luz agua internet telefone celular condominio gas energia enel sabesp iptu vivo claro tim faxina movel',
  'Saúde':
      'farmac drogaria drogasil remedio medic dentista consulta exame academia hospital psicolog plano',
  'Lazer':
      'cinema netflix spotify show jogo steam bar viagem hotel ingresso disney youtube prime parque playstation xbox',
  'Estudos': 'curso livro faculdade escola udemy alura papelaria mensalidade',
  'Salário': 'salario pagamento folha adiantamento ferias',
  'Freela': 'freela site projeto cliente servico',
  'Presente': 'presente aniversario',
};

String adivinharCategoria(
  String descricao,
  Iterable<Transacao> lista, {
  required bool ehEntrada,
}) {
  // Números mudam a cada compra; o resto do nome não.
  String chave(String s) =>
      simplificar(s).replaceAll(RegExp(r'[^a-z]+'), ' ').trim();
  final procurada = chave(descricao);
  if (procurada.isEmpty) return 'Outros';
  // Primeiro, o que a própria pessoa escolheu da última vez.
  for (final t in lista) {
    if (t.ehEntrada == ehEntrada && chave(t.descricao) == procurada) {
      return t.categoria;
    }
  }
  final palavras = simplificar(descricao).split(RegExp('[^a-z0-9]+'));
  final possiveis = ehEntrada ? categoriasDeEntrada : categoriasDeGasto;
  for (final MapEntry(key: nome, value: pistas) in _pistas.entries) {
    if (!possiveis.contains(nome)) continue;
    for (final pista in pistas.split(' ')) {
      // Pista curta só vale inteira: "bar" não é "barbeiro".
      if (palavras.any(
        (p) => pista.length <= 4 ? p == pista : p.startsWith(pista),
      )) {
        return nome;
      }
    }
  }
  return 'Outros';
}

// Da casa ou do negócio? O que a pessoa disse da última vez neste lugar ou,
// num lugar novo, na última compra deste cartão. Null: não dá para saber.
bool? adivinharTrabalho(
  String descricao,
  Iterable<Transacao> lista, {
  required bool ehEntrada,
  String? cartao,
}) {
  String chave(String s) =>
      simplificar(s).replaceAll(RegExp('[^a-z]+'), ' ').trim();
  final procurada = chave(descricao);
  final doTipo = lista.where((t) => t.ehEntrada == ehEntrada && !t.ehRetirada);
  return doTipo
          .where((t) => procurada.isNotEmpty && chave(t.descricao) == procurada)
          .firstOrNull
          ?.trabalho ??
      doTipo
          .where((t) => cartao != null && t.cartao == cartao)
          .firstOrNull
          ?.trabalho;
}

// ------------------------------- FRASE -------------------------------

typedef Frase = ({
  String descricao,
  int centavos,
  bool ehEntrada,
  DateTime data,
  int vezes,
});

// "gastei 32,50 no mercado ontem", "tênis 300 em 3x", "recebi 500 do site".
// Devolve null se não achar um valor.
Frase? lerFrase(String texto, DateTime agora) {
  var resto = ' $texto ';
  RegExpMatch? tirar(String padrao) {
    final achado = RegExp(padrao, caseSensitive: false).firstMatch(resto);
    if (achado != null) {
      resto = resto.replaceRange(achado.start, achado.end, ' ');
    }
    return achado;
  }

  DateTime em(DateTime dia) =>
      DateTime(dia.year, dia.month, dia.day, agora.hour, agora.minute);
  var data = agora;
  if (tirar(r'\santeontem(?=\s)') != null) {
    data = DateTime(agora.year, agora.month, agora.day - 2, agora.hour);
  } else if (tirar(r'\sontem(?=\s)') != null) {
    data = DateTime(agora.year, agora.month, agora.day - 1, agora.hour);
  } else if (tirar(r'\s(?:no\s+)?dia\s+(\d{1,2})(?=\s)') case final m?) {
    final dia = int.parse(m[1]!);
    if (dia >= 1 && dia <= 31) {
      final mes = dia > agora.day ? somarMeses(mesDe(agora), -1) : mesDe(agora);
      data = em(diaNoMes(mes, dia));
    }
  } else {
    tirar(r'\shoje(?=\s)');
  }

  var vezes = 1;
  if (tirar(r'\s(?:em\s+)?(\d{1,2})\s*(?:x|vezes)(?=\s)') case final m?) {
    vezes = int.parse(m[1]!).clamp(1, 24);
  }
  final valor = tirar(
    r'\s(?:de\s+|por\s+)?(?:r\$\s*)?(\d{1,3}(?:\.\d{3})+(?:,\d{1,2})?|\d{1,7}(?:[.,]\d{1,2})?)(?:\s*(?:reais|real|conto|contos|pila))?(?=\s)',
  );
  final centavos = valor == null
      ? 0
      // "1.500" é mil e quinhentos; "15.50" é quinze e cinquenta.
      : lerValor(
          RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(valor[1]!)
              ? valor[1]!.replaceAll('.', '')
              : valor[1]!,
        )!;
  if (centavos == 0) return null;

  final ehEntrada =
      tirar(r'\s(?:recebi|ganhei|entrou|caiu)(?=\s)') != null ||
      RegExp(r'\bsalario\b').hasMatch(simplificar(resto));
  tirar(r'\s(?:gastei|paguei|comprei|torrei)(?=\s)');
  final descricao = resto
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .replaceFirst(
        RegExp(
          r'^(?:(?:no|na|nos|nas|em|com|de|do|da|um|uma|o|a)\s+)+',
          caseSensitive: false,
        ),
        '',
      )
      .replaceFirst(
        RegExp(r'\s+(?:no|na|em|com|de|do|da|por)$', caseSensitive: false),
        '',
      );
  return (
    descricao: descricao.isEmpty
        ? ''
        : descricao[0].toUpperCase() + descricao.substring(1),
    centavos: centavos,
    ehEntrada: ehEntrada,
    data: data,
    vezes: ehEntrada || centavos < vezes ? 1 : vezes,
  );
}

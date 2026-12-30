// =====================================================================
// extrato.dart: entende o que vem de fora do app.
//  - o extrato do banco, em OFX ou CSV;
//  - uma frase como "mercado 32,50 ontem".
// Também adivinha a categoria. Tudo acontece no aparelho: nenhum extrato é
// enviado para lugar algum para ser lido.
// =====================================================================

import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'fala.dart' show trocarNumeros;
import 'planejamento.dart';
import 'plano.dart' show veioDaPlanilha;
import 'transacao.dart';

class LinhaDoExtrato {
  final String codigo, descricao;
  final int centavos;
  final bool ehEntrada;
  final DateTime data;
  final String categoria; // o que a planilha dizia, ou vazio
  final int? antigo; // o que a versão 3.2 lia nesta linha, se era outra coisa
  // O arquivo diz "pendente" (true) ou "pago" (false). Null: quem diz é a data.
  final bool? pendente;
  LinhaDoExtrato(
    this.codigo,
    this.descricao,
    this.centavos,
    this.data, {
    required this.ehEntrada,
    this.categoria = '',
    this.antigo,
    this.pendente,
  });

  int get comSinal => ehEntrada ? centavos : -centavos;
}

class Extrato {
  final List<LinhaDoExtrato> linhas;
  final bool ehCartao; // é uma fatura de cartão, não uma conta
  // O arquivo não diz se o dinheiro entrou ou saiu: só a pessoa sabe.
  final bool duvida;
  final List<String> naoLidas; // linhas com data ou valor que não deu para ler
  final bool planilha; // foi a pessoa que anotou, e não o banco
  Extrato(
    this.linhas, {
    required this.ehCartao,
    this.duvida = false,
    this.naoLidas = const [],
    this.planilha = false,
  });

  // Mais entradas do que gastos: numa fatura, é sinal de lado trocado.
  bool get maisEntradas =>
      linhas.where((l) => l.ehEntrada).length * 2 > linhas.length;

  // O que a pessoa disse na tela sobre o arquivo. Com [trocar], o que entrou
  // passa a ter saído. O código não muda: importar de novo não duplica.
  Extrato como({required bool trocar, required bool ehCartao}) => Extrato(
    [
      for (final l in linhas)
        trocar
            ? LinhaDoExtrato(
                l.codigo,
                l.descricao,
                l.centavos,
                l.data,
                ehEntrada: !l.ehEntrada,
                categoria: l.categoria,
                antigo: l.antigo,
                pendente: l.pendente,
              )
            : l,
    ],
    ehCartao: ehCartao,
    naoLidas: naoLidas,
    planilha: planilha,
  );
}

// ------------------------------ LEITURA ------------------------------

// Como a versão 3.2 lia um valor. O código da linha sai dele: sem isso, a
// mesma linha importada de novo entraria ao lado da errada, somando em dobro.
int? lerComoAntes(String texto) {
  var t = texto.replaceAll(RegExp(r'[R$\s+]'), '').replaceAll('−', '-');
  if (t.contains(',')) {
    t = t.lastIndexOf(',') > t.lastIndexOf('.')
        ? t.replaceAll('.', '').replaceAll(',', '.')
        : t.replaceAll(',', '');
  }
  final valor = double.tryParse(t);
  return valor == null || valor == 0 ? null : (valor * 100).round();
}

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
  int? noCodigo, // o valor como a versão 3.2 lia: é dele que sai o código
  bool? pendente,
});

Extrato montarExtrato(
  Iterable<Bruta> brutas, {
  required bool ehCartao,
  String conta = '',
  bool duvida = false,
  List<String> naoLidas = const [],
  bool planilha = false,
}) {
  // Dois cafés iguais no mesmo dia são dois lançamentos: o contador separa.
  final vezes = <String, int>{};
  final linhas = <LinhaDoExtrato>[];
  for (final b in brutas) {
    final (:data, :valor, :descricao, :categoria, :id, :noCodigo, :pendente) =
        b;
    if (data == null || valor == null || valor == 0) continue;
    final chave = '$conta|$id|${diaIso(data)}|${noCodigo ?? valor}|$descricao';
    final n = vezes[chave] = (vezes[chave] ?? 0) + 1;
    linhas.add(
      LinhaDoExtrato(
        codigoDe('$chave|$n'),
        limparNome(descricao),
        valor.abs(),
        data,
        ehEntrada: valor > 0,
        categoria: categoria,
        antigo: noCodigo ?? valor,
        pendente: pendente,
      ),
    );
  }
  return Extrato(
    linhas,
    ehCartao: ehCartao,
    duvida: duvida,
    naoLidas: naoLidas,
    planilha: planilha,
  );
}

// Tem data e tem valor escritos, mas um dos dois não deu para entender. Linha
// em branco, título e total (sem data) não contam.
bool faltouLer(String data, String valor) =>
    data.isNotEmpty &&
    valor.isNotEmpty &&
    (lerData(data) == null) != (lerValor(valor) == null);
String resumirLinha(List<String> celulas) =>
    celulas.map((c) => c.trim()).where((c) => c.isNotEmpty).join(' · ');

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
  final naoLidas = <String>[];
  final brutas = [
    for (final resto in texto.split('<STMTTRN>').skip(1))
      () {
        final bloco = resto.split('</STMTTRN>').first;
        final dia = campo(bloco, 'DTPOSTED');
        final memo = campo(bloco, 'MEMO');
        final nome = memo.isEmpty ? campo(bloco, 'NAME') : memo;
        final data = dia.length < 8
            ? null
            : lerData(
                '${dia.substring(0, 4)}-${dia.substring(4, 6)}-${dia.substring(6, 8)}',
              );
        // No OFX o ponto é sempre dos centavos, nunca do milhar.
        final valor = lerValor(campo(bloco, 'TRNAMT'), milhar: false);
        if (data == null || valor == null) {
          naoLidas.add(resumirLinha([dia, nome, campo(bloco, 'TRNAMT')]));
        }
        return (
          data: data,
          valor: valor,
          descricao: nome,
          categoria: '',
          id: campo(bloco, 'FITID'),
          noCodigo: null,
          pendente: null,
        );
      }(),
  ];
  return montarExtrato(
    brutas,
    ehCartao: texto.contains('<CCSTMTRS>'),
    conta: campo(texto, 'ACCTID'),
    naoLidas: naoLidas,
  );
}

Extrato? _lerCsv(String texto) {
  final tabela = separarCsv(texto);
  int coluna(List<String> linha, Pattern nome) =>
      linha.indexWhere((c) => simplificar(c).startsWith(nome));

  // Alguns bancos escrevem nome e agência antes da tabela.
  final topo = tabela.indexWhere(
    (l) =>
        coluna(l, _nomeDaData) >= 0 &&
        coluna(l, RegExp('$_nomeDoValor|credito|debito|entrada|saida')) >= 0,
  );
  if (topo < 0) return null;
  final nomes = tabela[topo];
  final cData = coluna(nomes, _nomeDaData);
  // Compra no exterior traz o valor em dólar e em real: vale o em real.
  final cValor =
      [r'valor.*r\$', '($_nomeDoValor)(?!.*(us\\\$|dolar))', _nomeDoValor]
          .map((p) => coluna(nomes, RegExp(p)))
          .firstWhere((c) => c >= 0, orElse: () => -1);
  final cCredito = coluna(nomes, RegExp('(credito|entradas?)(?!/)\\b'));
  final cDebito = coluna(nomes, RegExp('(debito|saidas?)(?!/)\\b'));
  final cLado = coluna(
    nomes,
    RegExp('d/c|c/d|debito/credito|credito/debito|entrada/saida|tipo|natureza'),
  );
  final cId = coluna(nomes, 'identificador');
  final cTexto =
      [
            'descricao|historico|title|estabelecimento|lancamento|detalhe',
            'titulo|transaction_type',
          ]
          .map((p) => coluna(nomes, RegExp(p)))
          .firstWhere((c) => c >= 0, orElse: () => -1);
  String celula(List<String> l, int c) =>
      c >= 0 && c < l.length ? l[c].trim() : '';
  // "Saldo do dia" é a conta do banco, e não dinheiro que entrou.
  final corpo = [
    for (final l in tabela.skip(topo + 1))
      if (!_linhaDeSaldo.hasMatch(simplificar(celula(l, cTexto)))) l,
  ];

  // A fatura do Nubank (date,title,amount) sempre traz a compra positiva.
  final doNubank = coluna(nomes, 'amount') >= 0;
  final reconhecida = doNubank || coluna(nomes, 'estabelecimento') >= 0;
  final ehCartao =
      reconhecida ||
      nomes.any(
        (n) => RegExp(
          r'\bcartao\b|^parcela|^data d[ea] compra',
        ).hasMatch(simplificar(n)),
      ) ||
      corpo.any(
        (l) => RegExp(
          r'^(compra (a vista|parcelada|internacional)|parcela \d)',
        ).hasMatch(simplificar(celula(l, cLado))),
      );

  // -1 saiu, 1 entrou, null: esta linha não diz.
  int? lado(List<String> l) => switch (simplificar(celula(l, cLado))) {
    'd' || 'deb' || 'debito' || 'saida' || 'despesa' => -1,
    'c' || 'cred' || 'credito' || 'entrada' || 'receita' => 1,
    _ => null,
  };
  int? escrito(List<String> l) {
    if (cValor >= 0) return lerValor(celula(l, cValor));
    final credito = lerValor(celula(l, cCredito))?.abs();
    final debito = lerValor(celula(l, cDebito))?.abs();
    return (credito ?? 0) - (debito ?? 0);
  }

  // As colunas que a 3.2 escolhia.
  final cValorAntes = coluna(nomes, RegExp('valor|amount'));
  final cCreditoAntes = coluna(nomes, 'credito');
  final cDebitoAntes = coluna(nomes, 'debito');
  int? comoAntes(List<String> l) => cValorAntes >= 0
      ? lerComoAntes(celula(l, cValorAntes))
      : (lerComoAntes(celula(l, cCreditoAntes))?.abs() ?? 0) -
            (lerComoAntes(celula(l, cDebitoAntes))?.abs() ?? 0);

  final comData = corpo.where((l) => lerData(celula(l, cData)) != null);
  final positivas = comData.where((l) => (escrito(l) ?? 0) > 0).toList();
  final negativas = comData.where((l) => (escrito(l) ?? 0) < 0).length;
  final sinal = ehCartao && (doNubank || positivas.length >= negativas)
      ? -1
      : 1;
  // Quase tudo positivo e nenhuma pista: pode ser uma fatura (gastos) ou um
  // extrato só com o que entrou. Isso se pergunta, não se chuta.
  final duvida =
      !ehCartao &&
      cValor >= 0 &&
      positivas.length > negativas &&
      !corpo.any((l) => lado(l) != null) &&
      !positivas.any(
        (l) => RegExp(
          r'recebid|salario|deposito|rendimento',
        ).hasMatch(simplificar(celula(l, cTexto))),
      );

  return montarExtrato(
    corpo.map((l) {
      final valor = escrito(l);
      return (
        data: lerData(celula(l, cData)),
        valor: valor == null
            ? null
            : switch (lado(l)) {
                final s? => valor.abs() * s,
                null => valor * sinal,
              },
        descricao: celula(l, cTexto),
        categoria: '',
        id: celula(l, cId),
        noCodigo: switch (comoAntes(l)) {
          null || 0 => null,
          final v => reconhecida ? -v : v,
        },
        pendente: null,
      );
    }),
    ehCartao: ehCartao,
    duvida: duvida,
    naoLidas: [
      for (final l in corpo)
        if (faltouLer(celula(l, cData), celula(l, cValor))) resumirLinha(l),
    ],
  );
}

// "release_date" e "transaction_net_amount" são do Mercado Pago.
final _nomeDaData = RegExp('data|date|release_date');
const _nomeDoValor = 'valor|amount|transaction_net_amount';
final _linhaDeSaldo = RegExp(r'^(s a l d o|saldo)\b');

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
  if (mes < 1 || mes > 12 || dia < 1) return null;
  final data = DateTime(ano < 100 ? 2000 + ano : ano, mes, dia, 12);
  return data.month == mes ? data : null; // 31/02 não existe
}

// ------------------------------- VALOR -------------------------------
// A única regra para ler dinheiro escrito. A fala, o extrato, a planilha, o
// aviso do banco e o consumo da conta de luz passam todos por aqui.

// Um valor no meio de um texto: "1.500", "1.500,00", "32,5" ou "32.50".
const dinheiroEscrito =
    r'(\d{1,3}(?:\.\d{3})+(?:,\d{1,2})?|\d+(?:[.,]\d{1,2})?)(?!\d)';

// Em centavos: "-1.234,56", "R$ 1.500", "-12.34", "(150,00)" ou "150,00 D".
// Com [milhar] falso, o ponto é sempre dos centavos (o formato do OFX).
int? lerValor(String texto, {bool milhar = true}) {
  var t = texto.trim().toUpperCase().replaceAll('−', '-');
  var menos = false;
  if (RegExp(r'^\((.+)\)$').firstMatch(t) case final m?) {
    menos = true;
    t = m[1]!;
  } else if (RegExp(r'^(.*\d)\s*([DC-])$').firstMatch(t) case final m?) {
    menos = m[2] != 'C';
    t = m[1]!;
  }
  t = t.replaceAll(RegExp(r'R?\$|[\s+]'), '');
  if (menos) t = '-${t.replaceFirst('-', '')}';
  if (t.contains(',')) {
    // O que vier por último separa os centavos: 1.234,56 ou 1,234.56.
    t = t.lastIndexOf(',') > t.lastIndexOf('.')
        ? t.replaceAll('.', '').replaceAll(',', '.')
        : t.replaceAll(',', '');
  } else if (milhar && RegExp(r'^-?[1-9]\d{0,2}(\.\d{3})+$').hasMatch(t)) {
    t = t.replaceAll('.', ''); // "1.500" é mil e quinhentos
  }
  final valor = double.tryParse(t);
  return valor == null ? null : (valor * 100).round();
}

// "3x de 100" são 300: o total é a soma das parcelas. Devolve também o texto
// sem esse pedaço, onde pode estar o preço cheio ("300 em 3x").
({int vezes, int? total, String resto}) separarParcelas(String texto) {
  final m = RegExp(
    r'(?<![\w.,])(?:em\s+)?(\d{1,2})\s*(?:x|vezes|parcelas)\b(?:\s+sem\s+juros)?'
    '(?:\\s+de\\s+(?:r\\\$\\s*)?$dinheiroEscrito(?!\\s*/)(?:\\s*rea(?:l|is)\\b)?)?',
    caseSensitive: false,
  ).firstMatch(texto);
  final vezes = int.parse(m?[1] ?? '1');
  if (m == null || vezes == 0) return (vezes: 1, total: null, resto: texto);
  final parcela = m[2] == null ? null : lerValor(m[2]!);
  return (
    vezes: vezes.clamp(1, 24),
    total: parcela == null ? null : parcela * vezes,
    resto: texto.replaceRange(m.start, m.end, ' '),
  );
}

// ----------------------------- CONFERÊNCIA ---------------------------

// `corrigir`: já está no app, mas entrou errado numa versão antiga (a compra
// como dinheiro recebido, ou 1.500 como 1,50). Importar de novo conserta.
// `guardado`: foi para a poupança ou voltou dela. Continua sendo da pessoa.
enum Motivo { novo, parecido, faturaDoCartao, guardado, corrigir }

typedef ContaDoMes = ({Fixa fixa, DateTime mes});

class ItemParaImportar {
  final LinhaDoExtrato linha;
  final Motivo motivo;
  // Esta linha é o pagamento de uma conta fixa, a que vence no mês [_mes].
  Fixa? fixa;
  DateTime? _mes;
  // Mais de uma conta serve, e só ela sabe qual foi: entra desmarcada, até
  // responder.
  final List<ContaDoMes> candidatas;
  bool faltaConta;
  String categoria;
  bool marcado;
  bool trabalho = false; // do negócio
  bool pendente; // ainda não aconteceu: vai para Contas, a pagar ou a receber
  bool todoMes = false; // também vira conta fixa
  final Transacao? errado; // o que já está no app e esta linha conserta
  ItemParaImportar(
    this.linha,
    this.motivo,
    this.categoria, {
    ContaDoMes? conta,
    this.candidatas = const [],
    this.errado,
    this.pendente = false,
  }) : fixa = conta?.fixa,
       _mes = conta?.mes,
       faltaConta = motivo == Motivo.novo && candidatas.isNotEmpty,
       marcado =
           motivo == Motivo.corrigir ||
           motivo == Motivo.novo && candidatas.isEmpty;

  ContaDoMes? get conta => fixa == null ? null : (fixa: fixa!, mes: _mes!);
  // Null: não é nenhuma delas.
  void escolherConta(ContaDoMes? c) {
    fixa = c?.fixa;
    _mes = c?.mes;
    if (c != null) categoria = c.fixa.categoria;
    faltaConta = false;
    marcado = true;
  }

  Transacao paraTransacao([String? cartao]) => errado != null
      // Conserta o valor e o lado; o resto fica como a pessoa deixou.
      ? errado!.com({
          'centavos': linha.centavos,
          'ehEntrada': linha.ehEntrada,
          'categoria': categoria,
          'cartao': cartao ?? errado!.cartao,
        })
      : Transacao(
          codigo: fixa?.codigoEm(_mes!) ?? linha.codigo,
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
  // Na fatura não há o que marcar: quem se paga é ela.
  bool pendente(LinhaDoExtrato l) =>
      !extrato.ehCartao && (l.pendente ?? diasAte(panorama.hoje, l.data) > 0);
  final porCodigo = {for (final t in lista) t.codigo: t};
  final codigos = porCodigo.keys.toSet();
  final itens = <ItemParaImportar>[];
  final contas = _contasPagas(
    [
      for (final l in extrato.linhas)
        if (!pendente(l)) l,
    ],
    panorama,
    codigos,
  );
  final anotadas = extrato.planilha || extrato.ehCartao
      ? const <String>{}
      : _jaNaPlanilha([
          for (final l in extrato.linhas)
            if (!codigos.contains(l.codigo) && !pendente(l)) l,
        ], panorama);
  for (final l in extrato.linhas) {
    if (porCodigo[l.codigo] case final t?) {
      // Só conserta o que está exatamente como a versão antiga leu. Se a
      // pessoa já mexeu no lançamento, ele fica como ela deixou.
      if (t.comSinal != l.antigo || t.comSinal == l.comSinal) continue;
      itens.add(
        ItemParaImportar(
          l,
          Motivo.corrigir,
          t.ehEntrada == l.ehEntrada
              ? t.categoria
              : adivinharCategoria(l.descricao, lista, ehEntrada: l.ehEntrada),
          errado: t,
        ),
      );
      continue;
    }
    // Já está em Contas, da outra vez que este arquivo veio.
    if ((extrato.planilha || pendente(l)) &&
        panorama.fixas.any((f) => _mesmaConta(f, l))) {
      continue;
    }
    final parecido =
        anotadas.contains(l.codigo) ||
        lista.any(
          (t) =>
              t.centavos == l.centavos &&
              t.ehEntrada == l.ehEntrada &&
              t.data.difference(l.data).inHours.abs() <= 36,
        );
    final possiveis = contas[l.codigo] ?? const [];
    final conta = possiveis.length == 1 ? possiveis.single : null;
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
            : !extrato.planilha && !extrato.ehCartao && _ehGuardado(texto)
            ? Motivo.guardado
            : Motivo.novo,
        conta?.fixa.categoria ??
            adivinharCategoria(l.descricao, lista, ehEntrada: l.ehEntrada),
        conta: conta,
        candidatas: conta == null ? possiveis : const [],
        pendente: pendente(l),
      ),
    );
  }
  return itens..sort((a, b) => b.linha.data.compareTo(a.linha.data));
}

bool _mesmaConta(Fixa f, LinhaDoExtrato l) =>
    f.centavos == l.centavos &&
    f.ehEntrada == l.ehEntrada &&
    f.valeEm(mesDe(l.data)) &&
    mesmoDia(f.vencimento(mesDe(l.data)), l.data) &&
    simplificar(f.descricao) == simplificar(l.descricao);

final _guardado = RegExp(
  r'\b(aplicacao|aplic|resgate|rdb|cdb|poupanca|caixinhas?|cofrinhos?|'
  r'tesouro direto)\b',
);
bool _ehGuardado(String texto) =>
    _guardado.hasMatch(texto) && !RegExp('rendiment|juros').hasMatch(texto);

// A luz nunca vem igual: com o nome escrito, o valor pode mudar até o dobro.
bool _peloNome(String nome, int centavos, String texto, int valor) {
  final n = simplificar(nome);
  return n.length >= 3 &&
      RegExp('\\b${RegExp.escape(n)}\\b').hasMatch(simplificar(texto)) &&
      valor <= centavos * 2 &&
      valor * 2 >= centavos;
}

// O que ela anotou e o que o banco diz são o mesmo dinheiro? Mesmo valor em
// até 7 dias, ou mesmo nome no mesmo mês: na planilha o dia é só o combinado.
bool mesmoDinheiro({
  required String nome,
  required int centavos,
  required DateTime dia,
  required String texto,
  required int valor,
  required DateTime data,
}) =>
    valor == centavos && diasAte(dia, data).abs() <= 7 ||
    mesDe(dia) == mesDe(data) && _peloNome(nome, centavos, texto, valor);

// As linhas do banco que a planilha já tinha lançado. Cada lançamento responde
// por uma linha só, a de data mais perto.
Set<String> _jaNaPlanilha(List<LinhaDoExtrato> linhas, Panorama panorama) {
  final usadas = <String>{};
  for (final t in panorama.lista) {
    if (t.cartao != null || t.codigo[14] != '5') continue;
    final iguais = [
      for (final l in linhas)
        if (l.ehEntrada == t.ehEntrada &&
            !usadas.contains(l.codigo) &&
            mesmoDinheiro(
              nome: t.descricao,
              centavos: t.centavos,
              dia: t.data,
              texto: l.descricao,
              valor: l.centavos,
              data: l.data,
            ))
          l,
    ];
    if (iguais.isEmpty || !veioDaPlanilha(t)) continue;
    int longe(LinhaDoExtrato l) => diasAte(t.data, l.data).abs();
    usadas.add(iguais.reduce((a, b) => longe(b) < longe(a) ? b : a).codigo);
  }
  return usadas;
}

// O extrato confirma a conta fixa: mesmo valor perto do vencimento, ou mesmo
// nome no mês. A do dia 30 paga no dia 2 é a do mês anterior; a do dia 1 paga
// no dia 29, a do
// seguinte. Mais de uma conta para a mesma linha: quem decide é ela.
Map<String, List<ContaDoMes>> _contasPagas(
  List<LinhaDoExtrato> linhas,
  Panorama panorama,
  Set<String> lancados,
) {
  String codigo(ContaDoMes c) => c.fixa.codigoEm(c.mes);
  final possiveis = {
    for (final l in linhas)
      if (!lancados.contains(l.codigo))
        l.codigo: [
          for (final f in panorama.fixas)
            for (var i = -1; i <= 1; i++)
              if (somarMeses(mesDe(l.data), i) case final mes
                  when mesmoDinheiro(
                        nome: f.descricao,
                        centavos: f.centavos,
                        dia: f.vencimento(mes),
                        texto: l.descricao,
                        valor: l.centavos,
                        data: l.data,
                      ) &&
                      f.ehEntrada == l.ehEntrada &&
                      f.valeEm(mes) &&
                      !lancados.contains(f.codigoEm(mes)))
                (fixa: f, mes: mes),
        ],
  };
  // O nome da conta escrito no extrato desfaz a dúvida.
  for (final l in linhas) {
    final nome = simplificar(l.descricao);
    final pelas = possiveis[l.codigo]
        ?.where((c) => nome.contains(simplificar(c.fixa.descricao)))
        .toList();
    if (pelas != null && pelas.length == 1) possiveis[l.codigo] = pelas;
  }
  // Primeiro as linhas que só podem ser uma. O que sobrar é das outras.
  final certas = <String, List<ContaDoMes>>{};
  final usadas = <String>{};
  for (final MapEntry(:key, :value) in possiveis.entries) {
    if (value.length == 1) {
      certas[key] = [
        for (final c in value)
          if (usadas.add(codigo(c))) c,
      ];
    }
  }
  return {
    ...certas,
    for (final MapEntry(:key, :value) in possiveis.entries)
      if (value.length > 1)
        key: [
          for (final c in value)
            if (!usadas.contains(codigo(c))) c,
        ],
  };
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
  // Mais de um número pode ser o valor ("academia 2 meses 180"): os possíveis,
  // do maior para o menor. Com um só, não há dúvida.
  List<int> valores,
});

// "gastei 32,50 no mercado ontem", "tênis 300 em 3x", "recebi 500 do site".
// Devolve null se não achar um valor. [valor] é o que a pessoa escolheu quando
// havia dúvida.
Frase? lerFrase(String texto, DateTime agora, {int? valor}) {
  // "Aluguel 2 mil": a mesma regra de quem fala.
  if (RegExp(r'\d\s*mil\b', caseSensitive: false).hasMatch(texto)) {
    texto = trocarNumeros(texto);
  }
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
  // "Pagar 200 dia 10" ainda vai acontecer; "paguei 200 dia 10", já foi.
  final porVir = tirar(
    r'\s(?:(?:vou|tenho que|preciso|para)\s+)?(?:pagar|receber)(?=\s)',
  )?[0];
  if (tirar(
        '\\s(?:no\\s+)?(?:dia\\s+)?(\\d{1,2})\\s+de\\s+(${_nomesDosMeses.join('|')})(?=\\s)',
      )
      case final m?) {
    // Sem o ano, vale a data mais perto de hoje: "5 de janeiro", dito em
    // dezembro, é o janeiro que vem.
    final mes = _nomesDosMeses.indexOf(m[2]!.toLowerCase()) + 1;
    final possiveis = [
      for (var a = -1; a <= 1; a++)
        em(diaNoMes(DateTime(agora.year + a, mes), int.parse(m[1]!))),
    ];
    data = possiveis.reduce(
      (a, b) => diasAte(agora, b).abs() < diasAte(agora, a).abs() ? b : a,
    );
  } else if (tirar(r'\samanh[ãa](?=\s)') != null) {
    data = DateTime(agora.year, agora.month, agora.day + 1, agora.hour);
  } else if (tirar(r'\santeontem(?=\s)') != null) {
    data = DateTime(agora.year, agora.month, agora.day - 2, agora.hour);
  } else if (tirar(r'\sontem(?=\s)') != null) {
    data = DateTime(agora.year, agora.month, agora.day - 1, agora.hour);
  } else if (tirar(r'\s(?:no\s+)?dia\s+(\d{1,2})(?=\s)') case final m?) {
    final dia = int.parse(m[1]!);
    if (dia >= 1 && dia <= 31) {
      final mes = porVir != null
          ? somarMeses(mesDe(agora), dia < agora.day ? 1 : 0)
          : dia > agora.day
          ? somarMeses(mesDe(agora), -1)
          : mesDe(agora);
      data = em(diaNoMes(mes, dia));
    }
  } else {
    tirar(r'\shoje(?=\s)');
  }

  final parcelas = separarParcelas(resto);
  resto = parcelas.resto;

  // Os números que sobraram e quanto cada um tem cara de dinheiro: "60" em
  // "2 pizzas por 60" ganha do 2, e "23,50" em "uber 99 23,50" ganha do 99.
  final numeros = [
    for (final m in RegExp(
      '\\s(de\\s+|por\\s+)?(r\\\$\\s*)?$dinheiroEscrito(\\s*(?:reais|real|contos?|pila))?(?=\\s)',
      caseSensitive: false,
    ).allMatches(resto))
      if (lerValor(m[3]!) case final c? when c > 0 && c < 1000000000)
        (
          achado: m,
          centavos: c,
          pista: m[2] != null || m[4] != null
              ? 3
              : m[3]!.contains(RegExp('[.,]'))
              ? 2
              : m[1]?.trim().toLowerCase() == 'por'
              ? 1
              : 0,
        ),
  ];
  final melhor = numeros.fold(0, (a, n) => max(a, n.pista));
  final valores = {
    // "3x de 100" já disse o total, a não ser que o preço cheio esteja claro.
    if (parcelas.total case final total? when melhor == 0)
      total
    else
      for (final n in numeros)
        if (n.pista == melhor) n.centavos,
  }.toList()..sort((a, b) => b.compareTo(a));
  final centavos = valores.contains(valor) ? valor! : valores.firstOrNull;
  if (centavos == null) return null;
  if (numeros.where((n) => n.centavos == centavos).firstOrNull case final n?) {
    resto = resto.replaceRange(n.achado.start, n.achado.end, ' ');
  }

  final recebeu =
      tirar(r'\s(?:recebi|ganhei|entrou|caiu)(?=\s)') != null ||
      (porVir?.contains(RegExp('receber', caseSensitive: false)) ?? false);
  final gastou =
      tirar(r'\s(?:gastei|paguei|comprei|torrei)(?=\s)') != null ||
      porVir != null && !recebeu;
  // Quem paga o salário de alguém está gastando.
  final ehEntrada =
      recebeu || !gastou && RegExp(r'\bsalario\b').hasMatch(simplificar(resto));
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
    vezes: ehEntrada || centavos < parcelas.vezes ? 1 : parcelas.vezes,
    valores: valores.contains(valor) ? [centavos] : valores,
  );
}

const _nomesDosMeses = [
  'janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', //
  'agosto', 'setembro', 'outubro', 'novembro', 'dezembro',
];

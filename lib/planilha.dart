// =====================================================================
// planilha.dart: lê uma planilha feita pela própria pessoa (Excel, Google
// Planilhas ou CSV). Entende dois jeitos de anotar:
//  - uma lista: Data | Descrição | Valor;
//  - uma tabela com um mês em cada coluna: Conta | jan | fev | mar.
// Um .xlsx é um .zip cheio de XML: é só isso que se abre aqui.
// =====================================================================

import 'dart:convert';
import 'package:archive/archive.dart';
import 'package:xml/xml.dart';
import 'extrato.dart';
import 'transacao.dart';

typedef Tabela = List<List<String>>;

// Uma aba com lançamentos dentro.
typedef Aba = ({String nome, Extrato extrato});

// As abas à vista. Vazio se o arquivo está quebrado, com senha ou é outro.
Map<String, Tabela> abrirPlanilha(List<int> bytes) {
  try {
    return _ehZip(bytes)
        ? _lerXlsx(bytes)
        : {'Planilha': separarCsv(lerTexto(bytes))};
  } catch (_) {
    return const {};
  }
}

// Lista vazia quando não há nada que dê para entender.
List<Aba> lerPlanilha(List<int> bytes, DateTime hoje) {
  return [
    for (final MapEntry(key: nome, value: tabela) in abrirPlanilha(
      bytes,
    ).entries)
      if (_lerAba(nome, tabela, hoje) case final extrato?)
        (nome: nome, extrato: extrato),
  ];
}

bool _ehZip(List<int> b) => b.length > 3 && b[0] == 0x50 && b[1] == 0x4b;

// Na planilha de casa "150" em Gastos é uma despesa, sem o sinal de menos.
// Só vira entrada quando a aba, o tipo ou o nome dizem isso.
final _entrada = RegExp(
  r'\b(entradas?|receitas?|recebi\w*|receber|ganhos?|creditos?|salarios?|rendas?)\b',
);
final _soma = RegExp(r'\b(total|totais|subtotal|saldo|soma|acumulado|media)\b');
// Na tabela por mês, a conta que a própria planilha faz no fim: "RESULTADO",
// "Sobra (ou falta) no mês". Não é dinheiro que entrou nem que saiu.
final _resultado = RegExp(
  r'\b(resultado|resumo|sobras?|sobrou|comprometid\w*)\b',
);

// "CARTÕES DE CRÉDITO" tem a palavra crédito, mas é gasto.
final _saida = RegExp(
  r'\b(saidas?|gastos?|despesas?|contas?|compromissos?|cart(ao|oes))\b(?!.*\breceber\b)',
);
bool _ehEntrada(String texto) {
  final t = simplificar(texto);
  return _entrada.hasMatch(t) && !_saida.hasMatch(t);
}

Extrato? _lerAba(String nome, Tabela tabela, DateTime hoje) {
  final conta = 'planilha|$nome';
  final abaDeEntradas = _entrada.hasMatch(simplificar(nome));
  // "Entradas e saídas" ou "Receitas e despesas" não diz de que lado é.
  final misturada = RegExp(
    r'saidas?|gastos?|despesas?',
  ).hasMatch(simplificar(nome));

  final naoLidas = <String>[];
  var brutas = _lista(tabela, naoLidas);
  final porMes = brutas.isEmpty;
  brutas = porMes ? linhasPorMes(tabela, hoje) : brutas;
  brutas = [
    for (final b in brutas)
      if (b.valor != 0 && (porMes ? !ehConta(b) : !ehTotal(b.descricao))) b,
  ];
  if (brutas.isEmpty) return null;
  // Se a planilha diz o que é entrada e o que é gasto, é isso que vale. Só sem
  // essa pista o sinal decide: um único número negativo perdido na tabela já
  // fez cartões e contas virarem "entrada".
  final temTipo = brutas.any((b) => b.tipo.isNotEmpty);
  final temSinal = !temTipo && brutas.any((b) => b.valor < 0);
  final tinhaSinal = !temTipo && brutas.any((b) => (b.antes ?? 0) < 0);
  int comLado(Linha b, int valor, bool temSinal) {
    final entrou = temSinal
        ? valor > 0
        : b.tipo.isNotEmpty
        ? ehEntrada(b)
        : abaDeEntradas && !misturada ||
              _entrada.hasMatch(simplificar(b.descricao));
    return entrou ? valor.abs() : -valor.abs();
  }

  return montarExtrato(
    brutas.map(
      (b) => (
        data: b.data,
        valor: comLado(b, b.valor, temSinal),
        descricao: b.descricao,
        categoria: b.categoria,
        id: '',
        noCodigo: b.antes == null ? null : comLado(b, b.antes!, tinhaSinal),
        pendente:
            b.pendente ??
            (_porVir.hasMatch('${simplificar(nome)} ${simplificar(b.tipo)}')
                ? true
                : null),
      ),
    ),
    ehCartao: false,
    conta: conta,
    naoLidas: naoLidas,
    planilha: true,
  );
}

typedef Linha = ({
  DateTime data,
  int valor,
  int? antes, // o que a versão 3.2 lia aqui
  String descricao,
  String categoria,
  String tipo,
  bool? pendente, // o que diz a coluna "Situação" ou "Pago"
});

// "Contas a pagar" no nome da aba ou no tipo: ainda não aconteceu.
final _porVir = RegExp(
  r'\b(a pagar|a receber|a vencer|pendentes?|em aberto)\b',
);
bool? _lerSituacao(String texto) {
  final t = simplificar(texto);
  if (RegExp(
    r'^(nao|n|falta\w*|aberto|atrasad[oa]|vencid[oa]|agendad[oa])$|^vence\b',
  ).hasMatch(t)) {
    return true;
  }
  if (_porVir.hasMatch(t)) return true;
  return RegExp(
        r'^(sim|s|x|ok|pag[oa]s?|quitad[oa]|recebid[oa]|feito|✓|✔|✅)\b|^[✓✔✅]',
      ).hasMatch(t)
      ? false
      : null;
}

bool ehTotal(String nome) => _soma.hasMatch(simplificar(nome));
bool ehEntrada(Linha l) => _ehEntrada(l.tipo);
// Uma linha que só faz conta com as outras.
bool ehConta(Linha l) =>
    ehTotal(l.descricao) ||
    _resultado.hasMatch(simplificar(l.descricao)) ||
    _resultado.hasMatch(simplificar(l.tipo));

String _celula(List<String> linha, int coluna) =>
    coluna >= 0 && coluna < linha.length ? linha[coluna].trim() : '';

// ------------------------- DATA | NOME | VALOR ------------------------

List<Linha> _lista(Tabela tabela, List<String> naoLidas) {
  int coluna(List<String> linha, String nomes) =>
      linha.indexWhere((c) => RegExp('^($nomes)\\b').hasMatch(simplificar(c)));
  const datas = 'data|date|dia|vencimento|quando';
  const valores = 'valor|preco|quantia|total|custo|amount|r\\\$';
  final topo = tabela.indexWhere(
    (l) => coluna(l, datas) >= 0 && coluna(l, valores) >= 0,
  );
  if (topo < 0) return const [];
  final nomes = tabela[topo];
  final cData = coluna(nomes, datas), cValor = coluna(nomes, valores);
  final cTipo = coluna(nomes, 'tipo|entrada/saida|natureza');
  final cSituacao = coluna(
    nomes,
    r'situacao|status|pag[oa]|quitad[oa]|recebid[oa]',
  );
  final cCategoria = coluna(nomes, 'categoria|grupo|classificacao');
  var cNome = coluna(
    nomes,
    'descricao|historico|nome|item|gasto|despesa|conta|compra|produto|local|'
    'estabelecimento|lancamento|o que|referente|titulo|detalhe',
  );
  if (cNome < 0) cNome = cCategoria;
  naoLidas.addAll([
    for (final l in tabela.skip(topo + 1))
      if (faltouLer(_celula(l, cData), _celula(l, cValor))) resumirLinha(l),
  ]);
  return [
    for (final l in tabela.skip(topo + 1))
      if (lerData(_celula(l, cData)) case final data?)
        if (lerValor(_celula(l, cValor)) case final valor?)
          (
            data: data,
            valor: valor,
            antes: lerComoAntes(_celula(l, cValor)),
            descricao: _celula(l, cNome),
            categoria: _celula(l, cCategoria),
            tipo: _celula(l, cTipo),
            pendente: _lerSituacao(_celula(l, cSituacao)),
          ),
  ];
}

// ------------------------- UM MÊS POR COLUNA --------------------------

// Não é uma lista com data: cada coluna é um mês.
bool ehPorMes(Tabela tabela) => _lista(tabela, []).isEmpty;

const _meses = 'jan fev mar abr mai jun jul ago set out nov dez';

// "Janeiro", "jan/27", "dezembro de 2026", "12/2026" ou uma data do Excel.
({int mes, int? ano})? _lerMes(String texto) {
  final t = simplificar(texto);
  if (RegExp(r'^(\d{4})-(\d\d)-\d\d').firstMatch(t) case final m?) {
    return (mes: int.parse(m[2]!), ano: int.parse(m[1]!));
  }
  int? ano(String? s) =>
      s == null ? null : int.parse(s) + (s.length == 2 ? 2000 : 0);
  if (RegExp(r'^(\d\d?)/(\d{4})$').firstMatch(t) case final m?) {
    final mes = int.parse(m[1]!);
    return mes < 1 || mes > 12 ? null : (mes: mes, ano: ano(m[2]));
  }
  final m = RegExp(
    r'^(jan|fev|mar|abr|mai|jun|jul|ago|set|out|nov|dez)[a-z]*\.?'
    r'(?:\s*(?:/|-|de|\s)\s*(\d{4}|\d\d))?$',
  ).firstMatch(t);
  return m == null
      ? null
      : (mes: _meses.split(' ').indexOf(m[1]!) + 1, ano: ano(m[2]));
}

List<Linha> linhasPorMes(Tabela tabela, DateTime hoje) {
  final topo = tabela.indexWhere(
    // Meses diferentes: duas datas soltas no mesmo mês não são cabeçalho.
    (l) => l.map((c) => _lerMes(c)?.mes).nonNulls.toSet().length >= 2,
  );
  if (topo < 0) return const [];
  // Sem ano escrito vale o atual, e janeiro depois de dezembro é o seguinte.
  final colunas = <int, DateTime>{};
  var ano = hoje.year, anterior = 0;
  for (final (i, texto) in tabela[topo].indexed) {
    final lido = _lerMes(texto);
    if (lido == null) continue;
    ano = lido.ano ?? (lido.mes < anterior ? ano + 1 : ano);
    anterior = lido.mes;
    colunas[i] = DateTime(ano, lido.mes, 1, 12);
  }
  final primeira = colunas.keys.first;
  final cDia = tabela[topo].indexWhere(
    (c) => RegExp(r'^(dia|vencimento)\b').hasMatch(simplificar(c)),
  );
  final linhas = <Linha>[];
  var tipo = ''; // um título como "ENTRADAS" vale para as linhas abaixo dele
  for (final l in tabela.skip(topo + 1)) {
    final nome = l
        .take(primeira)
        .map((c) => c.trim())
        .firstWhere(
          (c) => c.isNotEmpty && lerValor(c) == null,
          orElse: () => '',
        );
    if (nome.isEmpty) continue;
    final valores = {
      for (final MapEntry(key: i, value: mes) in colunas.entries)
        if (lerValor(_celula(l, i)) case final valor?)
          mes: (valor: valor, antes: lerComoAntes(_celula(l, i))),
    };
    if (valores.isEmpty) {
      // Título é a linha que só tem o nome. Com dia ou total, é um item que
      // ficou em branco.
      if (l.where((c) => c.trim().isNotEmpty).length == 1) tipo = nome;
      continue;
    }
    final dia = int.tryParse(_celula(l, cDia)) ?? 1;
    // Porcentagem não é dinheiro.
    if (nome.contains('%')) continue;
    for (final MapEntry(key: mes, value: (:valor, :antes)) in valores.entries) {
      linhas.add((
        data: dia < 1 || dia > 31
            ? mes
            : diaNoMes(mes, dia).add(const Duration(hours: 12)),
        valor: valor,
        antes: antes,
        descricao: nome,
        categoria: '',
        // O título manda; "Salário" só decide sozinho se ele não disser.
        tipo: _saida.hasMatch(simplificar(tipo)) || !_ehEntrada(nome)
            ? tipo
            : nome,
        pendente: null,
      ));
    }
  }
  return linhas;
}

// ------------------------------- XLSX --------------------------------

Map<String, Tabela> _lerXlsx(List<int> bytes) {
  final arquivos = {
    for (final f in ZipDecoder().decodeBytes(bytes))
      if (f.isFile) f.name: f,
  };
  XmlDocument? abrir(String nome) {
    final f = arquivos[nome];
    return f == null
        ? null
        : XmlDocument.parse(utf8.decode(f.content as List<int>));
  }

  Iterable<XmlElement> todos(XmlNode? no, String nome) =>
      no?.findAllElements(nome, namespace: '*') ?? const [];
  String texto(XmlNode no) => todos(no, 't').map((t) => t.innerText).join();

  // Os textos ficam todos num arquivo só, e a célula guarda a posição.
  final textos = [
    for (final si in todos(abrir('xl/sharedStrings.xml'), 'si')) texto(si),
  ];
  final datas = _estilosDeData(abrir('xl/styles.xml'), todos);
  final livro = abrir('xl/workbook.xml')!;
  final comeco1904 = todos(
    livro,
    'workbookPr',
  ).any((p) => const {'1', 'true'}.contains(p.getAttribute('date1904')));
  final caminhos = {
    for (final r in todos(abrir('xl/_rels/workbook.xml.rels'), 'Relationship'))
      r.getAttribute('Id'): r.getAttribute('Target')!,
  };

  return {
    for (final aba in todos(livro, 'sheet'))
      if (aba.getAttribute('state') == null ||
          aba.getAttribute('state') == 'visible')
        aba.getAttribute('name')!: () {
          final id = aba.attributes
              .where((a) => a.name.local == 'id')
              .first
              .value;
          final alvo = caminhos[id]!;
          final folha = abrir(
            alvo.startsWith('/') ? alvo.substring(1) : 'xl/$alvo',
          );
          return [
            for (final linha in todos(folha, 'row'))
              _lerLinha(linha, (c) {
                final v = todos(c, 'v').firstOrNull?.innerText ?? '';
                switch (c.getAttribute('t')) {
                  case 's':
                    return textos[int.parse(v)];
                  case 'inlineStr':
                    return texto(c);
                  case 'str' || 'b' || 'd':
                    return v;
                  case 'e':
                    return ''; // #N/D, #REF!
                }
                final n = double.tryParse(v);
                final estilo = int.tryParse(c.getAttribute('s') ?? '') ?? 0;
                if (n == null) return v;
                // Número de verdade, e não texto: 33.333 são 33 reais, e não
                // 33 mil. Com duas casas, ninguém confunde.
                if (!datas.contains(estilo)) {
                  // Primeiro nos centavos, como a conta é feita: 33.335 são
                  // 33,34, e toStringAsFixed diria 33,33.
                  return n % 1 == 0
                      ? v
                      : ((n * 100).round() / 100).toStringAsFixed(2);
                }
                // O Excel conta os dias desde 30/12/1899 (ou 1/1/1904, no Mac).
                return diaIso(
                  (comeco1904 ? DateTime.utc(1904) : DateTime.utc(1899, 12, 30))
                      .add(Duration(days: n.floor())),
                );
              }),
          ];
        }(),
  };
}

// Data, no Excel, é um número com um formato de data por cima.
Set<int> _estilosDeData(
  XmlDocument? estilos,
  Iterable<XmlElement> Function(XmlNode?, String) todos,
) {
  final deles = {
    for (final f in todos(estilos, 'numFmt'))
      int.parse(f.getAttribute('numFmtId')!): f.getAttribute('formatCode')!,
  };
  bool ehData(int id) {
    if (id >= 14 && id <= 17 || id == 22) return true;
    // Fora o que está entre aspas ou colchetes, um formato com y é de data;
    // "mmm" sozinho também ("jan").
    final f = (deles[id] ?? '').toLowerCase().replaceAll(
      RegExp(r'"[^"]*"|\[[^\]]*\]|\\.'),
      '',
    );
    return f.contains(RegExp('y|a{2,4}|mmm|d/m'));
  }

  final formatos = todos(estilos, 'cellXfs').firstOrNull;
  return {
    for (final (i, xf) in todos(formatos, 'xf').indexed)
      if (ehData(int.tryParse(xf.getAttribute('numFmtId') ?? '') ?? 0)) i,
  };
}

// Célula vazia não vem no arquivo: a letra dela ("C7") diz a coluna.
List<String> _lerLinha(XmlElement linha, String Function(XmlElement) valor) {
  final celulas = <String>[];
  for (final c in linha.childElements.where((e) => e.name.local == 'c')) {
    final letras = (c.getAttribute('r') ?? '').replaceAll(RegExp('[^A-Z]'), '');
    final coluna = letras.isEmpty
        ? celulas.length
        : letras.codeUnits.fold(0, (n, l) => n * 26 + l - 64) - 1;
    // Planilha de casa não chega a 200 colunas; formato perdido lá longe, sim.
    if (coluna > 200) break;
    while (celulas.length < coluna) {
      celulas.add('');
    }
    celulas.add(valor(c));
  }
  return celulas;
}

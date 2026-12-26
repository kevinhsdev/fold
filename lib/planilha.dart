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

// Lista vazia quando não há nada que dê para entender.
List<Aba> lerPlanilha(List<int> bytes, DateTime hoje) {
  final Map<String, Tabela> abas;
  try {
    abas = _ehZip(bytes)
        ? _lerXlsx(bytes)
        : {'Planilha': separarCsv(lerTexto(bytes))};
  } catch (_) {
    return const []; // arquivo quebrado, com senha ou de outro tipo
  }
  return [
    for (final MapEntry(key: nome, value: tabela) in abas.entries)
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

Extrato? _lerAba(String nome, Tabela tabela, DateTime hoje) {
  final conta = 'planilha|$nome';
  final abaDeEntradas = _entrada.hasMatch(simplificar(nome));
  // "Entradas e saídas" ou "Receitas e despesas" não diz de que lado é.
  final misturada = RegExp(
    r'saidas?|gastos?|despesas?',
  ).hasMatch(simplificar(nome));

  var brutas = _lista(tabela);
  brutas = brutas.isEmpty ? _porMes(tabela, hoje) : brutas;
  brutas = [
    for (final b in brutas)
      if (b.valor != 0 && !_soma.hasMatch(simplificar(b.descricao))) b,
  ];
  if (brutas.isEmpty) return null;
  final temSinal = brutas.any((b) => b.valor < 0);
  return montarExtrato(
    brutas.map((b) {
      final entrou = temSinal
          ? b.valor > 0
          : b.tipo.isNotEmpty
          ? _entrada.hasMatch(simplificar(b.tipo))
          : abaDeEntradas && !misturada ||
                _entrada.hasMatch(simplificar(b.descricao));
      return (
        data: b.data,
        valor: entrou ? b.valor.abs() : -b.valor.abs(),
        descricao: b.descricao,
        categoria: b.categoria,
        id: '',
      );
    }),
    ehCartao: false,
    conta: conta,
  );
}

typedef _Linha = ({
  DateTime data,
  int valor,
  String descricao,
  String categoria,
  String tipo,
});

String _celula(List<String> linha, int coluna) =>
    coluna >= 0 && coluna < linha.length ? linha[coluna].trim() : '';

// ------------------------- DATA | NOME | VALOR ------------------------

List<_Linha> _lista(Tabela tabela) {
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
  final cCategoria = coluna(nomes, 'categoria|grupo|classificacao');
  var cNome = coluna(
    nomes,
    'descricao|historico|nome|item|gasto|despesa|conta|compra|produto|local|'
    'estabelecimento|lancamento|o que|referente|titulo|detalhe',
  );
  if (cNome < 0) cNome = cCategoria;
  return [
    for (final l in tabela.skip(topo + 1))
      if (lerData(_celula(l, cData)) case final data?)
        if (lerValor(_celula(l, cValor)) case final valor?)
          (
            data: data,
            valor: valor,
            descricao: _celula(l, cNome),
            categoria: _celula(l, cCategoria),
            tipo: _celula(l, cTipo),
          ),
  ];
}

// ------------------------- UM MÊS POR COLUNA --------------------------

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

List<_Linha> _porMes(Tabela tabela, DateTime hoje) {
  final topo = tabela.indexWhere(
    (l) => l.where((c) => _lerMes(c) != null).length >= 2,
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
  final linhas = <_Linha>[];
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
        mes: ?lerValor(_celula(l, i)),
    };
    if (valores.isEmpty) {
      tipo = nome;
      continue;
    }
    // Porcentagem não é dinheiro.
    if (nome.contains('%')) continue;
    for (final MapEntry(key: mes, value: valor) in valores.entries) {
      linhas.add((
        data: mes,
        valor: valor,
        descricao: nome,
        categoria: '',
        tipo: _entrada.hasMatch(simplificar(nome)) ? nome : tipo,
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
                if (n == null || !datas.contains(estilo)) return v;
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

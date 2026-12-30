// =====================================================================
// transacao.dart: O "MODELO" do app.
// Só a REGRA DE NEGÓCIO: o que é um lançamento, como somar e como
// formatar. Nada de tela aqui (nenhum import do Flutter), por isso dá
// para testar este arquivo sozinho.
// =====================================================================

import 'dart:math';

// As categorias mudam com o tipo: ninguém recebe dinheiro de "Transporte".
const List<String> categoriasDeGasto = [
  'Alimentação',
  'Transporte',
  'Moradia',
  'Saúde',
  'Lazer',
  'Estudos',
  'Outros',
];
const List<String> categoriasDeEntrada = [
  'Salário',
  'Freela',
  'Presente',
  'Reembolso',
  'Outros',
];

// De que bolso é o dinheiro. Quem tem um negócio vê os dois juntos ou
// separados; para os outros, só existe `tudo`.
enum Lado { tudo, pessoal, trabalho }

// Dinheiro que passa do negócio para a pessoa. É UM lançamento só: visto do
// negócio, saiu; visto da pessoa, entrou; no total, não aconteceu nada.
const categoriaDaRetirada = 'Retirada do negócio';

// O lançamento que faz o saldo do app bater com o do banco. Não é dinheiro que
// entrou nem que saiu no mês.
const nomeDoAcerto = 'Saldo inicial';

// Nome -> ícone das categorias que a pessoa criou. Quem preenche é a Carteira;
// fica aqui para tema.dart achar o ícone só pelo nome.
Map<String, String> iconesCriados = {};

// Que horas são? Tudo o que depende de "hoje" pergunta aqui, e assim os testes
// conseguem fixar o dia.
DateTime Function() relogio = DateTime.now;

int _ultimoId = 0;

// Cria um id que nunca se repete neste aparelho (a hora, sempre crescendo).
int novoId() {
  final agora = DateTime.now().microsecondsSinceEpoch;
  return _ultimoId = agora > _ultimoId ? agora : _ultimoId + 1;
}

// Código que nunca se repete em aparelho NENHUM (UUID versão 4). Com ele, a
// API sabe que um lançamento reenviado é o mesmo, e não um novo.
String novoCodigo() {
  final sorteio = Random.secure();
  final b = List.generate(16, (_) => sorteio.nextInt(256));
  b[6] = b[6] & 0x0f | 0x40;
  b[8] = b[8] & 0x3f | 0x80;
  final h = b.map((n) => n.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}

// Posição dentro de uma compra parcelada, como "2 de 3".
class Parcela {
  final String compra; // o mesmo código em todas as parcelas da compra
  final int numero, total;
  const Parcela(this.compra, this.numero, this.total);

  Map<String, dynamic> paraMapa() => {
    'parcelamentoId': compra,
    'numero': numero,
    'total': total,
  };

  static Parcela? deMapa(Map<String, dynamic>? mapa) => mapa == null
      ? null
      : Parcela(
          mapa['parcelamentoId'] as String,
          mapa['numero'] as int,
          mapa['total'] as int,
        );
}

// O que só alguns gastos têm. Fica junto para não pesar nos outros.
class Detalhes {
  final DateTime? devolverAte; // compra pela internet dá para desistir
  final DateTime? garantiaAte;
  final int? consumo; // kWh ou m³ da conta, em centésimos
  final bool golpe; // a pessoa não reconhece este gasto
  const Detalhes({
    this.devolverAte,
    this.garantiaAte,
    this.consumo,
    this.golpe = false,
  });

  bool get vazio =>
      devolverAte == null && garantiaAte == null && consumo == null && !golpe;

  Map<String, dynamic> paraMapa() => {
    'devolverAte': devolverAte == null ? null : diaIso(devolverAte!),
    'garantiaAte': garantiaAte == null ? null : diaIso(garantiaAte!),
    'consumo': consumo == null ? null : consumo! / 100,
    'golpe': golpe,
  };

  static Detalhes? deMapa(Map<String, dynamic>? m) {
    if (m == null) return null;
    DateTime? dia(String nome) =>
        m[nome] == null ? null : DateTime.parse(m[nome] as String);
    final d = Detalhes(
      devolverAte: dia('devolverAte'),
      garantiaAte: dia('garantiaAte'),
      consumo: m['consumo'] == null ? null : emCentavos(m['consumo'] as num),
      golpe: m['golpe'] as bool? ?? false,
    );
    return d.vazio ? null : d;
  }
}

class Transacao {
  final int id; // a linha da tela; só vale neste aparelho
  final String codigo; // o lançamento em si; vale em todos os aparelhos
  final String descricao;
  // Dinheiro em CENTAVOS inteiros: double erra conta (0.1 + 0.2 != 0.3).
  final int centavos; // sempre positivo
  final bool ehEntrada; // true = dinheiro entrando, false = gasto
  final String categoria;
  final DateTime data;
  final Parcela? parcela; // null quando foi à vista
  final String? cartao; // código do cartão; null quando saiu da conta
  final String? devedor; // quem vai devolver este dinheiro
  final bool trabalho; // é do negócio, e não da casa
  final Detalhes? detalhes;
  final bool exemplo; // veio do botão "Ver com exemplos"

  Transacao({
    int? id,
    String? codigo,
    required this.descricao,
    required this.centavos,
    required this.ehEntrada,
    required this.categoria,
    required this.data,
    this.parcela,
    this.cartao,
    this.devedor,
    this.trabalho = false,
    this.detalhes,
    this.exemplo = false,
  }) : id = id ?? novoId(),
       codigo = codigo ?? novoCodigo();

  // Positivo se entrou, negativo se saiu.
  int get comSinal => ehEntrada ? centavos : -centavos;

  bool get ehRetirada => categoria == categoriaDaRetirada;

  // A mesma retirada vista de cada lado. O que se guarda é sempre a `real`.
  Transacao get _recebida => com({'ehEntrada': true, 'trabalho': false});
  Transacao get real =>
      ehRetirada ? com({'ehEntrada': false, 'trabalho': true}) : this;

  Transacao comDetalhe(String nome, Object? valor) => com({
    'detalhes': {...?detalhes?.paraMapa(), nome: valor},
  });

  // Uma cópia com alguns campos trocados.
  Transacao com(Map<String, dynamic> campos) =>
      Transacao.deMapa({...paraMapa(), ...campos});

  Map<String, dynamic> paraMapa() => {
    'id': id,
    'codigo': codigo,
    'descricao': descricao,
    'centavos': centavos,
    'ehEntrada': ehEntrada,
    'categoria': categoria,
    'data': data.toIso8601String(),
    if (parcela != null) 'parcela': parcela!.paraMapa(),
    'cartao': ?cartao,
    'devedor': ?devedor,
    if (trabalho) 'trabalho': true,
    'detalhes': ?detalhes?.paraMapa(),
    if (exemplo) 'exemplo': true,
  };

  // Lê também o formato da versão 1.0, que salvava "valor" em reais e sem id.
  factory Transacao.deMapa(Map<String, dynamic> mapa) => Transacao(
    id: mapa['id'] as int?,
    codigo: mapa['codigo'] as String?,
    descricao: mapa['descricao'] as String,
    centavos:
        mapa['centavos'] as int? ?? ((mapa['valor'] as num) * 100).round(),
    ehEntrada: mapa['ehEntrada'] as bool,
    categoria: mapa['categoria'] as String,
    data: DateTime.parse(mapa['data'] as String),
    parcela: Parcela.deMapa(mapa['parcela'] as Map<String, dynamic>?),
    cartao: mapa['cartao'] as String?,
    devedor: mapa['devedor'] as String?,
    trabalho: mapa['trabalho'] as bool? ?? false,
    detalhes: Detalhes.deMapa(mapa['detalhes'] as Map<String, dynamic>?),
    exemplo: mapa['exemplo'] as bool? ?? false,
  );

  // O formato da API: reais, dia sem hora e o tipo por extenso.
  Map<String, dynamic> paraApi() => {
    'codigo': codigo,
    'descricao': descricao,
    'valor': centavos / 100,
    'data': diaIso(data),
    'categoria': categoria,
    'tipo': ehEntrada ? 'RECEITA' : 'DESPESA',
    'parcela': parcela?.paraMapa(),
    'cartao': cartao,
    'devedor': devedor,
    'trabalho': trabalho,
    'detalhes': detalhes?.paraMapa(),
  };

  factory Transacao.daApi(Map<String, dynamic> mapa, {Transacao? local}) {
    final dia = DateTime.parse(mapa['data'] as String);
    return Transacao(
      id: local?.id,
      codigo: mapa['codigo'] as String,
      descricao: mapa['descricao'] as String,
      centavos: emCentavos(mapa['valor'] as num),
      ehEntrada: mapa['tipo'] == 'RECEITA',
      categoria: mapa['categoria'] as String,
      // A API guarda só o dia; a hora deste aparelho mantém a ordem da lista.
      data: local != null && mesmoDia(local.data, dia) ? local.data : dia,
      parcela: Parcela.deMapa(mapa['parcela'] as Map<String, dynamic>?),
      cartao: mapa['cartao'] as String?,
      devedor: mapa['devedor'] as String?,
      trabalho: mapa['trabalho'] as bool? ?? false,
      detalhes: Detalhes.deMapa(mapa['detalhes'] as Map<String, dynamic>?),
    );
  }
}

// A lista como ela é vista de cada lado, na mesma ordem.
List<Transacao> verDe(Iterable<Transacao> lista, Lado lado) => [
  for (final t in lista)
    ?switch (lado) {
      Lado.tudo => t.ehRetirada ? null : t,
      Lado.trabalho => t.trabalho ? t : null,
      Lado.pessoal =>
        t.ehRetirada
            ? t._recebida
            : t.trabalho
            ? null
            : t,
    },
];

// ----------------------------- PARCELAS ------------------------------

// 100,00 em 3x não dá 33,33 cada: sobra um centavo. Quem sobra vai para as
// primeiras parcelas (33,34 + 33,33 + 33,33), e a soma é sempre o total.
List<int> dividir(int centavos, int vezes) => [
  for (var i = 0; i < vezes; i++)
    centavos ~/ vezes + (i < centavos % vezes ? 1 : 0),
];

// "2x de R$ 50,00" ou "1x de R$ 33,34 e 2x de R$ 33,33".
String descreverParcelas(int centavos, int vezes) {
  final base = centavos ~/ vezes, sobra = centavos % vezes;
  if (sobra == 0) return '${vezes}x de ${formatarDinheiro(base)}';
  return '${sobra}x de ${formatarDinheiro(base + 1)} e '
      '${vezes - sobra}x de ${formatarDinheiro(base)}';
}

// Uma compra vira um lançamento por mês. Conta sempre da primeira data:
// 31/jan, 28/fev, 31/mar, sem "grudar" no dia 28.
List<Transacao> parcelar(Transacao compra, int vezes) {
  final codigoDaCompra = novoCodigo();
  final valores = dividir(compra.centavos, vezes);
  final d = compra.data;
  return [
    for (var i = 0; i < vezes; i++)
      Transacao(
        descricao: compra.descricao,
        centavos: valores[i],
        ehEntrada: compra.ehEntrada,
        categoria: compra.categoria,
        data: DateTime(
          d.year,
          d.month + i,
          min(d.day, diasNoMes(somarMeses(mesDe(d), i))),
          d.hour,
          d.minute,
          d.second,
        ),
        parcela: Parcela(codigoDaCompra, i + 1, vezes),
        cartao: compra.cartao,
        devedor: compra.devedor,
        trabalho: compra.trabalho,
        // Garantia é da compra, não de cada parcela.
        detalhes: i == 0 ? compra.detalhes : null,
      ),
  ];
}

// ------------------------------ LIMITES ------------------------------

enum Situacao { tranquilo, perto, estourado }

// A mesma regra da API: de 80% a 100% do limite já é "perto".
Situacao situacaoDoLimite(int gasto, int limite) => gasto > limite
    ? Situacao.estourado
    : gasto * 100 >= limite * 80
    ? Situacao.perto
    : Situacao.tranquilo;

// ------------------------------ CONTAS -------------------------------

int somar(Iterable<Transacao> lista, {required bool entrada}) => lista
    .where((t) => t.ehEntrada == entrada)
    .fold(0, (total, t) => total + t.centavos);

int saldo(Iterable<Transacao> lista) =>
    lista.fold(0, (total, t) => total + t.comSinal);

// Um mês é representado pelo seu dia 1. DateTime(2026, 0) vira dez/2025.
DateTime mesDe(DateTime data) => DateTime(data.year, data.month);
DateTime somarMeses(DateTime mes, int n) => DateTime(mes.year, mes.month + n);
int diasNoMes(DateTime mes) => DateTime(mes.year, mes.month + 1, 0).day;
DateTime soDia(DateTime data) => DateTime(data.year, data.month, data.day);
// Dia 31 num mês de 30 é o dia 30.
DateTime diaNoMes(DateTime mes, int dia) =>
    DateTime(mes.year, mes.month, min(dia, diasNoMes(mes)));
// Dias inteiros de uma data até a outra. Em UTC todo dia tem 24 horas, mesmo
// quando o relógio muda.
int diasAte(DateTime de, DateTime ate) => DateTime.utc(
  ate.year,
  ate.month,
  ate.day,
).difference(DateTime.utc(de.year, de.month, de.day)).inDays;
bool mesmoDia(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

List<Transacao> doMes(Iterable<Transacao> lista, DateTime mes) =>
    lista.where((t) => mesDe(t.data) == mes).toList();

// Gasto por categoria, da maior para a menor.
List<MapEntry<String, int>> porCategoria(Iterable<Transacao> lista) {
  final totais = <String, int>{};
  for (final t in lista.where((t) => !t.ehEntrada)) {
    totais[t.categoria] = (totais[t.categoria] ?? 0) + t.centavos;
  }
  return totais.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
}

// ---------------------------- FORMATAÇÃO -----------------------------

// O formato da API: reais e "2026-12-05".
int emCentavos(num reais) => (reais * 100).round();
String diaIso(DateTime data) => data.toIso8601String().substring(0, 10);

// 123450 vira "1.234,50".
String formatarNumero(int centavos) {
  final valor = centavos.abs();
  final inteiro = (valor ~/ 100).toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]}.',
  );
  return '$inteiro,${(valor % 100).toString().padLeft(2, '0')}';
}

// 12850 vira "128,5" e 12000 vira "120": medida, não dinheiro.
String formatarMedida(int centesimos) =>
    formatarNumero(centesimos).replaceFirst(RegExp(r',?0+$'), '');

// Sem os centavos, para tabelas estreitas: "1.235".
String formatarInteiro(int centavos) {
  final reais = (centavos / 100).round();
  final texto = formatarNumero(reais * 100);
  return '${reais < 0 ? '−' : ''}${texto.substring(0, texto.length - 3)}';
}

String formatarDinheiro(int centavos) =>
    '${centavos < 0 ? '− ' : ''}R\$ ${formatarNumero(centavos)}';

const _meses = [
  'janeiro',
  'fevereiro',
  'março',
  'abril',
  'maio',
  'junho',
  'julho',
  'agosto',
  'setembro',
  'outubro',
  'novembro',
  'dezembro',
];
const _diasDaSemana = ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom'];

String nomeDoMes(DateTime mes) => _meses[mes.month - 1];
String mesCurto(DateTime mes) => nomeDoMes(mes).substring(0, 3);

// "Dezembro", ou "Dezembro 2025" quando não é o ano atual.
String tituloDoMes(DateTime mes, DateTime hoje) {
  final nome = nomeDoMes(mes);
  final maiusculo = nome[0].toUpperCase() + nome.substring(1);
  return mes.year == hoje.year ? maiusculo : '$maiusculo ${mes.year}';
}

// "Hoje", "Ontem", "qui, 12 de dez" ou "12 de dez de 2025".
String formatarDia(DateTime data, DateTime hoje) {
  if (mesmoDia(data, hoje)) return 'Hoje';
  if (mesmoDia(data, DateTime(hoje.year, hoje.month, hoje.day - 1))) {
    return 'Ontem';
  }
  final dia = '${data.day} de ${mesCurto(data)}';
  return data.year == hoje.year
      ? '${_diasDaSemana[data.weekday - 1]}, $dia'
      : '$dia de ${data.year}';
}

// O banco escreve "Transferência enviada pelo Pix - Maria Silva - •••.123". Na
// tela, o que interessa é para quem foi. O que está guardado não muda.
final _aberturaDePix = RegExp(
  r'^(transfer[êe]ncia|transf\.?|pix|ted|doc)'
  r'( (enviad|recebid|realizad)[ao])?( (pelo|via|por|de|para) (pix|ted|doc))?'
  r'\s*[-:–]\s*',
  caseSensitive: false,
);
String nomeCurto(String descricao) {
  final resto = descricao.replaceFirst(_aberturaDePix, '');
  if (resto == descricao) return descricao;
  final nome = resto.split(' - ').first.trim();
  return nome.isEmpty ? descricao : nome;
}

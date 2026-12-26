// =====================================================================
// transacao.dart: O "MODELO" do app.
// Só a REGRA DE NEGÓCIO: o que é um lançamento, como somar e como
// formatar. Nada de tela aqui (nenhum import do Flutter), por isso dá
// para testar este arquivo sozinho.
// =====================================================================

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
  'Outros',
];

int _ultimoId = 0;

// Cria um id que nunca se repete neste aparelho (a hora, sempre crescendo).
int novoId() {
  final agora = DateTime.now().microsecondsSinceEpoch;
  return _ultimoId = agora > _ultimoId ? agora : _ultimoId + 1;
}

class Transacao {
  final int id; // identifica o lançamento ao editar, apagar e desfazer
  final String descricao;
  // Dinheiro em CENTAVOS inteiros: double erra conta (0.1 + 0.2 != 0.3).
  final int centavos; // sempre positivo
  final bool ehEntrada; // true = dinheiro entrando, false = gasto
  final String categoria;
  final DateTime data;
  final bool exemplo; // veio do botão "Ver com exemplos"

  Transacao({
    int? id,
    required this.descricao,
    required this.centavos,
    required this.ehEntrada,
    required this.categoria,
    required this.data,
    this.exemplo = false,
  }) : id = id ?? novoId();

  // Positivo se entrou, negativo se saiu.
  int get comSinal => ehEntrada ? centavos : -centavos;

  Map<String, dynamic> paraMapa() => {
    'id': id,
    'descricao': descricao,
    'centavos': centavos,
    'ehEntrada': ehEntrada,
    'categoria': categoria,
    'data': data.toIso8601String(),
    if (exemplo) 'exemplo': true,
  };

  // Lê também o formato da versão 1.0, que salvava "valor" em reais e sem id.
  factory Transacao.deMapa(Map<String, dynamic> mapa) => Transacao(
    id: mapa['id'] as int?,
    descricao: mapa['descricao'] as String,
    centavos:
        mapa['centavos'] as int? ?? ((mapa['valor'] as num) * 100).round(),
    ehEntrada: mapa['ehEntrada'] as bool,
    categoria: mapa['categoria'] as String,
    data: DateTime.parse(mapa['data'] as String),
    exemplo: mapa['exemplo'] as bool? ?? false,
  );
}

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
bool mesmoDia(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

List<Transacao> doMes(Iterable<Transacao> lista, DateTime mes) =>
    lista.where((t) => mesDe(t.data) == mes).toList();

// Quanto já tinha sido gasto ao fim de cada dia: [dia 1, dia 1+2, ...].
List<int> gastoAcumulado(
  Iterable<Transacao> lista,
  DateTime mes, {
  required int ateDia,
}) {
  final porDia = List.filled(ateDia, 0);
  for (final t in doMes(lista, mes)) {
    if (!t.ehEntrada && t.data.day <= ateDia) {
      porDia[t.data.day - 1] += t.centavos;
    }
  }
  for (var i = 1; i < ateDia; i++) {
    porDia[i] += porDia[i - 1];
  }
  return porDia;
}

// Gasto por categoria, da maior para a menor.
List<MapEntry<String, int>> porCategoria(Iterable<Transacao> lista) {
  final totais = <String, int>{};
  for (final t in lista.where((t) => !t.ehEntrada)) {
    totais[t.categoria] = (totais[t.categoria] ?? 0) + t.centavos;
  }
  return totais.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
}

// ---------------------------- FORMATAÇÃO -----------------------------

// 123450 vira "1.234,50".
String formatarNumero(int centavos) {
  final valor = centavos.abs();
  final inteiro = (valor ~/ 100).toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]}.',
  );
  return '$inteiro,${(valor % 100).toString().padLeft(2, '0')}';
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

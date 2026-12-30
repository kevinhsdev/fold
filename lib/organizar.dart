// =====================================================================
// organizar.dart: põe cada coisa que veio de fora no seu lugar.
//  - o que já aconteceu é um lançamento;
//  - o que ainda vai vencer fica em Contas, para marcar quando pagar;
//  - o que volta todo mês (salário, aluguel, empréstimo) é conta fixa.
// Só regra, sem tela. Um "a pagar" de uma vez só é uma conta fixa que começa
// e acaba no mesmo mês: assim a baixa, o lembrete e a conta na internet
// funcionam sem nada novo.
// =====================================================================

import 'assinaturas.dart' show chaveDaAssinatura;
import 'extrato.dart';
import 'planejamento.dart';
import 'transacao.dart';

// ------------------------------- NOMES -------------------------------

final _renda = RegExp(
  r'\b(salarios?|proventos|remuneracao|aposentadoria|inss|pensao|pro labore|'
  r'folha de pagamento)\b',
);
final _contaDeTodoMes = RegExp(
  r'\b(aluguel|condominio|imobiliaria|luz|energia|enel|cpfl|sabesp|internet|'
  r'telefone|vivo|claro|tim|mensalidade|faculdade|escola|creche|academia|'
  r'plano de saude|convenio|seguro|emprestimo|financiamento|consorcio|'
  r'netflix|spotify|disney|globoplay|hbo|deezer|youtube)\b',
);
// Tem parcela para acabar: não se inventa que continua para sempre.
final _divida = RegExp(
  r'\b(emprestimos?|financiamentos?|consorcios?|parcelas?|parcelad[oa]|'
  r'carne|acordo|dividas?|renegocia\w*)\b',
);
final _numeroDaParcela = RegExp(r'\bparc(ela)?\b|\d+\s*(/|de)\s*\d+');

bool ehDivida(String nome) => _divida.hasMatch(simplificar(nome));

// O nome sozinho já diz que volta todo mês. Empréstimo que ENTROU não: é
// dinheiro de uma vez só.
bool nomeDeContaFixa(String nome, {required bool ehEntrada}) =>
    (ehEntrada ? _renda : _contaDeTodoMes).hasMatch(simplificar(nome));

// ------------------------------- FIXAS -------------------------------

// Uma conta com o valor de cada mês. Se o valor muda, é uma regra para cada
// valor, todas com o mesmo começo de código: o mês pago continua pago mesmo
// que o valor dos outros mude.
List<Fixa> fixasDosMeses({
  required String codigo,
  required Map<DateTime, int> valores,
  required String descricao,
  required String categoria,
  required int dia,
  required bool ehEntrada,
  bool semFim = false,
  bool automatica = false,
  String? cartao,
  bool trabalho = false,
}) {
  final meses = valores.keys.toList()..sort();
  final porValor = <int, List<DateTime>>{};
  for (final m in meses) {
    (porValor[valores[m]!] ??= []).add(m);
  }
  return [
    for (final (k, MapEntry(key: centavos, value: deles))
        in porValor.entries.indexed)
      Fixa(
        codigo: raizDe(codigo) + '$k'.padLeft(6, '0'),
        descricao: descricao,
        categoria: categoria,
        centavos: centavos,
        dia: dia,
        ehEntrada: ehEntrada,
        inicio: deles.first,
        fim: semFim && deles.last == meses.last ? null : deles.last,
        automatica: automatica,
        cartao: cartao,
        trabalho: trabalho,
        pulados: {
          for (
            var m = deles.first;
            m.isBefore(deles.last);
            m = somarMeses(m, 1)
          )
            if (!deles.contains(m)) m,
        },
      ),
  ];
}

// "Dentista 300, dia 12 de janeiro": fica a pagar. Em mais de uma vez, um
// pedaço em cada mês.
List<Fixa> agendar(Transacao t, [int vezes = 1]) => fixasDosMeses(
  codigo: t.codigo,
  valores: {
    for (final (i, centavos) in dividir(t.centavos, vezes).indexed)
      somarMeses(mesDe(t.data), i): centavos,
  },
  descricao: t.descricao,
  categoria: t.categoria,
  dia: t.data.day,
  ehEntrada: t.ehEntrada,
  trabalho: t.trabalho,
);

// Marcar para depois só faz sentido fora do cartão: nele, quem se paga é a
// fatura. O que alguém vai devolver, ou tem garantia, continua lançamento,
// porque a conta fixa não guarda isso.
bool podeAgendar(Transacao t, DateTime hoje) =>
    diasAte(hoje, t.data) > 0 &&
    t.cartao == null &&
    t.parcela == null &&
    t.devedor == null &&
    t.detalhes == null;

// ------------------------------ PLANILHA -----------------------------

// Uma linha da planilha do ano: "Empréstimo", com o valor de cada mês.
class ContaLida {
  final String codigo;
  final Map<DateTime, Transacao> meses;
  final bool semFim;
  ContaLida(this.codigo, this.meses, {required this.semFim});

  Transacao get _t => meses.values.first;
  String get nome => _t.descricao;
  bool get ehEntrada => _t.ehEntrada;
  // Dia 31 vira 28 em fevereiro: o maior é o que estava escrito.
  int get dia =>
      meses.values.map((t) => t.data.day).reduce((a, b) => a > b ? a : b);

  late String categoria = _t.categoria;
  late bool trabalho = _t.trabalho;
  String? cartao;
  bool automatica = false;
  bool pago = false; // a deste mês
  Fixa? jaTem; // ela já tinha cadastrado: vale a dela
  // O que o app já sabe que foi pago, pelo extrato ou porque ela digitou.
  Map<DateTime, Transacao> jaLancados = const {};
  Set<DateTime> abertos = const {}; // os meses que vão para Contas

  bool abertaEm(DateTime mes) => jaTem == null && abertos.contains(mes);

  List<Fixa> get fixas => jaTem != null || abertos.isEmpty
      ? const []
      : fixasDosMeses(
          codigo: codigo,
          valores: {
            for (final MapEntry(key: m, value: t) in meses.entries)
              if (abertos.contains(m)) m: t.centavos,
          },
          descricao: nome,
          categoria: categoria,
          dia: dia,
          ehEntrada: ehEntrada,
          semFim: semFim,
          cartao: cartao,
          automatica: automatica,
          trabalho: trabalho,
        );
}

String codigoDaConta(String nome, bool ehEntrada, int n) =>
    codigoDe('plano|conta|${simplificar(nome)}|$ehEntrada|$n');

// Junta as linhas de mesmo nome, mês a mês. Duas "Outras entradas" no mesmo
// mês são duas contas.
List<ContaLida> juntarContas(Iterable<Transacao> lancamentos) {
  final vezes = <String, int>{};
  final linhas = <String, Map<DateTime, Transacao>>{};
  for (final t in lancamentos) {
    if (t.cartao != null || t.parcela != null || t.devedor != null) continue;
    final mes = mesDe(t.data);
    final chave = '${simplificar(t.descricao)}|${t.ehEntrada}|$mes';
    final n = vezes[chave] = (vezes[chave] ?? 0) + 1;
    (linhas[codigoDaConta(t.descricao, t.ehEntrada, n)] ??= {})[mes] = t;
  }
  final ultimo = linhas.values
      .expand((l) => l.keys)
      .fold(DateTime(0), (a, b) => b.isAfter(a) ? b : a);
  return [
    for (final MapEntry(key: codigo, value: meses) in linhas.entries)
      ContaLida(
        codigo,
        meses,
        // Igual nos dois últimos meses da planilha: a planilha acabou, a conta
        // não. Dívida só vai até onde está escrito.
        semFim:
            !ehDivida(meses.values.first.descricao) &&
            meses[ultimo] != null &&
            meses[ultimo]!.centavos == meses[somarMeses(ultimo, -1)]?.centavos,
      ),
  ];
}

// ------------------------------ EXTRATO ------------------------------

// Acha o que volta todo mês e marca a cobrança mais nova de cada um: pelo
// nome, ou porque já veio três meses seguidos com quase o mesmo valor.
void marcarTodoMes(List<ItemParaImportar> itens, Panorama panorama) {
  final hoje = panorama.hoje;
  String chaveDe(String nome, bool entrada) =>
      '$entrada|${chaveDaAssinatura(nome)}';
  final cadastradas = {
    for (final f in panorama.fixas)
      if (f.fim == null || !f.fim!.isBefore(mesDe(hoje)))
        chaveDe(f.descricao, f.ehEntrada),
  };
  final grupos = <String, List<ItemParaImportar>>{};
  for (final i in itens) {
    i.todoMes = false;
    if (i.motivo != Motivo.novo || i.fixa != null || i.faltaConta) continue;
    if (chaveDaAssinatura(i.linha.descricao).isEmpty) continue;
    (grupos[chaveDe(i.linha.descricao, i.linha.ehEntrada)] ??= []).add(i);
  }
  for (final MapEntry(key: chave, value: grupo) in grupos.entries) {
    if (cadastradas.contains(chave)) continue;
    final nome = grupo.first.linha.descricao;
    // "Loja 3/10" acaba sozinha.
    if (_numeroDaParcela.hasMatch(simplificar(nome)) && !ehDivida(nome)) {
      continue;
    }
    // Vários meses já escritos para a frente: eles dizem até quando vai.
    if (grupo.where((i) => i.pendente).length > 1) continue;
    final vistas = [
      for (final i in grupo) (data: i.linha.data, valor: i.linha.centavos),
      for (final t in panorama.lista)
        if (chaveDe(t.descricao, t.ehEntrada) == chave)
          (data: t.data, valor: t.centavos),
    ]..sort((a, b) => b.data.compareTo(a.data));
    final novo = grupo.reduce(
      (a, b) => b.linha.data.isAfter(a.linha.data) ? b : a,
    );
    if (vistas.first.data.isAfter(novo.linha.data)) continue;
    if (diasAte(novo.linha.data, hoje) > 45) continue; // já parou
    // Duas no mesmo mês não é conta do mês, é compra repetida.
    final meses = {for (final v in vistas) mesDe(v.data)};
    if (meses.length < vistas.length) continue;
    var seguidas = 1;
    for (var i = 1; i < vistas.length; i++) {
      final (agora, antes) = (vistas[i - 1], vistas[i]);
      final dias = diasAte(antes.data, agora.data);
      if (dias < 25 || dias > 36) break;
      if ((agora.valor - antes.valor).abs() * 10 > antes.valor) break;
      seguidas++;
    }
    novo.todoMes =
        nomeDeContaFixa(nome, ehEntrada: novo.linha.ehEntrada) || seguidas >= 3;
  }
}

// O que estes itens deixam em Contas: os que ainda vão vencer e os de todo mês.
List<Fixa> contasDosItens(
  Iterable<ItemParaImportar> itens,
  DateTime hoje, [
  String? cartao,
]) {
  final fixas = <Fixa>[];
  final grupos = <String, List<ItemParaImportar>>{};
  final vezes = <String, int>{};
  for (final i in itens) {
    final l = i.linha;
    if (i.todoMes) {
      var inicio = i.pendente ? mesDe(l.data) : somarMeses(mesDe(l.data), 1);
      // Extrato antigo: a próxima é a que ainda não passou.
      while (!i.pendente &&
          diaNoMes(inicio, l.data.day).isBefore(soDia(hoje))) {
        inicio = somarMeses(inicio, 1);
      }
      fixas.add(
        Fixa(
          codigo: codigoDe('todo mês|${l.codigo}'),
          descricao: l.descricao,
          categoria: i.categoria,
          centavos: l.centavos,
          dia: l.data.day,
          ehEntrada: l.ehEntrada,
          inicio: inicio,
          cartao: cartao,
          automatica: cartao != null, // no cartão a cobrança vem sozinha
          trabalho: i.trabalho,
        ),
      );
    } else if (i.pendente) {
      final chave =
          '${simplificar(l.descricao)}|${l.ehEntrada}|${l.data.day}|${i.categoria}|${i.trabalho}';
      final n = vezes['$chave|${mesDe(l.data)}'] =
          (vezes['$chave|${mesDe(l.data)}'] ?? 0) + 1;
      (grupos['$chave|$n'] ??= []).add(i);
    }
  }
  for (final g in grupos.values) {
    final i = g.reduce((a, b) => b.linha.data.isBefore(a.linha.data) ? b : a);
    fixas.addAll(
      fixasDosMeses(
        codigo: codigoDe('a pagar|${i.linha.codigo}'),
        valores: {for (final x in g) mesDe(x.linha.data): x.linha.centavos},
        descricao: i.linha.descricao,
        categoria: i.categoria,
        dia: i.linha.data.day,
        ehEntrada: i.linha.ehEntrada,
        trabalho: i.trabalho,
      ),
    );
  }
  return fixas;
}

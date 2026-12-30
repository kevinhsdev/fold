// =====================================================================
// descobertas.dart: o que o Fold percebe sozinho olhando os lançamentos.
// Compra estranha, parcelas que acabam, prazos, conta de luz, quem demora
// para pagar e quanto dá para tirar do negócio. Só regra, sem tela.
// =====================================================================

import 'dart:math';
import 'assinaturas.dart' show chaveDaAssinatura;
import 'extrato.dart' show simplificar;
import 'planejamento.dart';
import 'transacao.dart';

// --------------------------- COMPRA ESTRANHA -------------------------

enum Alarme { repetida, acima, lugarNovo }

class Estranha {
  final Transacao t;
  final Alarme alarme;
  final int comum; // o que costuma ser: o de sempre ali, ou o maior gasto
  const Estranha(this.t, this.alarme, [this.comum = 0]);
}

// Olha só a última semana. Precisa de histórico para achar algo "fora do
// normal", então fica quieto enquanto não conhece a pessoa.
List<Estranha> acharEstranhas(
  Iterable<Transacao> lista,
  Iterable<String> marcados, // códigos de contas fixas e anuais
  DateTime hoje, {
  Set<String> conhecidos = const {},
}) {
  final raizes = marcados.map(raizDe).toSet();
  final gastos = [
    for (final t in lista)
      if (!t.ehEntrada &&
          !t.ehRetirada &&
          t.descricao != nomeDoAcerto &&
          !raizes.contains(raizDe(t.codigo)) &&
          diasAte(t.data, hoje) >= 0)
        t,
  ];
  // O valor da compra inteira, não o da parcela.
  int cheio(Transacao t) => t.centavos * (t.parcela?.total ?? 1);
  final achadas = <Estranha>[];
  for (final t in gastos) {
    if (diasAte(t.data, hoje) > 7 || (t.parcela?.numero ?? 1) > 1) continue;
    if (conhecidos.contains(t.codigo) || (t.detalhes?.golpe ?? false)) continue;
    final chave = chaveDaAssinatura(t.descricao);
    final antes = [
      for (final x in gastos)
        if (x.codigo != t.codigo &&
            (x.parcela?.numero ?? 1) == 1 &&
            !x.data.isAfter(t.data))
          x,
    ];
    final aqui = antes
        .where((x) => chaveDaAssinatura(x.descricao) == chave)
        .toList();
    // Dois ônibus no mesmo dia são normais; duas compras de 80, nem sempre.
    final gemea = aqui.any(
      (x) =>
          mesmoDia(x.data, t.data) &&
          x.centavos == t.centavos &&
          x.cartao == t.cartao &&
          // No mesmo instante as duas se acusariam: fala só da mais nova.
          (x.data != t.data || x.id < t.id),
    );
    if (gemea && t.centavos >= 2000) {
      achadas.add(Estranha(t, Alarme.repetida));
    } else if (aqui.length >= 3) {
      final valores = [for (final x in aqui) cheio(x)]..sort();
      final comum = valores[valores.length ~/ 2];
      if (cheio(t) > comum * 3 && cheio(t) - comum >= 5000) {
        achadas.add(Estranha(t, Alarme.acima, comum));
      }
    } else if (aqui.isEmpty && antes.length >= 20) {
      final maior = antes.map(cheio).reduce(max);
      if (cheio(t) >= 15000 && cheio(t) > maior) {
        achadas.add(Estranha(t, Alarme.lugarNovo, maior));
      }
    }
  }
  return achadas;
}

// O prazo para contestar um Pix no banco: 80 dias depois da transferência.
// Fonte: Agência Brasil, 1º/9/2026 (Mecanismo Especial de Devolução).
const diasParaContestar = 80;
int restaParaContestar(Transacao t, DateTime hoje) =>
    diasParaContestar - diasAte(t.data, hoje);

// O dinheiro voltou: uma entrada ligada a este gasto, como no reembolso. Em
// compra parcelada, uma para cada parcela. No cartão ela é um estorno: diminui
// a fatura em vez de cair na conta. A parcela que ainda vai ser cobrada é
// estornada na própria fatura.
List<Transacao> devolver(Transacao t, Panorama tudo) {
  final hoje = tudo.hoje;
  final compra = t.parcela?.compra;
  final partes = compra == null
      ? [t]
      : tudo.lista.where((x) => x.parcela?.compra == compra);
  final faturas = {
    for (final f in tudo.faturas())
      for (final x in f.itens) x.codigo: f,
  };
  DateTime dia(Transacao x) {
    final f = faturas[x.codigo];
    if (f == null) return x.data.isAfter(hoje) ? x.data : hoje;
    final fecha = f.fechamento;
    return f.mes.isAfter(f.cartao.faturaDe(hoje))
        ? DateTime(fecha.year, fecha.month, fecha.day - 1, 12)
        : hoje;
  }

  return [
    for (final x in partes)
      Transacao(
        codigo: codigoDoReembolso(x.codigo),
        descricao: 'Devolução: ${x.descricao}',
        centavos: x.centavos,
        ehEntrada: true,
        categoria: 'Reembolso',
        data: dia(x),
        cartao: x.cartao,
        trabalho: x.trabalho,
      ),
  ];
}

// ------------------------ CALENDÁRIO DA LIBERDADE --------------------

class Fim {
  final String nome;
  final int porMes; // o que deixa de sair
  final DateTime livre; // o primeiro mês sem ela
  final int faltam; // parcelas, contando a deste mês
  const Fim(this.nome, this.porMes, this.livre, this.faltam);
}

// Tudo o que tem data para acabar: compras parceladas e contas fixas com fim.
List<Fim> calendarioDaLiberdade(Panorama p) {
  final atual = mesDe(p.hoje);
  // Parcela no cartão pesa no mês da fatura; na conta, no próprio mês.
  final faturaDe = {
    for (final f in p.faturas())
      for (final t in f.itens) t.codigo: f,
  };
  final compras = <String, List<(DateTime, Transacao)>>{};
  for (final t in p.lista) {
    if (t.parcela == null || t.ehEntrada || t.devedor != null) continue;
    final fatura = faturaDe[t.codigo];
    final mes = fatura?.mes ?? mesDe(t.data);
    if (mes.isBefore(atual) || (fatura?.paga ?? false)) continue;
    if (fatura == null && diasAte(t.data, p.hoje) > 0) continue;
    (compras[t.parcela!.compra] ??= []).add((mes, t));
  }
  return [
    for (final itens in compras.values)
      () {
        itens.sort((a, b) => a.$1.compareTo(b.$1));
        final (ultimo, t) = itens.last;
        return Fim(
          t.descricao,
          t.centavos,
          somarMeses(ultimo, 1),
          itens.length,
        );
      }(),
    for (final f in p.fixas)
      if (f.fim != null && !f.umaVez && !f.ehEntrada && !f.fim!.isBefore(atual))
        Fim(
          f.descricao,
          f.centavos,
          somarMeses(f.fim!, 1),
          (f.fim!.year - atual.year) * 12 + f.fim!.month - atual.month + 1,
        ),
  ]..sort((a, b) => a.livre.compareTo(b.livre));
}

// ------------------------------- PRAZOS ------------------------------

typedef Prazo = ({Transacao t, bool troca, DateTime ate, int dias});

// O que ainda dá para devolver ou acionar a garantia, do mais urgente ao menos.
List<Prazo> prazosAbertos(Iterable<Transacao> lista, DateTime hoje) => [
  for (final t in lista)
    if (t.detalhes case final d?) ...[
      if (d.devolverAte case final ate? when diasAte(hoje, ate) >= 0)
        (t: t, troca: true, ate: ate, dias: diasAte(hoje, ate)),
      if (d.garantiaAte case final ate? when diasAte(hoje, ate) >= 0)
        (t: t, troca: false, ate: ate, dias: diasAte(hoje, ate)),
    ],
]..sort((a, b) => a.dias.compareTo(b.dias));

// ---------------------------- QUEM ME DEVE ---------------------------

// O que esperar de alguém antes de comprar de novo para ela.
({int deve, int? dias, int vezes}) historicoDe(
  String nome,
  Iterable<Transacao> lista,
  DateTime hoje,
) {
  final porCodigo = {for (final t in lista) t.codigo: t};
  final chave = simplificar(nome);
  var deve = 0;
  final demoras = <int>[];
  for (final t in lista) {
    if (t.ehEntrada || t.devedor == null) continue;
    if (simplificar(t.devedor!) != chave) continue;
    final volta = porCodigo[codigoDoReembolso(t.codigo)];
    volta == null
        ? deve += t.centavos
        : demoras.add(max(0, diasAte(t.data, volta.data)));
  }
  return (
    deve: deve,
    dias: demoras.isEmpty
        ? null
        : (demoras.reduce((a, b) => a + b) / demoras.length).round(),
    vezes: demoras.length,
  );
}

// ---------------------------- LUZ E ÁGUA -----------------------------

// Em que se mede esta conta, ou null se não for luz, água nem gás.
String? unidadeDe(String descricao) {
  final palavras = simplificar(descricao).split(RegExp('[^a-z]+'));
  bool tem(String nomes) => nomes.split(' ').any(palavras.contains);
  if (tem('luz energia eletricidade enel edp cpfl cemig light copel celpe')) {
    return 'kWh';
  }
  return tem('agua sabesp saneamento gas comgas copasa cedae') ? 'm³' : null;
}

// A diferença entre duas contas, separada em duas: a parte de quem gastou
// mais e a parte de quem cobrou mais caro. As duas somadas dão a diferença.
class Consumo {
  final Transacao antes, agora;
  const Consumo(this.antes, this.agora);

  int get _antes => antes.detalhes!.consumo!;
  int get _agora => agora.detalhes!.consumo!;
  int get diferenca => agora.centavos - antes.centavos;
  int get aMais => _agora - _antes; // consumo, em centésimos
  int get porUso => (aMais * antes.centavos / _antes).round();
  int get porPreco => diferenca - porUso;
  // Quanto subiu o preço de cada kWh ou m³, em porcento.
  int get tarifa =>
      ((agora.centavos / _agora) / (antes.centavos / _antes) * 100 - 100)
          .round();
}

// Para cada conta com consumo anotado, da mais nova para a mais antiga.
List<List<Transacao>> contasComConsumo(Iterable<Transacao> lista) {
  final grupos = <String, List<Transacao>>{};
  for (final t in lista) {
    if ((t.detalhes?.consumo ?? 0) <= 0 || t.ehEntrada || t.centavos == 0) {
      continue;
    }
    (grupos[chaveDaAssinatura(t.descricao)] ??= []).add(t);
  }
  return [
    for (final g in grupos.values) g..sort((a, b) => b.data.compareTo(a.data)),
  ];
}

// --------------------------- SALÁRIO PRÓPRIO -------------------------

class SalarioProprio {
  final int media; // o que o negócio deixou por mês
  final int sugerido;
  final int colchao; // para os meses fracos não faltar
  final int pior;
  final DateTime mesPior;
  final int meses; // quantos entraram na conta
  const SalarioProprio({
    required this.media,
    required this.sugerido,
    required this.colchao,
    required this.pior,
    required this.mesPior,
    required this.meses,
  });
}

// O negócio rende diferente a cada mês; a pessoa pode receber sempre igual.
// Olha até seis meses completos, tira 10% de folga e arredonda para baixo.
// Com menos de três meses, qualquer número seria chute.
SalarioProprio? salarioProprio(Iterable<Transacao> todas, DateTime hoje) {
  final doNegocio = [
    for (final t in todas)
      if (t.trabalho && !t.ehRetirada && t.descricao != nomeDoAcerto) t,
  ];
  if (doNegocio.isEmpty) return null;
  final atual = mesDe(hoje);
  final primeiro = doNegocio
      .map((t) => mesDe(t.data))
      .reduce((a, b) => b.isBefore(a) ? b : a);
  final meses = [
    for (var n = 6; n >= 1; n--)
      if (!somarMeses(atual, -n).isBefore(primeiro)) somarMeses(atual, -n),
  ];
  if (meses.length < 3) return null;
  final lucros = [for (final m in meses) saldo(doMes(doNegocio, m))];
  final media = lucros.reduce((a, b) => a + b) ~/ lucros.length;
  final sugerido = max(0, media * 9 ~/ 10) ~/ 5000 * 5000; // de 50 em 50
  // Repete esses meses pagando o salário: o ponto mais fundo é o que
  // precisava já estar guardado.
  var caixa = 0, fundo = 0, pior = 0;
  for (final (i, lucro) in lucros.indexed) {
    caixa += lucro - sugerido;
    fundo = min(fundo, caixa);
    if (lucro < lucros[pior]) pior = i;
  }
  return SalarioProprio(
    media: media,
    sugerido: sugerido,
    colchao: -fundo,
    pior: lucros[pior],
    mesPior: meses[pior],
    meses: meses.length,
  );
}

Transacao retirar(int centavos, DateTime dia) => Transacao(
  descricao: 'Retirada',
  centavos: centavos,
  ehEntrada: false,
  categoria: categoriaDaRetirada,
  data: dia,
  trabalho: true,
);

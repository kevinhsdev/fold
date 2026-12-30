// =====================================================================
// simulador.dart: "quanto posso gastar hoje?" e "e se eu comprar?".
// Só regra, sem Flutter. Tudo sai da previsão do Panorama, então cada número
// pode ser explicado linha por linha.
// =====================================================================

import 'dart:math';
import 'planejamento.dart';
import 'transacao.dart';

// A conta do "livre para gastar hoje", com todas as parcelas dela.
// naConta + entradas - contas - faturas - metas = total
class Livre {
  final int naConta, entradas, contas, faturas, metas;
  final int dias; // de hoje até o fim de [mes]
  final int gastoHoje;
  final DateTime mes; // o mês mais apertado: é ele que segura o gasto
  const Livre({
    required this.naConta,
    required this.entradas,
    required this.contas,
    required this.faturas,
    required this.metas,
    required this.dias,
    required this.gastoHoje,
    required this.mes,
  });

  int get total => naConta + entradas - contas - faturas - metas;
  int get porDia => max(0, total) ~/ dias;
  int get hoje => max(0, porDia - gastoHoje);
}

enum Veredito { cabe, aperta, naoCabe, naoSei }

// O que falta a pessoa contar para a previsão valer alguma coisa.
enum Falta { saldo, gasto }

class Simulacao {
  final List<({DateTime mes, int antes, int depois})> meses;
  final Veredito veredito;
  final int pior; // posição do mês mais apertado
  final bool jaFaltava; // o problema existe mesmo sem a compra
  final int? vezesQueCabem; // o menor parcelamento que cabe
  final DateTime? quandoCabe; // o primeiro mês em que caberia
  final int atraso; // meses a mais para chegar nas metas
  const Simulacao({
    required this.meses,
    required this.veredito,
    required this.pior,
    required this.jaFaltava,
    this.vezesQueCabem,
    this.quandoCabe,
    this.atraso = 0,
  });

  DateTime get mes => meses[pior].mes;
  int get sobra => meses[pior].depois;
}

class Simulador {
  static const maximoDeVezes = 12;
  // 12 parcelas, começando até 11 meses à frente, num cartão que vence depois.
  static const _alcance = 26;

  final Panorama panorama;
  final List<Meta> metas;
  // Quanto ela disse que gasta por mês, enquanto o app ainda não viu.
  final int? informado;
  final bool saldoDito; // ela já disse quanto tem, mesmo que seja zero
  Simulador(
    this.panorama,
    this.metas, [
    this.informado,
    this.saldoDito = false,
  ]);

  DateTime get _hoje => panorama.hoje;
  DateTime get _mes => mesDe(_hoje);
  late final _previsao = panorama.previsao(_alcance);

  // Conta fixa e conta anual: o lançamento começa com o código da regra.
  late final _marcados = {
    for (final f in panorama.fixas) raizDe(f.codigo),
    for (final m in metas) raizDe(m.codigo),
  };

  // Mercado, padaria, uber: o que não estava marcado para acontecer.
  bool _doDiaADia(Transacao t) =>
      !t.ehEntrada &&
      t.parcela == null &&
      t.devedor == null &&
      t.descricao != nomeDoAcerto &&
      !t.ehRetirada &&
      !_marcados.contains(raizDe(t.codigo));

  // Quanto costuma ir embora por mês, pela média dos três últimos meses
  // completos. Mês sem gasto anotado é mês sem anotar, e não de gasto zero.
  // Enquanto não há três, o que ela informou ocupa o lugar dos que faltam.
  // Null: não há de onde tirar. Conta pelo dia da compra, e não pela fatura:
  // é o ritmo dela, e a fatura de quem começou agora ainda está vazia.
  late final int? diaADia = () {
    final primeiro = panorama.lista
        .where((t) => t.descricao != nomeDoAcerto)
        .map((t) => t.data)
        .fold(_hoje, (a, b) => b.isBefore(a) ? b : a);
    // Começou a anotar no fim do mês: aquele mês está pela metade.
    final desde = primeiro.day <= 7
        ? mesDe(primeiro)
        : somarMeses(mesDe(primeiro), 1);
    final gastos = panorama.lista.where(_doDiaADia).toList();
    final vistos = [
      for (var n = 1; n <= 3; n++)
        if (!somarMeses(_mes, -n).isBefore(desde))
          somar(doMes(gastos, somarMeses(_mes, -n)), entrada: false),
    ].where((v) => v > 0).toList();
    final meses = [
      ...vistos,
      if (informado case final i?)
        for (var n = vistos.length; n < 3; n++) i,
    ];
    if (meses.isEmpty) return null;
    return meses.reduce((a, b) => a + b) ~/ meses.length;
  }();

  // Sem isto, nenhuma tela promete nada: nem "cabe", nem "livre hoje", nem
  // "próximos meses". É a mesma pergunta para todas.
  late final Falta? falta =
      panorama.saldoHoje <= 0 &&
          !saldoDito &&
          !panorama.lista.any((t) => t.descricao == nomeDoAcerto)
      ? Falta.saldo
      : diaADia == null
      ? Falta.gasto
      : null;
  bool get sabe => falta == null;

  // O dinheiro das metas está no saldo, mas não é para gastar.
  int _metasAte(int n) => metas.fold(
    0,
    (s, m) => s + m.guardado + min(m.falta, (m.porMes(_hoje) ?? 0) * (n + 1)),
  );

  // ----------------------------- HOJE --------------------------------

  // Para cada um dos três próximos fins de mês: o que vai sobrar, dividido
  // pelos dias até lá. Vale o menor, então a fatura alta de fevereiro já
  // segura o gasto de dezembro.
  late final Livre livre = () {
    final deHoje = panorama.lista
        .where((t) => mesmoDia(t.data, _hoje) && _doDiaADia(t))
        .toSet();
    // A conta é a de quem acordou hoje; o que já gastou sai no fim. Senão a
    // compra de hoje encolheria também os outros dias.
    final manha = Panorama(
      lista: [
        for (final t in panorama.lista)
          if (!deHoje.contains(t)) t,
      ],
      fixas: panorama.fixas,
      cartoes: panorama.cartoes,
      hoje: _hoje,
    );
    final amanha = DateTime(_hoje.year, _hoje.month, _hoje.day + 1);
    final cartoes = {for (final c in panorama.cartoes) c.codigo};
    final previsao = manha.previsao(3);

    Livre ate(int n) {
      final mes = somarMeses(_mes, n);
      final porVir =
          [
            ...manha.lista.where((t) => !t.data.isBefore(amanha)),
            ...manha.previstos(mes),
          ].where(
            (t) => !cartoes.contains(t.cartao) && !mesDe(t.data).isAfter(mes),
          );
      final entradas = somar(porVir, entrada: true);
      final contas = somar(porVir, entrada: false);
      return Livre(
        naConta: manha.saldoHoje,
        entradas: entradas,
        contas: contas,
        faturas: manha.saldoHoje + entradas - contas - previsao[n].acumulado,
        metas: _metasAte(n),
        dias: diasAte(_hoje, somarMeses(mes, 1)),
        gastoHoje: somar(deHoje, entrada: false),
        mes: mes,
      );
    }

    return [ate(0), ate(1), ate(2)].reduce((a, b) {
      return b.total / b.dias < a.total / a.dias ? b : a;
    });
  }();

  // --------------------------- E SE EU COMPRAR ------------------------

  int prazo(CartaoDeCredito c) =>
      diasAte(_hoje, c.vencimentoDa(c.faturaDe(_hoje)));

  // A fatura fecha logo? Esperar uns dias joga a compra para a seguinte.
  ({DateTime dia, int dias, DateTime vence})? espera(CartaoDeCredito c) {
    final dia = c.fechamentoDa(c.faturaDe(_hoje));
    final dias = diasAte(_hoje, dia);
    if (dias > 10) return null;
    return (dia: dia, dias: dias, vence: c.vencimentoDa(c.faturaDe(dia)));
  }

  bool temLimite(CartaoDeCredito c, int centavos) =>
      c.limite == null || c.limite! - panorama.usado(c) >= centavos;

  // O que dá mais tempo até pagar, entre os que aguentam o valor.
  CartaoDeCredito? melhorCartao([int centavos = 0]) => panorama.cartoes
      .where((c) => temLimite(c, centavos))
      .fold(null, (a, b) => a == null || prazo(b) > prazo(a) ? b : a);

  // O que sobra no fim do mês n, já tirando as metas e o dia a dia.
  int _sobra(int n) {
    final porMes = diaADia ?? 0;
    final resto = diasNoMes(_mes) - _hoje.day + 1;
    return _previsao[n].acumulado -
        _metasAte(n) -
        porMes * n -
        porMes * resto ~/ diasNoMes(_mes);
  }

  late final _sobras = [for (var n = 0; n < _alcance; n++) _sobra(n)];

  // Com quanto ela termina cada um dos próximos doze meses. São os mesmos
  // números que decidem se uma compra cabe.
  late final proximos = [
    for (var n = 0; n < 12; n++) (mes: somarMeses(_mes, n), sobra: _sobras[n]),
  ];

  // O mês da primeira parcela: na conta sai já, no cartão sai na fatura.
  int _comeco(CartaoDeCredito? cartao, DateTime dia) {
    if (cartao == null) return 0;
    final fatura = cartao.faturaDe(dia);
    return (fatura.year - _hoje.year) * 12 + fatura.month - _hoje.month;
  }

  // Só olha até a última parcela (e pelo menos três meses): o que vem depois
  // não depende desta compra.
  List<int> _depois(int centavos, int vezes, int comeco) {
    final parcelas = dividir(centavos, vezes);
    var gasto = 0;
    return [
      for (var n = 0; n <= max(2, comeco + vezes - 1); n++)
        _sobras[n] -
            (gasto += n >= comeco && n - comeco < vezes
                ? parcelas[n - comeco]
                : 0),
    ];
  }

  bool _cabe(int centavos, int vezes, int comeco) =>
      _depois(centavos, vezes, comeco).every((s) => s >= 0);

  Simulacao simular(
    int centavos,
    int vezes, [
    CartaoDeCredito? cartao,
    DateTime? em, // comprando noutro dia
  ]) {
    final comeco = _comeco(cartao, em ?? _hoje);
    final depois = _depois(centavos, vezes, comeco);
    var pior = 0;
    for (var n = 1; n < depois.length; n++) {
      if (depois[n] < depois[pior]) pior = n;
    }
    final falta = max(0, -depois[pior]);
    final jaFaltava = _sobras.take(depois.length).any((s) => s < 0);
    final porMes = metas.fold(0, (s, m) => s + (m.porMes(_hoje) ?? 0));
    final opcoes = [for (var v = 1; v <= maximoDeVezes; v++) v];
    return Simulacao(
      meses: [
        for (final (n, valor) in depois.indexed)
          (mes: somarMeses(_mes, n), antes: _sobras[n], depois: valor),
      ],
      // Se não cabe nem sem contar o dia a dia, isso já dá para dizer.
      veredito: this.falta == Falta.saldo || falta == 0 && !sabe
          ? Veredito.naoSei
          : falta > 0
          ? Veredito.naoCabe
          : depois[pior] < _previsao[pior].entradas ~/ 10
          ? Veredito.aperta
          : Veredito.cabe,
      pior: pior,
      jaFaltava: jaFaltava,
      vezesQueCabem: !sabe
          ? null
          : opcoes
                .where((v) => centavos >= v && _cabe(centavos, v, comeco))
                .firstOrNull,
      quandoCabe: falta == 0 || !sabe
          ? null
          : [
              for (var n = 1; n < maximoDeVezes; n++)
                if (_cabe(centavos, vezes, comeco + n)) somarMeses(_mes, n),
            ].firstOrNull,
      atraso: falta == 0 || porMes == 0 || jaFaltava
          ? 0
          : (falta / porMes).ceil(),
    );
  }

  // --------------------------- SE A RENDA PARAR -----------------------

  static const maximoDeMeses = 24;

  // Por quantos meses inteiros o dinheiro de hoje paga as contas, as faturas e
  // o dia a dia, sem entrar mais nada. O que está nas metas também conta: é
  // para isso que existe reserva. 24 quer dizer "24 ou mais".
  late final ({int meses, int porMes}) aguenta = () {
    final previsao = Panorama(
      lista: [
        for (final t in panorama.lista)
          if (!t.ehEntrada || diasAte(_hoje, t.data) <= 0) t,
      ],
      fixas: [
        for (final f in panorama.fixas)
          if (!f.ehEntrada) f,
      ],
      cartoes: panorama.cartoes,
      hoje: _hoje,
    ).previsao(maximoDeMeses + 1);
    final porMes = diaADia ?? 0;
    final resto = porMes * (diasNoMes(_mes) - _hoje.day + 1) ~/ diasNoMes(_mes);
    int sobra(int n) => previsao[n].acumulado - resto - porMes * n;
    var meses = 0;
    while (meses < maximoDeMeses && sobra(meses + 1) >= 0) {
      meses++;
    }
    if (sobra(0) < 0) meses = 0;
    // O custo de um mês comum: o próximo, que está inteiro na previsão.
    return (
      meses: meses,
      porMes: previsao[1].contas + previsao[1].cartoes + porMes,
    );
  }();
}

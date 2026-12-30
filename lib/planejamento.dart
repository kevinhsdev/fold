// =====================================================================
// planejamento.dart: o que ainda VAI acontecer com o dinheiro.
// Contas fixas, cartões, metas e quem deve. Como em transacao.dart, aqui só
// tem regra: nenhum import do Flutter.
//
// A ideia central: uma conta fixa é uma REGRA ("aluguel, dia 5"). Ela só vira
// lançamento quando é paga. O código do lançamento sai da regra + o mês, então
// "o aluguel de dezembro foi pago?" é só ver se aquele código existe.
// =====================================================================

import 'dart:math';
import 'transacao.dart';

// O que a pessoa cadastra e a conta sincroniza inteiro, um por um.
abstract class Cadastro {
  String get codigo;
  Map<String, dynamic> paraMapa(); // o mesmo formato no aparelho e na API
}

List<DateTime> _lerMeses(Object? lista) => [
  for (final texto in lista as List? ?? []) DateTime.parse(texto as String),
];

// ---------------------------- CONTAS FIXAS ---------------------------

class Fixa implements Cadastro {
  @override
  final String codigo;
  final String descricao, categoria;
  final int centavos, dia;
  final bool ehEntrada;
  final DateTime inicio; // o primeiro mês
  final DateTime? fim; // o último mês, ou null se não acaba
  final bool automatica; // entra sozinha no dia, sem confirmar
  final String? cartao;
  final bool trabalho; // do negócio
  final Set<DateTime> pulados; // meses em que ela não existiu

  Fixa({
    String? codigo,
    required this.descricao,
    required this.categoria,
    required this.centavos,
    required this.dia,
    required this.ehEntrada,
    required this.inicio,
    this.fim,
    this.automatica = false,
    this.cartao,
    this.trabalho = false,
    this.pulados = const {},
  }) : codigo = codigo ?? novoCodigo();

  // Marcada para um mês só: não se repete.
  bool get umaVez => fim == inicio;

  // Dia 31 em fevereiro vence no dia 28.
  DateTime vencimento(DateTime mes) => diaNoMes(mes, dia);

  // Os últimos 6 algarismos viram o mês: ...202612.
  String codigoEm(DateTime mes) => codigoNoMes(codigo, mes);

  bool valeEm(DateTime mes) =>
      !mes.isBefore(inicio) &&
      (fim == null || !mes.isAfter(fim!)) &&
      !pulados.contains(mes);

  Transacao em(DateTime mes) => Transacao(
    codigo: codigoEm(mes),
    descricao: descricao,
    centavos: centavos,
    ehEntrada: ehEntrada,
    categoria: categoria,
    data: vencimento(mes),
    cartao: cartao,
    trabalho: trabalho,
  );

  // O salário que a pessoa tira do negócio, visto de cada lado.
  bool get ehRetirada => categoria == categoriaDaRetirada;
  Fixa _vista({required bool daPessoa}) => Fixa.deMapa({
    ...paraMapa(),
    'tipo': daPessoa ? 'RECEITA' : 'DESPESA',
    'trabalho': !daPessoa,
  });
  Fixa get recebida => _vista(daPessoa: true);
  Fixa get real => ehRetirada ? _vista(daPessoa: false) : this;

  Fixa comPulados(Set<DateTime> pulados) => Fixa.deMapa({
    ...paraMapa(),
    'pulados': [for (final mes in pulados) diaIso(mes)],
  });

  @override
  Map<String, dynamic> paraMapa() => {
    'codigo': codigo,
    'descricao': descricao,
    'valor': centavos / 100,
    'categoria': categoria,
    'tipo': ehEntrada ? 'RECEITA' : 'DESPESA',
    'dia': dia,
    'inicio': diaIso(inicio),
    'fim': fim == null ? null : diaIso(fim!),
    'automatica': automatica,
    'cartao': cartao,
    'trabalho': trabalho,
    'pulados': [for (final mes in pulados) diaIso(mes)],
  };

  factory Fixa.deMapa(Map<String, dynamic> m) => Fixa(
    codigo: m['codigo'] as String,
    descricao: m['descricao'] as String,
    centavos: emCentavos(m['valor'] as num),
    categoria: m['categoria'] as String,
    ehEntrada: m['tipo'] == 'RECEITA',
    dia: m['dia'] as int,
    inicio: DateTime.parse(m['inicio'] as String),
    fim: m['fim'] == null ? null : DateTime.parse(m['fim'] as String),
    automatica: m['automatica'] as bool,
    cartao: m['cartao'] as String?,
    trabalho: m['trabalho'] as bool? ?? false,
    pulados: _lerMeses(m['pulados']).toSet(),
  );
}

List<Fixa> verFixasDe(Iterable<Fixa> fixas, Lado lado) => [
  for (final f in fixas)
    ?switch (lado) {
      Lado.tudo => f.ehRetirada ? null : f,
      Lado.trabalho => f.trabalho ? f : null,
      Lado.pessoal =>
        f.ehRetirada
            ? f.recebida
            : f.trabalho
            ? null
            : f,
    },
];

// O começo do código é igual em tudo o que nasceu da mesma regra.
String raizDe(String codigo) => codigo.substring(0, 30);
String codigoNoMes(String codigo, DateTime mes) =>
    raizDe(codigo) +
    mes.year.toString().padLeft(4, '0') +
    mes.month.toString().padLeft(2, '0');

// ------------------------------ CARTÕES ------------------------------

// Os dias que valiam antes de a pessoa mudar o cartão, até a fatura [ultima].
typedef DiasAntigos = ({DateTime ultima, int fechamento, int vencimento});

// O comum é fechar 7 dias antes de vencer (no Nubank, é a regra oficial).
int fechamentoSugerido(int vencimento) => (vencimento - 8) % 30 + 1;

class CartaoDeCredito implements Cadastro {
  @override
  final String codigo;
  final String nome;
  final String? banco, bandeira; // chaves de bancos.dart
  final int cor; // posição na paleta (tema.dart), para quem não tem banco
  final int fechamento, vencimento; // dias do mês
  final int? limite;
  final Set<DateTime> pagas; // meses das faturas já pagas
  // Fatura paga não se remonta: ela continua com os dias da época.
  final List<DiasAntigos> antigos;

  CartaoDeCredito({
    String? codigo,
    required this.nome,
    this.banco,
    this.bandeira,
    this.cor = 0,
    required this.fechamento,
    required this.vencimento,
    this.limite,
    this.pagas = const {},
    this.antigos = const [],
  }) : codigo = codigo ?? novoCodigo();

  // Os dias que valem (ou valiam) para esta fatura.
  DiasAntigos _diasDa(DateTime fatura) =>
      antigos.where((d) => !fatura.isAfter(d.ultima)).firstOrNull ??
      (ultima: fatura, fechamento: fechamento, vencimento: vencimento);

  // A fatura leva o nome do mês em que VENCE. Se o vencimento cai antes do
  // fechamento (fecha 25, vence 5), ela vence no mês seguinte.
  static int _atraso(DiasAntigos d) => d.vencimento > d.fechamento ? 0 : 1;

  DateTime vencimentoDa(DateTime fatura) =>
      diaNoMes(fatura, _diasDa(fatura).vencimento);
  DateTime fechamentoDa(DateTime fatura) {
    final dias = _diasDa(fatura);
    return diaNoMes(somarMeses(fatura, -_atraso(dias)), dias.fechamento);
  }

  // Compra no dia do fechamento já vai para a próxima.
  DateTime faturaDe(DateTime compra) {
    final mes = mesDe(compra);
    DateTime? fechada; // a última com dias antigos: nela não entra mais nada
    DateTime com(DiasAntigos d) {
      final fechou = compra.day >= diaNoMes(mes, d.fechamento).day;
      final fatura = somarMeses(mes, _atraso(d) + (fechou ? 1 : 0));
      return fechada == null || fatura.isAfter(fechada)
          ? fatura
          : somarMeses(fechada, 1);
    }

    for (final d in antigos) {
      final fatura = com(d);
      if (!fatura.isAfter(d.ultima)) return fatura;
      fechada = d.ultima;
    }
    return com((ultima: mes, fechamento: fechamento, vencimento: vencimento));
  }

  // Mudar os dias vale da próxima fatura em diante. O que já foi pago fica
  // como estava, senão uma fatura paga voltaria como atrasada.
  CartaoDeCredito comDias({required int fechamento, required int vencimento}) {
    if (fechamento == this.fechamento && vencimento == this.vencimento) {
      return this;
    }
    final paga = pagas.fold<DateTime?>(
      null,
      (a, b) => a == null || b.isAfter(a) ? b : a,
    );
    final jaGuardada =
        paga == null ||
        antigos.isNotEmpty && !paga.isAfter(antigos.last.ultima);
    return CartaoDeCredito.deMapa({
      ...paraMapa(),
      'fechamento': fechamento,
      'vencimento': vencimento,
      'diasAntigos': _escreverDias([
        ...antigos,
        if (!jaGuardada)
          (
            ultima: paga,
            fechamento: this.fechamento,
            vencimento: this.vencimento,
          ),
      ]),
    });
  }

  static List<Map<String, dynamic>> _escreverDias(List<DiasAntigos> dias) => [
    for (final d in dias)
      {
        'ultima': diaIso(d.ultima),
        'fechamento': d.fechamento,
        'vencimento': d.vencimento,
      },
  ];

  CartaoDeCredito comPagas(Set<DateTime> pagas) => CartaoDeCredito.deMapa({
    ...paraMapa(),
    'faturasPagas': [for (final mes in pagas) diaIso(mes)],
  });

  @override
  Map<String, dynamic> paraMapa() => {
    'codigo': codigo,
    'nome': nome,
    'banco': banco,
    'bandeira': bandeira,
    'cor': cor,
    'fechamento': fechamento,
    'vencimento': vencimento,
    'limite': limite == null ? null : limite! / 100,
    'faturasPagas': [for (final mes in pagas) diaIso(mes)],
    if (antigos.isNotEmpty) 'diasAntigos': _escreverDias(antigos),
  };

  factory CartaoDeCredito.deMapa(Map<String, dynamic> m) => CartaoDeCredito(
    codigo: m['codigo'] as String,
    nome: m['nome'] as String,
    banco: m['banco'] as String?,
    bandeira: m['bandeira'] as String?,
    cor: m['cor'] as int,
    fechamento: m['fechamento'] as int,
    vencimento: m['vencimento'] as int,
    limite: m['limite'] == null ? null : emCentavos(m['limite'] as num),
    pagas: _lerMeses(m['faturasPagas']).toSet(),
    antigos: [
      for (final d in (m['diasAntigos'] as List? ?? []).cast<Map>())
        (
          ultima: DateTime.parse(d['ultima'] as String),
          fechamento: d['fechamento'] as int,
          vencimento: d['vencimento'] as int,
        ),
    ],
  );
}

class Fatura {
  final CartaoDeCredito cartao;
  final DateTime mes;
  final List<Transacao> itens;
  Fatura(this.cartao, this.mes, this.itens);

  int get total => -saldo(itens); // um estorno diminui a fatura
  bool get paga => cartao.pagas.contains(mes);
  DateTime get vencimento => cartao.vencimentoDa(mes);
  DateTime get fechamento => cartao.fechamentoDa(mes);
  bool fechada(DateTime hoje) => !soDia(hoje).isBefore(fechamento);
  bool vencida(DateTime hoje) =>
      total > 0 && !paga && vencimento.isBefore(soDia(hoje));
}

// ------------------------------- METAS -------------------------------

class Meta implements Cadastro {
  @override
  final String codigo;
  final String nome;
  final int alvo, guardado;
  final DateTime? prazo; // o mês em que quer chegar lá
  // IPVA, matrícula, Natal: a mesma conta de juntar, só que recomeça todo ano.
  final bool anual;

  Meta({
    String? codigo,
    required this.nome,
    required this.alvo,
    this.guardado = 0,
    this.prazo,
    this.anual = false,
  }) : codigo = codigo ?? novoCodigo();

  int get falta => max(0, alvo - guardado);

  // Quanto guardar por mês, contando este. Null sem prazo ou já completa.
  int? porMes(DateTime hoje) {
    if (prazo == null || falta == 0) return null;
    final meses =
        (prazo!.year - hoje.year) * 12 + prazo!.month - hoje.month + 1;
    return (falta / max(1, meses)).ceil();
  }

  Meta com({int? guardado}) => Meta(
    codigo: codigo,
    nome: nome,
    alvo: alvo,
    guardado: max(0, guardado ?? this.guardado),
    prazo: prazo,
    anual: anual,
  );

  // Pagou a deste ano: vira um gasto, e a próxima começa do zero.
  Transacao pagar(int centavos, String categoria, DateTime hoje) => Transacao(
    codigo: codigoNoMes(codigo, prazo!),
    descricao: nome,
    centavos: centavos,
    ehEntrada: false,
    categoria: categoria,
    data: hoje,
  );
  Meta proximoAno(int centavos) => Meta(
    codigo: codigo,
    nome: nome,
    alvo: centavos,
    prazo: somarMeses(prazo!, 12),
    anual: true,
  );

  @override
  Map<String, dynamic> paraMapa() => {
    'codigo': codigo,
    'nome': nome,
    'alvo': alvo / 100,
    'guardado': guardado / 100,
    'prazo': prazo == null ? null : diaIso(prazo!),
    'anual': anual,
  };

  factory Meta.deMapa(Map<String, dynamic> m) => Meta(
    codigo: m['codigo'] as String,
    nome: m['nome'] as String,
    alvo: emCentavos(m['alvo'] as num),
    guardado: emCentavos(m['guardado'] as num),
    prazo: m['prazo'] == null ? null : DateTime.parse(m['prazo'] as String),
    anual: m['anual'] as bool? ?? false,
  );
}

// ------------------------ CATEGORIAS PRÓPRIAS ------------------------

class CategoriaCriada implements Cadastro {
  final String nome, icone; // o ícone é uma chave de tema.dart
  final bool ehEntrada;
  CategoriaCriada(this.nome, this.icone, {required this.ehEntrada});

  // Não há duas com o mesmo nome e tipo, então isto já é o código.
  @override
  String get codigo => '${ehEntrada ? 'RECEITA' : 'DESPESA'}|$nome';

  @override
  Map<String, dynamic> paraMapa() => {
    'nome': nome,
    'tipo': ehEntrada ? 'RECEITA' : 'DESPESA',
    'icone': icone,
  };

  factory CategoriaCriada.deMapa(Map<String, dynamic> m) => CategoriaCriada(
    m['nome'] as String,
    m['icone'] as String,
    ehEntrada: m['tipo'] == 'RECEITA',
  );
}

// ----------------------------- QUEM DEVE -----------------------------

// Comprei para outra pessoa: o gasto leva o nome dela. Quando ela devolve,
// nasce uma entrada cujo código sai do código do gasto. Se essa entrada
// existe, foi recebido; se for apagada, a dívida volta sozinha.
String codigoDoReembolso(String codigo) =>
    codigo
        .substring(0, 8)
        .split('')
        .map((c) => (15 - int.parse(c, radix: 16)).toRadixString(16))
        .join() +
    codigo.substring(8);

Transacao reembolsar(Transacao gasto, DateTime hoje) => Transacao(
  codigo: codigoDoReembolso(gasto.codigo),
  descricao: '${gasto.devedor} devolveu: ${gasto.descricao}',
  centavos: gasto.centavos,
  ehEntrada: true,
  categoria: 'Reembolso',
  data: hoje,
  trabalho: gasto.trabalho,
);

// O que falta receber até o mês, por pessoa, de quem deve mais para menos.
List<({String nome, int total, List<Transacao> itens})> dividas(
  Iterable<Transacao> lista,
  DateTime ate,
) {
  final codigos = {for (final t in lista) t.codigo};
  final porPessoa = <String, List<Transacao>>{};
  for (final t in lista) {
    if (t.devedor == null || t.ehEntrada || mesDe(t.data).isAfter(ate)) {
      continue;
    }
    if (codigos.contains(codigoDoReembolso(t.codigo))) continue;
    (porPessoa[t.devedor!] ??= []).add(t);
  }
  return [
    for (final MapEntry(key: nome, value: itens) in porPessoa.entries)
      (nome: nome, total: somar(itens, entrada: false), itens: itens),
  ]..sort((a, b) => b.total.compareTo(a.total));
}

// ----------------------------- PANORAMA ------------------------------

// Algo com data para pagar ou receber: uma conta fixa ou uma fatura.
class Compromisso {
  final String titulo;
  final int centavos;
  final bool ehEntrada, pago;
  final DateTime mes, vencimento;
  final Fixa? fixa;
  final Transacao? lancamento; // quando a conta fixa já foi paga
  final Fatura? fatura;
  const Compromisso({
    required this.titulo,
    required this.centavos,
    required this.ehEntrada,
    required this.pago,
    required this.mes,
    required this.vencimento,
    this.fixa,
    this.lancamento,
    this.fatura,
  });

  bool atrasado(DateTime hoje) => !pago && vencimento.isBefore(soDia(hoje));

  String situacao(DateTime hoje) {
    if (pago) {
      final data = lancamento?.data;
      final feito = ehEntrada ? 'Recebido' : 'Pago';
      return data == null ? feito : '$feito em ${data.day}/${data.month}';
    }
    if (fatura != null && !fatura!.fechada(hoje)) {
      final f = fatura!.fechamento;
      return 'Fecha em ${f.day}/${f.month}';
    }
    final dias = diasAte(hoje, vencimento);
    final verbo = ehEntrada ? 'Cai' : 'Vence';
    return switch (dias) {
      0 => '$verbo hoje',
      1 => '$verbo amanhã',
      -1 => 'Era para ontem',
      < 0 => 'Atrasado há ${-dias} dias',
      <= 10 => '$verbo em $dias dias',
      _ => '$verbo em ${vencimento.day} de ${mesCurto(vencimento)}',
    };
  }
}

typedef MesPrevisto = ({
  DateTime mes,
  int entradas,
  int contas,
  int cartoes,
  int acumulado,
});

// Junta o que aconteceu com o que as contas fixas dizem que vai acontecer.
class Panorama {
  final List<Transacao> lista;
  final List<Fixa> fixas;
  final List<CartaoDeCredito> cartoes;
  final DateTime hoje;
  // Olhando um lado só, o limite do cartão continua sendo um só.
  final Panorama? inteiro;

  Panorama({
    required this.lista,
    required this.fixas,
    required this.cartoes,
    required this.hoje,
    this.inteiro,
  });

  late final Map<String, Transacao> _porCodigo = {
    for (final t in lista) t.codigo: t,
  };
  late final Map<String, CartaoDeCredito> _cartoes = {
    for (final c in cartoes) c.codigo: c,
  };

  // Compra de um cartão que não existe mais conta como paga na hora.
  bool _noCartao(Transacao t) => _cartoes.containsKey(t.cartao);

  // O que as contas fixas ainda vão lançar, até o mês pedido.
  List<Transacao> previstos(DateTime ate) => [
    for (final f in fixas)
      for (var m = f.inicio; !m.isAfter(ate); m = somarMeses(m, 1))
        if (f.valeEm(m) && !_porCodigo.containsKey(f.codigoEm(m))) f.em(m),
  ];

  // Todas as faturas com alguma compra. Com `ate`, soma também as contas
  // fixas que ainda vão cair no cartão.
  List<Fatura> faturas({DateTime? ate}) {
    final itens = <(String, DateTime), List<Transacao>>{};
    final compras = [
      ...lista,
      if (ate != null) ...previstos(ate),
    ].where(_noCartao);
    // A parcela 2 cai na fatura seguinte à da parcela 1, mesmo que as datas
    // "grudem" (31/jan e 28/fev, num cartão que fecha dia 30).
    final primeiras = {
      for (final t in compras)
        if (t.parcela?.numero == 1) t.parcela!.compra: t,
    };
    for (final t in compras) {
      final cartao = _cartoes[t.cartao]!;
      final primeira = primeiras[t.parcela?.compra];
      final mes = primeira == null
          ? cartao.faturaDe(t.data)
          : somarMeses(cartao.faturaDe(primeira.data), t.parcela!.numero - 1);
      (itens[(cartao.codigo, mes)] ??= []).add(t);
    }
    return [
      for (final MapEntry(key: (codigo, mes), value: lista) in itens.entries)
        Fatura(_cartoes[codigo]!, mes, lista),
    ];
  }

  Fatura fatura(CartaoDeCredito cartao, DateTime mes) =>
      faturas(ate: mes).firstWhere(
        (f) => f.cartao.codigo == cartao.codigo && f.mes == mes,
        orElse: () => Fatura(cartao, mes, []),
      );

  // Quanto do limite está preso: tudo o que ainda não foi pago.
  int usado(CartaoDeCredito cartao) => max(
    0,
    (inteiro ?? this)
        .faturas()
        .where((f) => f.cartao.codigo == cartao.codigo && !f.paga)
        .fold(0, (s, f) => s + f.total),
  );

  // O que há para pagar e receber no mês. No mês atual entram também os
  // atrasados dos meses anteriores.
  List<Compromisso> compromissos(DateTime mes) {
    final atual = mes == mesDe(hoje);
    final deFixas = [
      for (final f in fixas.where((f) => !_cartoes.containsKey(f.cartao)))
        for (
          var m = atual ? f.inicio : mes;
          !m.isAfter(mes);
          m = somarMeses(m, 1)
        )
          if (f.valeEm(m) &&
              (m == mes || !_porCodigo.containsKey(f.codigoEm(m))))
            _daFixa(f, m),
    ];
    final deFaturas = [
      for (final f in faturas(ate: mes))
        if (f.total > 0 &&
            (f.mes == mes || atual && f.mes.isBefore(mes) && !f.paga))
          Compromisso(
            titulo: 'Fatura ${f.cartao.nome}',
            centavos: f.total,
            ehEntrada: false,
            pago: f.paga,
            mes: f.mes,
            vencimento: f.vencimento,
            fatura: f,
          ),
    ];
    // Primeiro o que falta, na ordem do vencimento.
    return [...deFixas, ...deFaturas]..sort((a, b) {
      if (a.pago != b.pago) return a.pago ? 1 : -1;
      return a.vencimento.compareTo(b.vencimento);
    });
  }

  // O que falta pagar: tudo o que atrasou e o que vence até daqui a [dias].
  // Perto do fim do mês, a conta do dia 1º também está chegando.
  List<Compromisso> aPagar({int dias = 3}) {
    final limite = DateTime(hoje.year, hoje.month, hoje.day + dias);
    final atual = mesDe(hoje), seguinte = mesDe(limite);
    return [
          ...compromissos(atual),
          if (seguinte != atual) ...compromissos(seguinte),
        ]
        .where((c) => !c.pago && !c.ehEntrada && !c.vencimento.isAfter(limite))
        .toList();
  }

  // O que já devia ter caído e não foi marcado como recebido.
  List<Compromisso> get entradasVencidas => compromissos(mesDe(hoje))
      .where((c) => c.ehEntrada && !c.pago && !c.vencimento.isAfter(hoje))
      .toList();

  Compromisso _daFixa(Fixa f, DateTime mes) {
    final feito = _porCodigo[f.codigoEm(mes)];
    return Compromisso(
      titulo: feito?.descricao ?? f.descricao,
      centavos: feito?.centavos ?? f.centavos,
      ehEntrada: f.ehEntrada,
      pago: feito != null,
      mes: mes,
      vencimento: f.vencimento(mes),
      fixa: f,
      lancamento: feito,
    );
  }

  // O dinheiro que está na conta: compra no cartão só sai quando a fatura é
  // paga, e parcela que ainda vai vencer não saiu do bolso.
  int get saldoHoje {
    final amanha = DateTime(hoje.year, hoje.month, hoje.day + 1);
    return saldo(lista.where((t) => !_noCartao(t) && t.data.isBefore(amanha))) -
        faturas().where((f) => f.paga).fold(0, (s, f) => s + f.total);
  }

  // ---------------------------- O MÊS --------------------------------
  // O único jeito de somar o mês, para todas as telas. Compra no cartão pesa
  // no mês em que a fatura vence, e estorno diminui a fatura: não é dinheiro
  // que entrou.

  late final _reais = faturas();
  late final Map<String, DateTime> _mesDaFatura = {
    for (final f in _reais)
      for (final t in f.itens) t.codigo: f.mes,
  };
  DateTime mesQuePesa(Transacao t) => _mesDaFatura[t.codigo] ?? mesDe(t.data);

  late final Map<DateTime, List<Transacao>> _porMes = () {
    final meses = <DateTime, List<Transacao>>{};
    for (final t in lista) {
      if (t.descricao != nomeDoAcerto) (meses[mesQuePesa(t)] ??= []).add(t);
    }
    return meses;
  }();

  // Até onde há algo marcado: a compra de hoje pode vencer daqui a dois meses.
  DateTime get ultimoMes =>
      _porMes.keys.fold(mesDe(hoje), (a, b) => b.isAfter(a) ? b : a);

  // Tudo o que conta no mês, com as entradas, do mais novo para o mais velho.
  List<Transacao> doMesQuePesa(DateTime mes) => _porMes[mes] ?? const [];

  // O que forma o "Saiu". Aqui, entrada é estorno: diminui.
  List<Transacao> gastosDoMes(DateTime mes) => [
    for (final t in doMesQuePesa(mes))
      if (!t.ehEntrada || _noCartao(t)) t,
  ];

  ({int entrou, int saiu}) movimento(DateTime mes) => (
    entrou: somar(doMesQuePesa(mes).where((t) => !_noCartao(t)), entrada: true),
    saiu: -saldo(gastosDoMes(mes)),
  );

  Map<String, int> _categoriasDe(DateTime mes) {
    final totais = <String, int>{};
    for (final t in gastosDoMes(mes)) {
      totais[t.categoria] = (totais[t.categoria] ?? 0) - t.comSinal;
    }
    return totais;
  }

  // Da maior para a menor. O estorno sai da categoria dele.
  List<MapEntry<String, int>> porCategoria(DateTime mes) => [
    for (final c in _categoriasDe(mes).entries)
      if (c.value > 0) c,
  ]..sort((a, b) => b.value.compareTo(a.value));

  // Estorno sem gasto na mesma categoria: é a diferença entre as fatias e o
  // "Saiu".
  int devolvido(DateTime mes) =>
      _categoriasDe(mes).values.fold(0, (s, v) => v < 0 ? s - v : s);

  int gastoDe(String categoria, DateTime mes) =>
      max(0, _categoriasDe(mes)[categoria] ?? 0);

  // O gasto médio da categoria nos últimos três meses completos que têm
  // lançamento. Null sem nenhum: não há costume para contar.
  int? costume(String categoria) {
    final atual = mesDe(hoje);
    final meses = [
      for (var i = 1; i <= 3; i++)
        if (gastosDoMes(somarMeses(atual, -i)).isNotEmpty)
          somarMeses(atual, -i),
    ];
    if (meses.isEmpty) return null;
    return meses.fold(0, (s, m) => s + gastoDe(categoria, m)) ~/ meses.length;
  }

  // Quanto já tinha pesado ao fim de cada dia, até hoje se for o mês atual. O
  // que ela já devia quando o mês começou (a fatura do mês passado, a parcela
  // de uma compra antiga) está lá desde o dia 1º.
  List<int> acumulado(DateTime mes) {
    final dias = mes == mesDe(hoje) ? hoje.day : diasNoMes(mes);
    final porDia = List.filled(dias, 0);
    for (final t in gastosDoMes(mes)) {
      final antigo = mesDe(t.data) != mes || (t.parcela?.numero ?? 1) > 1;
      porDia[antigo ? 0 : min(t.data.day, dias) - 1] -= t.comSinal;
    }
    for (var i = 1; i < dias; i++) {
      porDia[i] += porDia[i - 1];
    }
    return porDia;
  }

  // Mês a mês, do atual em diante, supondo que tudo seja pago em dia.
  List<MesPrevisto> previsao(int meses) {
    final atual = mesDe(hoje);
    final fim = somarMeses(atual, meses - 1);
    final foraDoCartao = [
      ...lista,
      ...previstos(fim),
    ].where((t) => !_noCartao(t)).toList();
    final contas = faturas(ate: fim);
    int doCartao(bool Function(Fatura) quais) =>
        contas.where(quais).fold(0, (s, f) => s + f.total);

    return [
      for (var m = atual; !m.isAfter(fim); m = somarMeses(m, 1))
        (
          mes: m,
          entradas: somar(doMes(foraDoCartao, m), entrada: true),
          contas: somar(doMes(foraDoCartao, m), entrada: false),
          cartoes: doCartao((f) => f.mes == m),
          acumulado:
              saldo(foraDoCartao.where((t) => !mesDe(t.data).isAfter(m))) -
              doCartao((f) => f.paga || !f.mes.isAfter(m)),
        ),
    ];
  }
}

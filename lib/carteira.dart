// =====================================================================
// carteira.dart: guarda tudo o que é da pessoa e salva no aparelho.
// É um ChangeNotifier: quando algo muda, ele avisa e as telas que estão
// "ouvindo" se redesenham.
//
// Com uma conta conectada, ela também anota o que ainda não foi enviado. Quem
// envia é a Conta (conta.dart); o aparelho nunca espera a internet.
// =====================================================================

import 'dart:convert';
import 'dart:math' show min;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'copia.dart';
import 'assinaturas.dart' show chaveDaAssinatura;
import 'extrato.dart' show mesmoDinheiro, simplificar;
import 'planejamento.dart';
import 'plano.dart';
import 'simulador.dart';
import 'transacao.dart';

// O que mudou desde a última sincronização, com a revisão de cada mudança.
class Envio {
  final Map<String, int> guardar, apagar, limites, cadastros;
  final Map<String, dynamic> corpo; // o que vai para a API
  Envio(this.guardar, this.apagar, this.limites, this.cadastros, this.corpo);

  // Cada mudança, com os cartões antes das compras que apontam para eles.
  late final List<String> chaves = [
    for (final (fila, mapa) in [
      ('cadastros', cadastros),
      ('limites', limites),
      ('apagar', apagar),
      ('guardar', guardar),
    ])
      for (final c in mapa.keys) '$fila:$c',
  ];
}

// Cartões, contas fixas, metas e categorias criadas se comportam igual: uma
// lista pequena, em que cada item é trocado inteiro.
class Colecao<T extends Cadastro> {
  final String nome; // o mesmo nome no aparelho e na API
  final T Function(Map<String, dynamic>) ler;
  final Map<String, T> itens = {};
  Colecao(this.nome, this.ler);

  // Fica com o que veio, menos o que mudou aqui e ainda espera envio.
  void receber(
    Iterable<Object?> mapas, {
    required bool Function(String codigo) espera,
    required void Function(Object? item) comDefeito,
  }) {
    final novos = lerItens(
      mapas.toList(),
      ler,
      comDefeito,
    ).where((i) => !espera(i.codigo)).toList();
    itens
      ..removeWhere((codigo, _) => !espera(codigo))
      ..addEntries(novos.map((i) => MapEntry(i.codigo, i)));
  }
}

class Carteira extends ChangeNotifier {
  // A do tutorial: números de mentira que nunca são salvos nem enviados.
  final bool demonstracao;
  Carteira() : demonstracao = false;
  // Só para fazer contas: nunca salva.
  Carteira._rascunho() : demonstracao = true;
  Carteira.demonstracao(DateTime hoje) : demonstracao = true {
    adicionarExemplos(hoje);
    for (final (codigo, nome, banco, compras) in [
      (7, 'Itaú', 'itau', const {'Livro de Java', 'Show'}),
      (8, 'Inter', 'inter', const {'Uber'}),
    ]) {
      final cartao = CartaoDeCredito(
        codigo: _codigoDeExemplo(codigo),
        nome: nome,
        banco: banco,
        bandeira: 'mastercard',
        fechamento: 3,
        vencimento: 10,
        pagas: cartoes.first.pagas,
      );
      _cartoes.itens[cartao.codigo] = cartao;
      for (var i = 0; i < _lista.length; i++) {
        if (compras.contains(_lista[i].descricao)) {
          _lista[i] = _lista[i].com({'cartao': cartao.codigo});
        }
      }
    }
    definirLimite('Alimentação', 70000);
    acertarSaldo(180000, hoje, Lado.tudo);
    pronta = true;
  }

  static const _chave = 'transacoes';
  static const _lote = 500; // o máximo que a API aceita por vez
  // O que a conta guarda uma vez só, na fila dos cadastros.
  static const _negocio = 'negocio:', _nome = 'nome:', _gasto = 'gasto:';

  final List<Transacao> _lista = [];
  final Map<String, int> _limites = {}; // categoria -> centavos por mês
  // O que a pessoa disse que não é assinatura. Só neste aparelho.
  final Set<String> _naoAssina = {};
  // Alarmes que ela já respondeu ("fui eu"). Só neste aparelho.
  final Set<String> _conhecidos = {};
  // O negócio que ela separa da casa, como "Consultório", e o lado que as
  // telas estão mostrando. Só neste aparelho; de quem é cada gasto, sincroniza.
  String? _nomeDoTrabalho;
  Lado _lado = Lado.tudo;

  // Quanto ela disse que gasta por mês, mais ou menos.
  int? _gastoPorMes;
  int? get gastoPorMes => _gastoPorMes;
  void informarGasto(int centavos) => _mudar(() => _porGasto(centavos));
  void _porGasto(int? centavos) {
    if (centavos == _gastoPorMes) return;
    _gastoPorMes = centavos;
    if (conectada) _cadastrosAEnviar[_gasto] = ++_revisao;
  }

  // Os lados em que ela já disse quanto tem. Saldo zero também é resposta.
  final Set<String> _saldosDitos = {};
  bool _disseSaldo(Lado l) => _saldosDitos.contains(_ladoDe(l));
  static String _ladoDe(Lado l) => l == Lado.trabalho ? 'trabalho' : 'pessoal';

  // O último dia em que ela disse "é isso mesmo", e o último "agora não". Só
  // neste aparelho.
  final Map<String, DateTime> _conferidos = {}, _adiados = {};
  static const _diasParaConferir = 7;
  DateTime? conferidoEm(Lado l) => _conferidos[_ladoDe(l)];
  void conferirSaldo(DateTime hoje, Lado l) =>
      _mudar(() => _conferidos[_ladoDe(l)] = soDia(hoje));
  void adiarConferencia(DateTime hoje, Lado l) =>
      _mudar(() => _adiados[_ladoDe(l)] = soDia(hoje));

  // Hora de perguntar se o saldo ainda bate? No máximo uma vez por semana, e
  // só para quem já disse quanto tem. Com tudo junto, pergunta o da pessoa.
  Lado? conferenciaDeHoje(DateTime hoje) {
    final l = lado == Lado.trabalho ? Lado.trabalho : Lado.pessoal;
    if (demonstracao ||
        temExemplos ||
        _emDuvida(l) || // aí a pergunta é outra
        !saldosInformados.contains(l)) {
      return null;
    }
    final recente = [
      _conferidos[_ladoDe(l)],
      _adiados[_ladoDe(l)],
    ].any((d) => d != null && diasAte(d, hoje) < _diasParaConferir);
    return recente ? null : l;
  }

  // Como ela quer ser chamada, e em que pergunta do primeiro acesso parou.
  String _nomeDaPessoa = '';
  String get nomeDaPessoa => _nomeDaPessoa;
  void chamar(String nome) => _mudar(() => _porNome(nome));
  void _porNome(String nome) {
    if (nome == _nomeDaPessoa) return;
    _nomeDaPessoa = nome;
    if (conectada) _cadastrosAEnviar[_nome] = ++_revisao;
  }

  int _etapa = 0;
  int get etapa => _etapa;
  // Ainda no meio das perguntas: grava sem avisar as telas a cada letra.
  Future<void> lembrarInicio(int etapa, String nome) async {
    _etapa = etapa;
    if (conectada && nome != _nomeDaPessoa) chamar(nome);
    _nomeDaPessoa = nome;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('etapaDoInicio', etapa);
    await prefs.setString('nomeDaPessoa', nome);
  }

  // As abas que ainda vão se explicar, na primeira vez que ela abrir cada uma.
  // Quem já usava o app não tem nenhuma.
  final Set<String> _dicas = {};
  bool temDica(int aba) => _dicas.contains('$aba');
  Future<void> _guardarDicas() async {
    notifyListeners();
    if (demonstracao) return;
    await (await SharedPreferences.getInstance()).setStringList(
      'dicas',
      _dicas.toList(),
    );
  }

  void prepararDicas() {
    _dicas.addAll(['1', '2', '3', '4']);
    _guardarDicas();
  }

  void viuDica(int aba) {
    _dicas.remove('$aba');
    _guardarDicas();
  }

  final _cartoes = Colecao('cartoes', CartaoDeCredito.deMapa);
  final _fixas = Colecao('fixas', Fixa.deMapa);
  final _metas = Colecao('metas', Meta.deMapa);
  final _categorias = Colecao('categorias', CategoriaCriada.deMapa);
  late final List<Colecao<Cadastro>> _colecoes = [
    _cartoes,
    _fixas,
    _metas,
    _categorias,
  ];

  // Mudanças à espera de envio: código (ou categoria) -> revisão. A revisão
  // diz se o item mudou DE NOVO enquanto o envio estava no caminho.
  final Map<String, int> _aGuardar = {}, _aApagar = {}, _limitesAEnviar = {};
  // Aqui a chave é "cartoes:código". Se o item sumiu da coleção, é para apagar.
  final Map<String, int> _cadastrosAEnviar = {};
  int _revisao = 0;
  // Como estava, antes de mudar aqui, cada cadastro que já foi enviado. Com
  // isso dá para juntar o que mudou neste aparelho com o que mudou no outro.
  final Map<String, Map<String, dynamic>> _bases = {};
  // O que o servidor não aceitou, na revisão em que recusou. Fica só aqui, sem
  // travar o resto; se a pessoa corrigir, a revisão muda e tenta de novo.
  final Map<String, ({int revisao, String motivo})> _recusados = {};

  // O que não deu para ler, do jeito que estava salvo.
  final Set<String> _ilegiveis = {};
  bool _avisarDefeito = false; // ela ainda não viu o aviso
  String? _copiaLocal; // feita sozinha antes de trocar muita coisa
  // Apagou ou trocou: quem mostra o "Desfazer" é a Casca.
  void Function(String texto, VoidCallback desfazer)? aoPoderDesfazer;

  bool conectada = false;
  VoidCallback? aoMudar; // a Conta escuta aqui para sincronizar

  bool pronta = false; // já terminou de ler o aparelho?
  bool novata = false; // primeira vez que a pessoa abre o app

  // O que as telas mostram: só o lado escolhido. `todas` é o que está guardado.
  List<Transacao> get lista => verDe(_vale, lado);
  List<Transacao> get todas => List.unmodifiable(_vale);
  Set<String> get conhecidos => Set.unmodifiable(_conhecidos);

  bool get temTrabalho =>
      _nomeDoTrabalho != null ||
      _lista.any((t) => t.trabalho) ||
      todasFixas.any((f) => f.trabalho);
  String get nomeDoTrabalho => _nomeDoTrabalho ?? 'Negócio';
  Lado get lado => temTrabalho ? _lado : Lado.tudo;
  // Limites e metas são da pessoa, e não do negócio.
  Lado get _daPessoa => temTrabalho ? Lado.pessoal : Lado.tudo;
  List<Transacao> get listaDaPessoa => verDe(_vale, _daPessoa);

  Map<String, int> get limites => Map.unmodifiable(_limites);
  Set<String> get naoAssina => Set.unmodifiable(_naoAssina);
  int get pendentes =>
      _aGuardar.length +
      _aApagar.length +
      _limitesAEnviar.length +
      _cadastrosAEnviar.length;
  bool get temExemplos => !demonstracao && _lista.any((t) => t.exemplo);
  List<CartaoDeCredito> get cartoes => _cartoes.itens.values.toList();
  List<Fixa> get fixas => verFixasDe(todasFixas, lado);
  List<Fixa> get todasFixas => _fixas.itens.values.toList();
  List<Meta> get metas => _metas.itens.values.toList();
  List<CategoriaCriada> get categoriasCriadas =>
      _categorias.itens.values.toList();

  // As de sempre e as da pessoa, com "Outros" no fim.
  List<String> categorias({required bool entrada}) {
    final padrao = entrada ? categoriasDeEntrada : categoriasDeGasto;
    return [
      ...padrao.where((c) => c != 'Outros'),
      for (final c in categoriasCriadas)
        if (c.ehEntrada == entrada) c.nome,
      'Outros',
    ];
  }

  // "Posso gastar?" é uma pergunta da pessoa: o dinheiro do negócio não conta.
  Simulador simulador(DateTime hoje) => Simulador(
    panorama(hoje, _daPessoa),
    metas,
    _gastoPorMes,
    _disseSaldo(_daPessoa),
  );

  // O futuro do lado que está na tela. O do negócio sai só do que ele gastou.
  Simulador futuro(DateTime hoje) => lado == Lado.trabalho
      ? Simulador(panorama(hoje), const [])
      : simulador(hoje);

  Panorama panorama(DateTime hoje, [Lado? de]) => Panorama(
    lista: verDe(_vale, de ?? lado),
    fixas: verFixasDe(todasFixas, de ?? lado),
    cartoes: cartoes,
    hoje: hoje,
    inteiro: temTrabalho ? tudo(hoje) : null,
  );

  // Em que mês isto vai pesar, antes mesmo de salvar.
  DateTime mesQuePesaria(Iterable<Transacao> novas) {
    final codigos = {for (final t in novas) t.codigo};
    return Panorama(
      lista: [
        for (final t in _vale)
          if (!codigos.contains(t.codigo)) t,
        ...novas,
      ],
      fixas: const [],
      cartoes: cartoes,
      hoje: relogio(),
    ).mesQuePesa(novas.first);
  }

  // Tudo o que está guardado, sem separar: é com isto que se confere o extrato.
  Panorama tudo(DateTime hoje) =>
      Panorama(lista: _vale, fixas: todasFixas, cartoes: cartoes, hoje: hoje);

  // Só o que é da pessoa: os números de exemplo não viram lembrete nem vão
  // para o contador.
  Panorama semExemplos(DateTime hoje, [Lado de = Lado.tudo]) => Panorama(
    lista: verDe(_vale.where((t) => !t.exemplo && !_ehExemplo(t.codigo)), de),
    fixas: verFixasDe(todasFixas.where((f) => !_ehExemplo(f.codigo)), de),
    cartoes: cartoes,
    hoje: hoje,
  );

  Future<void> carregar() async {
    final prefs = await SharedPreferences.getInstance();
    await _resgatar(prefs);
    final semCodigo = _ler(prefs);
    // O que não deu para ler sai da lista: a cópia vem antes de tudo.
    await _guardarIlegiveis(prefs);
    // Lançamentos de versões antigas acabaram de ganhar um código.
    if (semCodigo) await _salvar();
    _tirarRestosIntactos();
    lancarAutomaticas(relogio());
    _ordenar();
    // Quem fechou no meio das perguntas volta para elas; quem já usava o app
    // antes de elas existirem, não.
    novata =
        !conectada &&
        !(prefs.getBool('apresentado') ??
            (_lista.isNotEmpty || cartoes.isNotEmpty));
    if (novata) await prefs.setBool('apresentado', false);
    pronta = true;
    notifyListeners();
  }

  // Outra aba do site salvou: fica com o que está guardado agora. Nada é
  // escrito aqui, senão as duas abas ficariam se respondendo.
  Future<void> recarregar() async {
    if (!pronta || demonstracao) return;
    final prefs = await SharedPreferences.getInstance();
    int antes;
    do {
      antes = _vezesQueSalvou;
      await _salvando;
      await prefs.reload();
    } while (antes != _vezesQueSalvou);
    _esvaziar();
    _ler(prefs);
    _ordenar();
    novata = !conectada && prefs.getBool('apresentado') == false;
    notifyListeners();
  }

  void _esvaziar() {
    _lista.clear();
    _limites.clear();
    _naoAssina.clear();
    _conhecidos.clear();
    _gastoPorMes = null;
    _saldosDitos.clear();
    _conferidos.clear();
    _adiados.clear();
    _duvidas.clear();
    _porConfirmar.clear();
    _nomeDaPessoa = '';
    _etapa = 0;
    _dicas.clear();
    _bases.clear();
    _recusados.clear();
    _ilegiveis.clear();
    for (final colecao in _colecoes) {
      colecao.itens.clear();
    }
    for (final (_, mapa) in _filas) {
      mapa.clear();
    }
  }

  // Item por item: um com defeito não esconde os outros. Devolve se algum
  // lançamento ainda não tinha código.
  bool _ler(SharedPreferences prefs) {
    conectada = prefs.containsKey('conta');
    _copiaLocal = prefs.getString('copia');
    _ilegiveis.addAll(prefs.getStringList('ilegiveis') ?? []);
    _avisarDefeito = prefs.getBool('avisarDefeito') ?? false;
    final mapas = _abrir(prefs, _chave);
    _lista.addAll(
      lerItens(mapas, Transacao.deMapa, (item) => _separar(_chave, item)),
    );
    _lerOResto(prefs);
    return mapas.any((m) => m is Map && m['codigo'] == null);
  }

  List _abrir(SharedPreferences prefs, String nome) {
    final texto = prefs.getString(nome);
    try {
      return jsonDecode(texto ?? '[]') as List;
    } catch (_) {
      _separar(nome, texto);
      return const [];
    }
  }

  void _separar(String parte, Object? dado) {
    if (_ilegiveis.add(jsonEncode({'parte': parte, 'dado': dado}))) {
      _avisarDefeito = true;
    }
  }

  Future<void> _guardarIlegiveis(SharedPreferences prefs) async {
    if (_ilegiveis.isEmpty && !_avisarDefeito) return;
    await prefs.setStringList('ilegiveis', _ilegiveis.toList());
    await prefs.setBool('avisarDefeito', _avisarDefeito);
  }

  // Até a 3.2, um item com defeito escondia todos os outros, e o app abria
  // vazio. O texto antigo ficou guardado: vira uma cópia que ela pode trazer.
  Future<void> _resgatar(SharedPreferences prefs) async {
    final partes = <String, List>{};
    for (final nome in [_chave, for (final c in _colecoes) c.nome]) {
      final texto = prefs.getString('${nome}_ilegivel');
      if (texto == null) continue;
      try {
        partes[nome] = jsonDecode(texto) as List;
      } catch (_) {
        _separar(nome, texto);
      }
    }
    if (partes.isNotEmpty) {
      _avisarDefeito = true;
      _copiaLocal = jsonEncode({
        'foldCopia': versaoDaCopia,
        'feitaEm': relogio().toIso8601String(),
        'lancamentos': partes.remove(_chave) ?? [],
        ...partes,
      });
      await prefs.setString('copia', _copiaLocal!);
    }
    await _guardarIlegiveis(prefs);
    for (final nome in [_chave, for (final c in _colecoes) c.nome]) {
      await prefs.remove('${nome}_ilegivel');
    }
  }

  void _lerOResto(SharedPreferences prefs) {
    for (final colecao in _colecoes) {
      colecao.receber(
        _abrir(prefs, colecao.nome),
        espera: (_) => false,
        comDefeito: (item) => _separar(colecao.nome, item),
      );
    }
    _publicarIcones();
    _naoAssina.addAll(prefs.getStringList('naoAssina') ?? []);
    _conhecidos.addAll(prefs.getStringList('conhecidos') ?? []);
    _nomeDoTrabalho = prefs.getString('nomeDoTrabalho');
    _gastoPorMes = prefs.getInt('gastoPorMes');
    _saldosDitos.addAll(prefs.getStringList('saldosDitos') ?? []);
    _lerDias(prefs.getString('saldoConferido'), _conferidos);
    _lerDias(prefs.getString('saldoAdiado'), _adiados);
    _lerDuvidas(prefs.getString('saldosEmDuvida'));
    _porConfirmar.addAll(prefs.getStringList('porConfirmar') ?? []);
    _nomeDaPessoa = prefs.getString('nomeDaPessoa') ?? '';
    _etapa = prefs.getInt('etapaDoInicio') ?? 0;
    _dicas.addAll(prefs.getStringList('dicas') ?? []);
    _lado = Lado.values.asNameMap()[prefs.getString('lado')] ?? Lado.tudo;
    try {
      final limites = jsonDecode(prefs.getString('limites') ?? '{}') as Map;
      _limites.addAll(limites.cast<String, int>());
      final fila = jsonDecode(prefs.getString('pendencias') ?? '{}') as Map;
      for (final (nome, mapa) in _filas) {
        for (final chave in (fila[nome] as List? ?? []).cast<String>()) {
          mapa[chave] = ++_revisao;
        }
      }
      final bases = jsonDecode(prefs.getString('bases') ?? '{}') as Map;
      _bases.addAll(bases.cast());
    } catch (_) {
      // Fila ilegível: reenvia tudo. O código único impede duplicar.
      _marcarTudo();
    }
  }

  static void _lerDias(Object? texto, Map<String, DateTime> dias) {
    try {
      for (final MapEntry(:key, :value)
          in (jsonDecode(texto as String? ?? '{}') as Map).entries) {
        dias['$key'] = DateTime.parse(value as String);
      }
    } catch (_) {
      // Ilegível: no máximo pergunta de novo antes da hora.
    }
  }

  static String _escreverDias(Map<String, DateTime> dias) =>
      jsonEncode({for (final d in dias.entries) d.key: diaIso(d.value)});

  List<(String, Map<String, int>)> get _filas => [
    ('guardar', _aGuardar),
    ('apagar', _aApagar),
    ('limites', _limitesAEnviar),
    ('cadastros', _cadastrosAEnviar),
  ];

  // Cria ou, se já existe, substitui.
  void guardarTodos(Iterable<Transacao> vistos) => _mudar(() {
    final novos = vistos.map((t) => t.real).toList();
    final codigos = novos.map((t) => t.codigo).toSet();
    _mexeuNoAcerto(codigos);
    _lista.removeWhere((x) => codigos.contains(x.codigo));
    _lista.addAll(novos);
    _marcarGuardados(novos);
  });

  void apagarTodos(Iterable<Transacao> velhos) => _mudar(() {
    final codigos = velhos.map((t) => t.codigo).toSet();
    _mexeuNoAcerto(codigos);
    _lista.removeWhere((x) => codigos.contains(x.codigo));
    _pularMeses(codigos, pular: true);
    velhos.forEach(_marcarApagado);
  });

  void _marcarApagado(Transacao t) {
    if (!conectada || t.exemplo) return;
    _aGuardar.remove(t.codigo);
    _aApagar[t.codigo] = ++_revisao;
  }

  // O app só conhece o que foi lançado. Para bater com o banco, a diferença
  // vira um "Saldo inicial" antes do primeiro mês, sem mexer em nenhum outro.
  // Com tudo junto na tela, a diferença fica do lado da pessoa.
  void acertarSaldo(int certo, DateTime hoje, Lado de) =>
      _mudar(() => _porSaldo(certo, hoje, de));

  void _porSaldo(int certo, DateTime hoje, Lado de) {
    final lado = de == Lado.trabalho ? Lado.trabalho : Lado.pessoal;
    _saldosDitos.add(_ladoDe(lado));
    _duvidas.remove(lado);
    // Se havia mais de um, fica o primeiro pelo código: dois aparelhos que
    // arrumem isto ao mesmo tempo escolhem o mesmo.
    final feitos = _acertosDe(lado);
    final feito = feitos.firstOrNull;
    final codigos = {for (final t in feitos) t.codigo};
    _lista.removeWhere((t) => codigos.contains(t.codigo));
    final valor = certo - panorama(hoje, de).saldoHoje;
    (valor == 0 ? feitos : feitos.skip(1)).forEach(_marcarApagado);
    if (valor == 0) return;
    final primeiro = _lista
        .where((t) => t.descricao != nomeDoAcerto)
        .map((t) => mesDe(t.data))
        .fold(mesDe(hoje), (a, b) => b.isBefore(a) ? b : a);
    final novo = Transacao(
      id: feito?.id,
      codigo: feito?.codigo,
      descricao: nomeDoAcerto,
      centavos: valor.abs(),
      ehEntrada: valor > 0,
      categoria: 'Outros',
      trabalho: lado == Lado.trabalho,
      data: DateTime(primeiro.year, primeiro.month, 0, 12),
    );
    _lista.add(novo);
    _marcarGuardados([novo]);
  }

  // ------------------------- UM SALDO SÓ ------------------------------
  // Cada aparelho cria o seu "Saldo inicial". Quando dois se encontram (uma
  // cópia, a conta, um aparelho na 3.2), somar os dois inventa dinheiro. Se
  // eles levam ao mesmo saldo hoje, viram um. Se não, quem sabe é ela: até
  // responder, vale o menor, e os dois continuam guardados.

  static const _lados = [Lado.pessoal, Lado.trabalho];

  // Para cada lado, os "Saldo inicial" possíveis. Vazio na maior parte da vida.
  // Um só: ela disse o saldo antes de entrar numa conta, e ele já batia sem
  // acerto nenhum; falta ver o que a conta diz.
  final Map<Lado, List<int>> _duvidas = {};

  void _lerDuvidas(Object? texto) {
    try {
      for (final MapEntry(:key, :value)
          in (jsonDecode(texto as String? ?? '{}') as Map).entries) {
        _duvidas[Lado.values.byName('$key')] = (value as List).cast<int>();
      }
    } catch (_) {
      // Ilegível: se houver dois na lista, a pergunta aparece do mesmo jeito.
    }
  }

  String _escreverDuvidas() =>
      jsonEncode({for (final d in _duvidas.entries) d.key.name: d.value});

  static bool _ehAcertoDe(Transacao t, Lado l) =>
      t.descricao == nomeDoAcerto && t.trabalho == (l == Lado.trabalho);
  List<Transacao> _acertosDe(Lado l, [Iterable<Transacao>? lista]) =>
      (lista ?? _lista).where((t) => _ehAcertoDe(t, l)).toList()
        ..sort((a, b) => a.codigo.compareTo(b.codigo));

  bool _emDuvida(Lado l) =>
      (_duvidas[l]?.length ?? 0) > 1 ||
      _lista.where((t) => _ehAcertoDe(t, l)).length > 1;

  // Quanto ela teria hoje sem o "Saldo inicial" deste lado.
  int _semAcerto(Lado l, DateTime hoje, [Iterable<Transacao>? lista]) =>
      Panorama(
        lista: verDe((lista ?? _lista).where((t) => !_ehAcertoDe(t, l)), l),
        fixas: const [],
        cartoes: cartoes,
        hoje: hoje,
      ).saldoHoje;

  // Os saldos de hoje a que esta lista pode levar, do maior para o menor.
  List<int> _valores(Lado l, DateTime hoje, [Iterable<Transacao>? lista]) {
    final acertos =
        (lista == null ? _duvidas[l] : null) ??
        [for (final t in _acertosDe(l, lista)) t.comSinal];
    if (acertos.isEmpty) return const [];
    final resto = _semAcerto(l, hoje, lista);
    return {for (final a in acertos) resto + a}.toList()
      ..sort((a, b) => b.compareTo(a));
  }

  // O mesmo, contando quem disse um saldo que já batia sem acerto nenhum.
  List<int> _ditos(Lado l, DateTime hoje) => switch (_valores(l, hoje)) {
    [] when _disseSaldo(l) => [_semAcerto(l, hoje)],
    final v => v,
  };

  // O que falta ela responder: "Quanto você tem hoje?".
  Map<Lado, List<int>> saldosEmDuvida(DateTime hoje) => demonstracao
      ? const {}
      : {
          for (final l in _lados)
            if (_emDuvida(l)) l: _valores(l, hoje),
        };

  // Dois saldos se encontraram, e estes são os que ela disse ter hoje.
  void _decidir(Lado l, Iterable<int> valores, DateTime hoje) {
    final todos = valores.toSet().toList()..sort((a, b) => b.compareTo(a));
    if (todos.length == 1) return _porSaldo(todos.single, hoje, l);
    _duvidar(l, todos, hoje);
  }

  void _duvidar(Lado l, List<int> valores, DateTime hoje) {
    final resto = _semAcerto(l, hoje);
    _duvidas[l] = [for (final v in valores) v - resto];
  }

  // A lista que vale nas contas: um "Saldo inicial" de cada lado, no máximo.
  List<Transacao> get _vale {
    final duvidas = _lados.where(_emDuvida).toList();
    if (duvidas.isEmpty) return _lista;
    return [
      for (final t in _lista)
        if (!duvidas.any((l) => _ehAcertoDe(t, l))) t,
      for (final l in duvidas) ?_menorAcerto(l),
    ]..sort(_maisNovoPrimeiro);
  }

  Transacao? _menorAcerto(Lado l) {
    final acertos = _acertosDe(l);
    final menor = (_duvidas[l] ?? [for (final t in acertos) t.comSinal]).reduce(
      min,
    );
    if (menor == 0 || acertos.isEmpty) return null;
    return acertos.first.com({'centavos': menor.abs(), 'ehEntrada': menor > 0});
  }

  // Na dúvida ela só vê um "Saldo inicial". Mexer nele também é responder: os
  // outros saem junto.
  void _mexeuNoAcerto(Set<String> codigos) {
    for (final l in _lados.where(_emDuvida).toList()) {
      final acertos = _acertosDe(l);
      if (!acertos.any((t) => codigos.contains(t.codigo))) continue;
      _duvidas.remove(l);
      for (final t in acertos.where((t) => !codigos.contains(t.codigo))) {
        _lista.remove(t);
        _marcarApagado(t);
      }
    }
  }

  List<Lado> get saldosInformados => [
    for (final (lado, doTrabalho) in [
      (Lado.pessoal, false),
      (Lado.trabalho, true),
    ])
      if (_disseSaldo(lado) ||
          _lista.any(
            (t) => t.descricao == nomeDoAcerto && t.trabalho == doTrabalho,
          ))
        lado,
  ];

  // Trazer o passado de um extrato não muda quanto ela tem hoje: quem se
  // ajusta é o "Saldo inicial".
  void manterSaldo(DateTime hoje, VoidCallback mudanca) {
    final informados = saldosInformados;
    final antes = {for (final l in informados) l: _ditos(l, hoje)};
    final duvida = informados.where(_emDuvida).toSet();
    mudanca();
    _mudar(() {
      antes.forEach(
        (l, saldos) => duvida.contains(l)
            ? _duvidar(l, saldos, hoje) // importar não responde por ela
            : _porSaldo(saldos.single, hoje, l),
      );
    });
  }

  // Faz a mudança e devolve como desfazer. Volta só o que ela tocou: o que a
  // pessoa fizer depois continua.
  VoidCallback desfazivel(VoidCallback mudanca) {
    final terminar = observar();
    mudanca();
    return terminar();
  }

  // Faz a mudança e mostra o "Desfazer".
  void comDesfazer(String texto, VoidCallback mudanca) {
    final volta = desfazivel(mudanca);
    aoPoderDesfazer?.call(texto, volta);
  }

  Map<String, Object> _fotografar() => {
    for (final t in _lista) t.codigo: t,
    for (final c in _colecoes)
      for (final i in c.itens.values) '${c.nome}:${i.codigo}': i,
    for (final MapEntry(:key, :value) in _limites.entries)
      'limites:$key': value,
    'negocio:': ?_nomeDoTrabalho,
    'gasto:': ?_gastoPorMes,
    for (final c in _saldosDitos) 'saldosDitos:$c': true,
    for (final c in _naoAssina) 'naoAssina:$c': true,
    for (final c in _conhecidos) 'conhecidos:$c': true,
    for (final d in _duvidas.entries) 'duvida:${d.key.name}': '${d.value}',
    for (final d in _conferidos.entries) 'conferido:${d.key}': d.value,
    for (final d in _adiados.entries) 'adiado:${d.key}': d.value,
    'nome:': _nomeDaPessoa,
    'lado:': _lado,
  };

  // O mesmo, para uma mudança em etapas: chame o que isto devolve quando
  // acabar, e então vem o desfazer.
  VoidCallback Function() observar() {
    final foto = _fotografar;
    bool igual(Object? a, Object? b) =>
        identical(a, b) ||
        switch ((a, b)) {
          (final Transacao a, final Transacao b) =>
            jsonEncode(a.paraMapa()) == jsonEncode(b.paraMapa()),
          (final Cadastro a, final Cadastro b) =>
            jsonEncode(a.paraMapa()) == jsonEncode(b.paraMapa()),
          _ => a == b,
        };
    final antes = foto();
    return () {
      final depois = foto();
      final mudou = {
        ...antes.keys,
        ...depois.keys,
      }.where((k) => !igual(antes[k], depois[k])).toList();
      return () => _voltar(mudou, antes, depois);
    };
  }

  void _voltar(
    List<String> mudou,
    Map<String, Object> antes,
    Map<String, Object> depois,
  ) => _mudar(() {
    final ladoDeAgora = _lado; // devolver o negócio também o muda
    // Mexeu no saldo, e depois disso ela disse quanto tem: vale o que disse.
    final hoje = relogio();
    final dito = {
      for (final l in _lados)
        if (!_emDuvida(l) &&
            _disseSaldo(l) &&
            _saldoNa(depois, l) != _saldoNa(antes, l) &&
            _saldoNa(depois, l) != _saldoNa(_fotografar(), l))
          l: _ditos(l, hoje).single,
    };
    for (final chave in mudou) {
      final era = antes[chave];
      final dois = chave.indexOf(':');
      if (dois < 0) {
        _lista.removeWhere((t) => t.codigo == chave);
        if (era is Transacao) {
          _lista.add(era);
          _marcarGuardados([era]);
        } else {
          _marcarApagado(depois[chave] as Transacao);
        }
        continue;
      }
      final (nome, codigo) = (
        chave.substring(0, dois),
        chave.substring(dois + 1),
      );
      switch (nome) {
        case 'limites':
          _porLimite(codigo, era as int?);
          continue;
        case 'negocio':
          _porNegocio(era as String?);
          continue;
        case 'gasto':
          _porGasto(era as int?);
          continue;
        case 'duvida':
          final l = Lado.values.byName(codigo);
          era == null
              ? _duvidas.remove(l)
              : _duvidas[l] = (jsonDecode(era as String) as List).cast();
          continue;
        // Estes três só voltam se ela não mexeu de novo.
        case 'conferido' || 'adiado':
          final dias = nome == 'conferido' ? _conferidos : _adiados;
          if (dias[codigo] != depois[chave]) continue;
          era == null ? dias.remove(codigo) : dias[codigo] = era as DateTime;
          continue;
        case 'nome':
          if (_nomeDaPessoa == depois[chave]) _porNome(era! as String);
          continue;
        case 'lado':
          if (ladoDeAgora == depois[chave]) _lado = era! as Lado;
          continue;
        case 'naoAssina' || 'conhecidos' || 'saldosDitos':
          final conjunto = switch (nome) {
            'naoAssina' => _naoAssina,
            'conhecidos' => _conhecidos,
            _ => _saldosDitos,
          };
          era == null ? conjunto.remove(codigo) : conjunto.add(codigo);
          continue;
      }
      final colecao = _colecoes.firstWhere((c) => c.nome == nome);
      era == null
          ? _tirar(colecao, depois[chave] as Cadastro)
          : _repor(colecao, era as Cadastro);
    }
    dito.forEach((l, saldo) => _porSaldo(saldo, hoje, l));
    // Desfeito fora de ordem, o "Saldo inicial" pode sair e a pergunta ficar:
    // o menor continua valendo até ela responder.
    for (final l in _lados.where(_emDuvida).toList()) {
      if (_acertosDe(l).isNotEmpty) continue;
      final valores = _valores(l, hoje);
      _porSaldo(valores.last, hoje, l);
      _duvidar(l, valores, hoje);
    }
  });

  // O que uma foto diz do saldo deste lado, para comparar com outra.
  static String _saldoNa(Map<String, Object> foto, Lado l) => [
    foto['duvida:${l.name}'],
    for (final t in foto.values)
      if (t is Transacao && _ehAcertoDe(t, l)) '${t.codigo} ${t.comSinal}',
  ].join('|');

  void _repor(Colecao colecao, Cadastro item) {
    _lembrarBase(colecao, item.codigo);
    colecao.itens[item.codigo] = item;
    _marcarCadastro(colecao, item.codigo);
  }

  // Desfazer: devolve os apagados. A ordem vem da data, então não importa
  // o que mudou na lista nesse meio tempo.
  void restaurar(Iterable<Transacao> apagados) => _mudar(() {
    final codigos = _lista.map((t) => t.codigo).toSet();
    final voltam = apagados
        .where((t) => !codigos.contains(t.codigo))
        .map((t) => t.real)
        .toList();
    _lista.addAll(voltam);
    _pularMeses(voltam.map((t) => t.codigo).toSet(), pular: false);
    _marcarGuardados(voltam);
  });

  // Apagar o lançamento de uma conta automática quer dizer "este mês não teve";
  // sem anotar isso, ela entraria sozinha outra vez.
  void _pularMeses(Set<String> codigos, {required bool pular}) {
    for (final f in todasFixas.where((f) => f.automatica)) {
      final hoje = mesDe(relogio());
      final meses = {
        for (var m = f.inicio; !m.isAfter(hoje); m = somarMeses(m, 1))
          if (codigos.contains(f.codigoEm(m))) m,
      };
      if (meses.isEmpty) continue;
      _por(
        _fixas,
        f.comPulados(
          pular ? f.pulados.union(meses) : f.pulados.difference(meses),
        ),
      );
    }
  }

  // ---------------------------- CADASTROS -----------------------------

  void guardarCartao(CartaoDeCredito c) => _mudar(() => _por(_cartoes, c));
  void guardarFixa(Fixa f) => _mudar(() {
    _por(_fixas, f.real);
    lancarAutomaticas(relogio());
  });
  // Este lançamento é a baixa de uma conta que ainda está cadastrada?
  bool temFixaDe(Transacao t) =>
      todasFixas.any((f) => raizDe(f.codigo) == raizDe(t.codigo));
  void guardarFixas(Iterable<Fixa> fixas) => _mudar(() {
    for (final f in fixas) {
      _por(_fixas, f.real);
    }
    lancarAutomaticas(relogio());
  });
  void guardarMeta(Meta m) => _mudar(() => _por(_metas, m));
  void criarCategoria(CategoriaCriada c) => _mudar(() => _por(_categorias, c));

  void marcarFatura(Fatura f, {required bool paga}) => guardarCartao(
    f.cartao.comPagas(
      paga ? {...f.cartao.pagas, f.mes} : ({...f.cartao.pagas}..remove(f.mes)),
    ),
  );

  // "Este mês não teve": a conta fixa volta só no próximo.
  void pularFixa(Fixa f, DateTime mes) => comDesfazer(
    '"${f.descricao}" não teve em ${nomeDoMes(mes)}',
    () => _mudar(() => _por(_fixas, f.real.comPulados({...f.pulados, mes}))),
  );

  // O que já foi lançado continua: some só o cadastro.
  void apagarFixa(Fixa f) =>
      comDesfazer('"${f.descricao}" apagada', () => tirarFixa(f));
  // Se o valor muda com os meses, a conta são várias regras: saem todas.
  void tirarFixa(Fixa f) => _mudar(() {
    for (final x in todasFixas) {
      if (raizDe(x.codigo) == raizDe(f.codigo)) _tirar(_fixas, x);
    }
  });
  void apagarMeta(Meta m) =>
      comDesfazer('"${m.nome}" apagada', () => _mudar(() => _tirar(_metas, m)));
  void apagarCategoria(CategoriaCriada c) =>
      _mudar(() => _tirar(_categorias, c));

  // Sem o cartão, as compras dele passam a ter saído da conta.
  void apagarCartao(CartaoDeCredito c) => comDesfazer(
    '"${c.nome}" apagado',
    () => _mudar(() {
      _tirar(_cartoes, c);
      _soltarCompras(c);
    }),
  );

  void _soltarCompras(CartaoDeCredito c) {
    for (final f in todasFixas.where((f) => f.cartao == c.codigo)) {
      _por(_fixas, Fixa.deMapa({...f.paraMapa(), 'cartao': null}));
    }
    final compras = _lista.where((t) => t.cartao == c.codigo).toList();
    _lista.removeWhere((t) => t.cartao == c.codigo);
    final soltas = [
      for (final t in compras) t.com({'cartao': null}),
    ];
    _lista.addAll(soltas);
    _marcarGuardados(soltas);
  }

  void _por<T extends Cadastro>(Colecao<T> colecao, T item) {
    _lembrarBase(colecao, item.codigo);
    colecao.itens[item.codigo] = item;
    _marcarCadastro(colecao, item.codigo);
  }

  void _lembrarBase(Colecao colecao, String codigo) {
    final chave = '${colecao.nome}:$codigo';
    final antes = colecao.itens[codigo];
    if (conectada && antes != null && !_cadastrosAEnviar.containsKey(chave)) {
      _bases[chave] = antes.paraMapa();
    }
  }

  void _tirar(Colecao colecao, Cadastro item) {
    colecao.itens.remove(item.codigo);
    _marcarCadastro(colecao, item.codigo);
  }

  // Compara a planilha com o que já está em Contas, antes de mostrar.
  void prepararPlano(Plano plano, DateTime hoje) {
    final atual = mesDe(hoje);
    final codigos = {for (final t in _lista) t.codigo};
    // Cada pagamento responde por uma linha só da planilha.
    final livres = [
      for (final t in _lista)
        if (t.cartao == null &&
            t.parcela == null &&
            !plano.trouxe(t) &&
            !plano.raizes.contains(raizDe(t.codigo)))
          t,
    ];
    for (final c in plano.contas) {
      final antes = todasFixas
          .where((f) => raizDe(f.codigo) == raizDe(c.codigo))
          .toList();
      if (antes.firstOrNull case final f?) {
        c
          ..categoria = f.categoria
          ..trabalho = f.trabalho
          ..cartao = f.cartao
          ..automatica = f.automatica;
      }
      c.jaTem = todasFixas
          .where(
            (f) =>
                !f.umaVez &&
                f.ehEntrada == c.ehEntrada &&
                (f.fim == null || !f.fim!.isBefore(atual)) &&
                !plano.raizes.contains(raizDe(f.codigo)) &&
                chaveDaAssinatura(f.descricao) == chaveDaAssinatura(c.nome),
          )
          .firstOrNull;
      // O mês que passou sem ela marcar como pago continua em aberto.
      c.abertos = {
        for (final MapEntry(key: mes, value: t) in c.meses.entries)
          if (plano.aberto(t, hoje) || antes.any((f) => f.valeEm(mes))) mes,
      };
      c.jaLancados = {};
      for (final MapEntry(key: mes, value: t) in c.meses.entries) {
        if (mes.isAfter(atual) ||
            codigos.contains(codigoNoMes(c.codigo, mes))) {
          continue;
        }
        int longe(Transacao x) => diasAte(t.data, x.data).abs();
        final iguais = [
          for (final x in livres)
            if (x.ehEntrada == t.ehEntrada &&
                mesmoDinheiro(
                  nome: t.descricao,
                  centavos: t.centavos,
                  dia: t.data,
                  texto: x.descricao,
                  valor: x.centavos,
                  data: x.data,
                ))
              x,
        ];
        if (iguais.isEmpty) continue;
        final dela = iguais.reduce((a, b) => longe(b) < longe(a) ? b : a);
        livres.remove(dela);
        c.jaLancados[mes] = dela;
      }
      c.pago =
          codigos.contains(codigoNoMes(c.codigo, atual)) ||
          c.jaLancados.containsKey(atual);
    }
    plano.preparado = true;
  }

  // Traz a planilha inteira e devolve como desfazer.
  VoidCallback aplicarPlano(Plano plano, DateTime hoje) =>
      desfazivel(() => _aplicarPlano(plano, hoje));

  void _aplicarPlano(Plano plano, DateTime hoje) {
    // O cartão que ela já cadastrou continua sendo o mesmo, com o que ela
    // ajustou; da planilha vem só o que faltava.
    final meus = <String, CartaoDeCredito>{};
    for (final c in plano.cartoes) {
      final meu = cartoes
          .where(
            (x) =>
                x.codigo == c.codigo ||
                x.banco != null && x.banco == c.banco ||
                simplificar(x.nome) == simplificar(c.nome),
          )
          .firstOrNull;
      meus[c.codigo] = meu == null
          ? c
          : CartaoDeCredito.deMapa({
              ...meu.paraMapa(),
              'limite': (meu.limite ?? c.limite ?? 0) == 0
                  ? null
                  : (meu.limite ?? c.limite)! / 100,
            }).comPagas({...meu.pagas, ...c.pagas});
    }

    if (!plano.preparado) prepararPlano(plano, hoje);
    final atual = mesDe(hoje);
    final aqui = {for (final t in _lista) t.codigo: t};
    final daConta = {
      for (final c in plano.contas)
        for (final t in c.meses.values) t.codigo,
    };
    final novos = [
      for (final t in plano.lancamentos)
        if (!daConta.contains(t.codigo))
          t.cartao == null ? t : t.com({'cartao': meus[t.cartao]?.codigo}),
      for (final c in plano.contas) ...[
        // O que já passou, a não ser que ela tenha marcado em Contas.
        for (final MapEntry(key: mes, value: t) in c.meses.entries)
          if (!c.abertos.contains(mes) &&
              !c.jaLancados.containsKey(mes) &&
              !aqui.containsKey(codigoNoMes(c.codigo, mes)))
            t.com({'categoria': c.categoria, 'trabalho': c.trabalho}),
        // O pagamento que já estava no app dá baixa na conta.
        for (final MapEntry(key: mes, value: t) in c.jaLancados.entries)
          if (c.abertaEm(mes) && (c.pago || mes != atual))
            t.com({'id': null, 'codigo': codigoNoMes(c.codigo, mes)}),
        if (c.pago &&
            !c.jaLancados.containsKey(atual) &&
            c.abertaEm(atual) &&
            !aqui.containsKey(codigoNoMes(c.codigo, atual)))
          for (final f in c.fixas)
            if (f.valeEm(atual)) f.em(atual),
      ],
    ];
    // Ela desmarcou: volta a ficar em aberto.
    final desmarcadas = {
      for (final c in plano.contas)
        if (!c.pago && c.abertaEm(atual)) codigoNoMes(c.codigo, atual),
    };
    final codigos = {
      for (final t in novos) t.codigo,
      for (final c in plano.contas)
        for (final MapEntry(key: mes, value: t) in c.jaLancados.entries)
          if (c.abertaEm(mes) && (c.pago || mes != atual)) t.codigo,
    };
    final tirados = _lista
        .where(
          (t) =>
              plano.trouxe(t) ||
              codigos.contains(t.codigo) ||
              desmarcadas.contains(t.codigo),
        )
        .toList();
    // A fatura vale o total da planilha: as compras que o app já conhece
    // entram na conta, e só o que falta vira uma linha.
    final conhecidas = Panorama(
      lista: [..._lista.where((t) => !tirados.contains(t)), ...novos],
      fixas: const [],
      cartoes: meus.values.toList(),
      hoje: hoje,
    );
    for (final (:cartao, :mes, :centavos) in plano.faturas) {
      final meu = meus[cartao]!;
      final falta = centavos - conhecidas.fatura(meu, mes).total;
      if (falta <= 0) continue;
      final fecha = meu.fechamentoDa(mes);
      novos.add(
        Transacao(
          codigo: codigoDaFatura(meu.codigo, mes),
          descricao: nomeDaFatura(mes),
          centavos: falta,
          ehEntrada: false,
          categoria: 'Outros',
          data: DateTime(fecha.year, fecha.month, fecha.day - 1, 12),
          cartao: meu.codigo,
        ),
      );
    }

    _mudar(() {
      for (final c in meus.values) {
        _por(_cartoes, c);
      }
      for (final f in todasFixas) {
        if (plano.raizes.contains(raizDe(f.codigo))) _tirar(_fixas, f);
      }
      for (final c in plano.contas) {
        for (final f in c.fixas) {
          _por(_fixas, f);
        }
      }
    });
    apagarTodos(tirados);
    guardarTodos(novos);
  }

  void _marcarCadastro(Colecao colecao, String codigo) {
    if (conectada) _cadastrosAEnviar['${colecao.nome}:$codigo'] = ++_revisao;
    _publicarIcones();
  }

  Future<void> apresentar() async {
    novata = false;
    prepararDicas();
    await (await SharedPreferences.getInstance()).setBool('apresentado', true);
  }

  // O tutorial acabou: as telas voltam a mostrar os dados de verdade.
  void reassumir() {
    _publicarIcones();
    notifyListeners();
  }

  void _publicarIcones() =>
      iconesCriados = {for (final c in categoriasCriadas) c.nome: c.icone};

  // As que entraram sozinhas sem o servidor ter respondido. Se ela mexer na
  // conta fixa antes disso, a conta mudada não as faria de novo.
  final Set<String> _porConfirmar = {};

  // Contas automáticas (e as do cartão) entram sozinhas quando chega o dia,
  // com ou sem internet. Com conta, só vão para o servidor depois de ele
  // responder ([confirmado]): se outro aparelho já lançou, ou mudou o valor, é
  // o de lá que vale.
  void lancarAutomaticas(DateTime hoje, {bool confirmado = false}) {
    // As de exemplo não: o que nasceria delas seria um gasto de verdade.
    final automaticas = todasFixas
        .where((f) => f.automatica && !_ehExemplo(f.codigo))
        .toList();
    final prontas = Panorama(
      lista: _lista,
      fixas: automaticas,
      cartoes: const [],
      hoje: hoje,
    ).previstos(mesDe(hoje)).where((t) => !t.data.isAfter(hoje)).toList();
    if (prontas.isEmpty) return;
    _lista.addAll(prontas);
    if (confirmado) {
      _marcarGuardados(prontas);
    } else if (conectada) {
      _porConfirmar.addAll(prontas.map((t) => t.codigo));
    }
    _ordenar();
    _salvar();
  }

  // Limite de gasto por mês; null tira o limite.
  void definirLimite(String categoria, int? centavos) {
    void mudar() => _mudar(() => _porLimite(categoria, centavos));
    final antes = _limites[categoria];
    if (antes == null || antes == centavos) return mudar();
    comDesfazer(
      'Limite de $categoria ${centavos == null ? 'tirado' : 'mudado'}',
      mudar,
    );
  }

  void _porLimite(String categoria, int? centavos) {
    centavos == null
        ? _limites.remove(categoria)
        : _limites[categoria] = centavos;
    if (conectada) _limitesAEnviar[categoria] = ++_revisao;
  }

  void ignorarAssinatura(String chave) => _mudar(() => _naoAssina.add(chave));
  void devolverAssinatura(String chave) =>
      _mudar(() => _naoAssina.remove(chave));

  // "Fui eu": este alarme não volta.
  void conhecer(String codigo) => _mudar(() => _conhecidos.add(codigo));

  void separarTrabalho(String nome) => _mudar(() => _porNegocio(nome));

  void _porNegocio(String? nome) {
    if (_nomeDoTrabalho == null) _lado = Lado.pessoal;
    _nomeDoTrabalho = nome;
    if (conectada) _cadastrosAEnviar[_negocio] = ++_revisao;
  }

  // Só dá para juntar de novo enquanto nada foi marcado como do negócio.
  bool get podeJuntar =>
      !_lista.any((t) => t.trabalho) && !todasFixas.any((f) => f.trabalho);
  void juntarTrabalho() => _mudar(() => _porNegocio(null));
  void verLado(Lado l) => _mudar(() => _lado = l);

  // Pagou a conta do ano: o gasto entra e ela recomeça para o ano que vem.
  Transacao pagarAnual(Meta m, int centavos, String categoria, DateTime hoje) {
    final gasto = m.pagar(centavos, categoria, hoje);
    comDesfazer('"${m.nome}" paga', () {
      guardarTodos([gasto]);
      guardarMeta(m.proximoAno(centavos));
    });
    return gasto;
  }

  // --------------------------- EXEMPLOS --------------------------------

  void limparExemplos() => _mudar(() => _tirarExemplos(_intacto));

  // Os cadastros de exemplo, e o que nasceu deles, se reconhecem pelo começo
  // do código. Se a pessoa disse "é meu", deixa de ser exemplo.
  static const _deExemplo = 'f01d0000-0000-4000-8000-';
  static String _codigoDeExemplo(int n) => '$_deExemplo${n}00000000000';
  bool _ehExemplo(String codigo) =>
      codigo.startsWith(_deExemplo) && !_conhecidos.contains(codigo);

  // Até a versão 3.2, criar uma conta com os exemplos na tela deixava parte
  // deles para trás, já como gasto de verdade. São estes.
  ({List<Transacao> lancamentos, List<Cadastro> cadastros}) get _restos => (
    lancamentos: [
      for (final t in _lista)
        if (!t.exemplo && _ehExemplo(t.codigo)) t,
    ],
    cadastros: [
      for (final c in _colecoes)
        for (final i in c.itens.values)
          if (_ehExemplo(i.codigo)) i,
    ],
  );

  // O que sobrou dos exemplos e pode ter virado coisa da pessoa: isso se
  // pergunta. Vazio enquanto os exemplos ainda estão na tela.
  List<String> get restosDeExemplo => demonstracao || temExemplos
      ? const []
      : [
          for (final c in _restos.cadastros)
            switch (c) {
              CartaoDeCredito() => 'Cartão ${c.nome}',
              Fixa() => 'Conta fixa ${c.descricao}',
              Meta() => 'Meta ${c.nome}',
              _ => c.codigo,
            },
          for (final t in _restos.lancamentos)
            '${t.descricao}, ${formatarDinheiro(t.centavos)}, ${t.data.day}/${t.data.month}',
        ];

  void tirarRestos() => _mudar(() => _tirarExemplos((_) => true));

  // "São meus": passam a valer como qualquer outro, inclusive na conta.
  void ficarComRestos() => _mudar(() {
    final (:lancamentos, :cadastros) = _restos;
    _conhecidos.addAll([
      for (final t in lancamentos) t.codigo,
      for (final c in cadastros) c.codigo,
    ]);
    _marcarGuardados(lancamentos);
    for (final colecao in _colecoes) {
      for (final c in cadastros) {
        if (colecao.itens.containsKey(c.codigo)) {
          _marcarCadastro(colecao, c.codigo);
        }
      }
    }
  });

  // Fora do modo de exemplos, some sozinho só o que está igualzinho ao que o
  // app criou e que nada de verdade usa. O resto fica para a pergunta.
  void _tirarRestosIntactos() {
    if (demonstracao || temExemplos) return;
    if (_lista.any((t) => t.codigo.startsWith(_deExemplo)) ||
        _colecoes.any((c) => c.itens.keys.any(_ehExemplo))) {
      _tirarExemplos(_intacto);
    }
  }

  bool _intacto(Object item) {
    switch (item) {
      case Transacao():
        final f = _fixasDeExemplo
            .where((f) => raizDe(_codigoDeExemplo(f.$1)) == raizDe(item.codigo))
            .firstOrNull;
        return f != null &&
            item.descricao == f.$2 &&
            item.categoria == f.$3 &&
            item.centavos == f.$4 * 100 &&
            item.data.day == f.$5 &&
            item.devedor == null &&
            item.detalhes == null;
      case Fixa():
        return _fixasDeExemplo.any(
          (f) =>
              _codigoDeExemplo(f.$1) == item.codigo &&
              item.descricao == f.$2 &&
              item.categoria == f.$3 &&
              item.centavos == f.$4 * 100 &&
              item.dia == f.$5 &&
              item.fim == null,
        );
      case CartaoDeCredito():
        return item.nome == 'Roxinho' &&
            item.limite == 200000 &&
            (item.fechamento, item.vencimento) == (3, 10) &&
            // Compra de verdade nele: a pessoa pode ter adotado o cartão.
            !_lista.any(
              (t) =>
                  t.cartao == item.codigo &&
                  !t.exemplo &&
                  !(_ehExemplo(t.codigo) && _intacto(t)),
            ) &&
            !todasFixas.any((f) => f.cartao == item.codigo && !_intacto(f));
      case Meta():
        return item.nome == 'Viagem' &&
            (item.alvo, item.guardado) == (300000, 84000);
    }
    return false;
  }

  void _tirarExemplos(bool Function(Object) quais) {
    final saem = [
      for (final t in _lista)
        if (t.exemplo || _ehExemplo(t.codigo) && quais(t)) t,
    ];
    final cadastros = [
      for (final colecao in _colecoes)
        for (final i in colecao.itens.values)
          if (_ehExemplo(i.codigo) && quais(i)) (colecao, i),
    ];
    final codigos = {for (final t in saem) t.codigo};
    _lista.removeWhere((t) => codigos.contains(t.codigo));
    saem.forEach(_marcarApagado);
    for (final (colecao, i) in cadastros) {
      _tirar(colecao, i);
      if (i is CartaoDeCredito) _soltarCompras(i);
    }
  }

  void _marcarGuardados(Iterable<Transacao> itens) {
    for (final t in itens.where((t) => conectada && !t.exemplo)) {
      _aApagar.remove(t.codigo);
      _aGuardar[t.codigo] = ++_revisao;
    }
  }

  // -------------------------- SINCRONIZAÇÃO ---------------------------

  // Entrou numa conta: o que já estava no aparelho sobe junto.
  Future<void> conectar() async {
    _tirarExemplos(_intacto);
    for (final l in _lados) {
      if (_disseSaldo(l) && _acertosDe(l).isEmpty) _duvidas[l] = [0];
    }
    conectada = true;
    _marcarTudo();
    notifyListeners();
    await _salvar();
  }

  // Saiu da conta: os dados ficam na nuvem, e não para a próxima pessoa.
  Future<void> desconectar() async {
    conectada = false;
    _esvaziar();
    _nomeDoTrabalho = null;
    _lado = Lado.tudo;
    _copiaLocal = null;
    _avisarDefeito = false;
    _publicarIcones();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    for (final chave in ['copia', 'ilegiveis', 'avisarDefeito']) {
      await prefs.remove(chave);
    }
    await _salvar();
  }

  void _marcarTudo() {
    for (final t in _lista.where((t) => !t.exemplo && !_ehExemplo(t.codigo))) {
      _aGuardar[t.codigo] = ++_revisao;
    }
    for (final categoria in _limites.keys) {
      _limitesAEnviar[categoria] = ++_revisao;
    }
    if (_nomeDoTrabalho != null) _cadastrosAEnviar[_negocio] = ++_revisao;
    if (_nomeDaPessoa.isNotEmpty) _cadastrosAEnviar[_nome] = ++_revisao;
    if (_gastoPorMes != null) _cadastrosAEnviar[_gasto] = ++_revisao;
    for (final colecao in _colecoes) {
      for (final codigo in colecao.itens.keys.where((c) => !_ehExemplo(c))) {
        _cadastrosAEnviar['${colecao.nome}:$codigo'] = ++_revisao;
      }
    }
  }

  // Com [so], leva apenas estas mudanças (veja Envio.chaves).
  Envio prepararEnvio({Set<String>? so}) {
    final cartoesFora = {
      for (final c in cartoes)
        if (_recusado('cadastros', 'cartoes:${c.codigo}')) c.codigo,
    };
    final emDuvida = {
      for (final l in _lados.where(_emDuvida))
        for (final t in _acertosDe(l)) t.codigo,
    };
    final cartaoDe = {
      if (cartoesFora.isNotEmpty) ...{
        for (final t in _lista) t.codigo: t.cartao,
        for (final f in todasFixas) 'fixas:${f.codigo}': f.cartao,
      },
    };
    Map<String, int> parte(String fila, Map<String, int> m, int maximo) =>
        Map.fromEntries(
          m.entries
              .where(
                (e) =>
                    (so == null || so.contains('$fila:${e.key}')) &&
                    !_recusado(fila, e.key) &&
                    // Espera a resposta dela: a 3.2 somaria os dois.
                    !(fila == 'guardar' && emDuvida.contains(e.key)) &&
                    // Sem o cartão lá, a compra perderia o cartão dela.
                    !cartoesFora.contains(cartaoDe[e.key]),
              )
              .take(maximo),
        );
    final guardar = parte('guardar', _aGuardar, _lote);
    final apagar = parte('apagar', _aApagar, _lote);
    final limites = parte('limites', _limitesAEnviar, 100);
    final cadastros = parte('cadastros', {
      for (final e in _cadastrosAEnviar.entries)
        if (e.key.startsWith('cartoes:')) e.key: e.value,
      ..._cadastrosAEnviar,
    }, 150);

    // Desta coleção: o que ainda existe sobe, o que sumiu é apagado lá.
    (List<Map<String, dynamic>>, List<String>) separar(Colecao colecao) {
      final codigos = cadastros.keys
          .where((c) => c.startsWith('${colecao.nome}:'))
          .map((c) => c.substring(colecao.nome.length + 1));
      return (
        [for (final c in codigos) ?colecao.itens[c]?.paraMapa()],
        codigos.where((c) => !colecao.itens.containsKey(c)).toList(),
      );
    }

    final (criadas, tiradas) = separar(_categorias);
    return Envio(guardar, apagar, limites, cadastros, {
      'guardar': [
        for (final t in _lista)
          if (guardar.containsKey(t.codigo)) t.paraApi(),
      ],
      'apagar': apagar.keys.toList(),
      'limites': [
        for (final c in limites.keys)
          {
            'categoria': c,
            'valor': _limites[c] == null ? null : _limites[c]! / 100,
          },
      ],
      // Categoria não se apaga no servidor, porque pode ter lançamentos: sem
      // o ícone, ela só deixa de ser oferecida.
      'categorias': [
        ...criadas,
        for (final codigo in tiradas)
          {
            'tipo': codigo.split('|').first,
            'nome': codigo.substring(codigo.indexOf('|') + 1),
            'icone': null,
          },
      ],
      for (final colecao in [_cartoes, _fixas, _metas])
        if (separar(colecao) case (final guardar, final apagar))
          colecao.nome: {
            'guardar': [
              for (final m in guardar)
                colecao != _cartoes
                    ? m
                    : {
                        ...m,
                        // A API aceita 40 letras; a 3.2 trazia até 60 da
                        // planilha.
                        'nome': _ate40(m['nome'] as String),
                        'diasAntigos': m['diasAntigos'] ?? [],
                      },
            ],
            'apagar': apagar,
          },
      if (cadastros.containsKey(_negocio)) 'negocio': _nomeDoTrabalho ?? '',
      // Vazio e zero dizem "tirei"; sem o campo, nada mudou.
      if (cadastros.containsKey(_nome)) 'nome': _ate40(_nomeDaPessoa),
      if (cadastros.containsKey(_gasto))
        'gastoPorMes': (_gastoPorMes ?? 0) / 100,
    });
  }

  static String _ate40(String nome) =>
      nome.length <= 40 ? nome : nome.substring(0, 40).trim();

  bool get temParaEnviar => prepararEnvio().chaves.isNotEmpty;
  // Mudou aqui um cadastro que o outro aparelho também pode ter mudado: antes
  // de enviar, é preciso ver como ele está lá.
  // O mesmo vale para o saldo: a conta pode já ter o dela.
  bool get precisaJuntar =>
      _bases.isNotEmpty ||
      _duvidas.values.any((d) => d.length == 1) ||
      _lados.any(
        (l) =>
            !_emDuvida(l) &&
            _acertosDe(l).any((t) => _aGuardar.containsKey(t.codigo)),
      );

  bool _recusado(String fila, String chave) =>
      _recusados['$fila:$chave']?.revisao == _filaDe(fila)[chave] &&
      _filaDe(fila).containsKey(chave);
  Map<String, int> _filaDe(String nome) =>
      _filas.firstWhere((f) => f.$1 == nome).$2;

  // O servidor não aceitou esta única mudança.
  void recusar(Envio envio, String motivo) {
    final chave = envio.chaves.single;
    final fila = chave.substring(0, chave.indexOf(':'));
    _recusados[chave] = (
      revisao: {
        'guardar': envio.guardar,
        'apagar': envio.apagar,
        'limites': envio.limites,
        'cadastros': envio.cadastros,
      }[fila]!.values.single,
      motivo: motivo,
    );
    notifyListeners();
  }

  // O que está salvo só neste aparelho, com o motivo que o servidor deu.
  List<({String nome, String motivo})> get recusados => [
    for (final MapEntry(key: chave, value: r) in _recusados.entries)
      if (chave.indexOf(':') case final dois
          when _recusado(chave.substring(0, dois), chave.substring(dois + 1)))
        (nome: _nomeDe(chave), motivo: r.motivo),
  ];

  String _nomeDe(String chave) {
    final codigo = chave.substring(chave.lastIndexOf(':') + 1);
    if (chave.startsWith('limites:')) return 'Limite de $codigo';
    if (chave == 'cadastros:$_negocio') return nomeDoTrabalho;
    if (chave == 'cadastros:$_nome') return 'Seu nome';
    if (chave == 'cadastros:$_gasto') return 'Quanto gasta por mês';
    final t = _lista.where((t) => t.codigo == codigo).firstOrNull;
    if (t != null) return t.descricao;
    for (final c in _colecoes) {
      switch (c.itens[codigo]) {
        case CartaoDeCredito(:final nome) || Meta(:final nome):
          return nome;
        case Fixa(:final descricao):
          return descricao;
        case CategoriaCriada(:final nome):
          return nome;
      }
    }
    return 'Um item apagado';
  }

  // ------------------- QUANDO O SERVIDOR PERDEU ALGO -------------------

  // O que já tinha subido e não veio na resposta. Normalmente foi apagado no
  // outro aparelho.
  ({List<Transacao> lancamentos, List<(Colecao, Cadastro)> cadastros}) _faltam(
    Map<String, dynamic> dados,
  ) {
    Set<Object?> codigos(String nome) => {
      for (final m in dados[nome] as List? ?? [])
        nome == 'categorias'
            ? '${(m as Map)['tipo']}|${m['nome']}'
            : (m as Map)['codigo'],
    };
    final vieram = codigos('lancamentos');
    final raizes = {
      for (final f in todasFixas.where((f) => f.automatica)) raizDe(f.codigo),
    };
    return (
      lancamentos: [
        for (final t in _lista)
          if (!t.exemplo &&
              !_ehExemplo(t.codigo) &&
              !vieram.contains(t.codigo) &&
              !_aGuardar.containsKey(t.codigo) &&
              !_porConfirmar.contains(t.codigo) &&
              // A automática que entrou sozinha ainda não subiu.
              !raizes.contains(raizDe(t.codigo)))
            t,
      ],
      cadastros: [
        for (final c in _colecoes)
          if (codigos(c.nome) case final vieram)
            for (final i in c.itens.values)
              if (!_ehExemplo(i.codigo) &&
                  !vieram.contains(i.codigo) &&
                  !_cadastrosAEnviar.containsKey('${c.nome}:${i.codigo}'))
                (c, i),
      ],
    );
  }

  // Quantos itens esta resposta apagaria daqui, se for caso de perguntar: o
  // servidor veio vazio, é outra conta, ou some boa parte de tudo. Senão, 0.
  int sumiriam(Map<String, dynamic> dados, {required bool outraConta}) {
    final faltam = _faltam(dados);
    final somem = faltam.lancamentos.length + faltam.cadastros.length;
    final total =
        _lista.where((t) => !t.exemplo).length +
        _colecoes.fold(0, (s, c) => s + c.itens.length);
    final vazio = [
      _chaveNaApi,
      for (final c in _colecoes) c.nome,
    ].every((nome) => (dados[nome] as List? ?? []).isEmpty);
    return outraConta || vazio && somem > 1 || somem >= 10 && somem * 2 >= total
        ? somem
        : 0;
  }

  static const _chaveNaApi = 'lancamentos';

  // "Manter os daqui": o que falta lá sobe de novo.
  void reenviar(Map<String, dynamic> dados) {
    final faltam = _faltam(dados);
    _marcarGuardados(faltam.lancamentos);
    for (final (colecao, i) in faltam.cadastros) {
      _marcarCadastro(colecao, i.codigo);
    }
    final la = {
      for (final l in dados['limites'] as List? ?? []) (l as Map)['categoria'],
    };
    for (final c in _limites.keys.where((c) => !la.contains(c))) {
      _limitesAEnviar[c] = ++_revisao;
    }
  }

  // ------------------------- CÓPIA DE SEGURANÇA ------------------------

  // Tudo, menos os números de exemplo.
  Map<String, dynamic> paraCopia(DateTime agora) {
    bool meu(String codigo) => !codigo.startsWith(_deExemplo) || !temExemplos;
    return {
      'foldCopia': versaoDaCopia,
      'feitaEm': agora.toIso8601String(),
      'lancamentos': [
        for (final t in _lista)
          if (!t.exemplo && meu(t.codigo)) t.paraMapa(),
      ],
      for (final c in _colecoes)
        c.nome: [
          for (final i in c.itens.values)
            if (meu(i.codigo)) i.paraMapa(),
        ],
      'limites': _limites,
      'negocio': _nomeDoTrabalho,
      'preferencias': {
        'lado': _lado.name,
        'naoAssina': _naoAssina.toList(),
        'conhecidos': _conhecidos.toList(),
        'gastoPorMes': ?_gastoPorMes,
        'saldosDitos': _saldosDitos.toList(),
        if (_conferidos.isNotEmpty)
          'saldoConferido': _escreverDias(_conferidos),
        if (_duvidas.isNotEmpty) 'saldosEmDuvida': _escreverDuvidas(),
        if (_nomeDaPessoa.isNotEmpty) 'nomeDaPessoa': _nomeDaPessoa,
      },
      if (_ilegiveis.isNotEmpty) 'ilegiveis': _ilegiveis.toList(),
    };
  }

  // O que a cópia muda aqui. "Diferentes" estão nos dois lugares, mas não
  // iguais; "só aqui" sairia se ela trocasse tudo pela cópia.
  ({int novos, int iguais, int diferentes, int soAqui}) comparar(Copia c) {
    var (novos, iguais, diferentes) = (0, 0, 0);
    final aqui = <String, Object>{
      for (final t in _lista)
        if (!t.exemplo) t.codigo: t.paraMapa(),
      for (final colecao in _colecoes)
        for (final i in colecao.itens.values)
          if (!(temExemplos && _ehExemplo(i.codigo))) i.codigo: i.paraMapa(),
      for (final l in _limites.entries) 'limite ${l.key}': l.value,
      'negocio': ?_nomeDoTrabalho,
    };
    final la = <String, Object>{
      for (final t in c.lancamentos) t.codigo: t.paraMapa(),
      for (final i in c.cadastros) i.codigo: i.paraMapa(),
      for (final l in c.limites.entries) 'limite ${l.key}': l.value,
      'negocio': ?c.negocio,
    };
    // O id é só da tela, e a conta guarda só o dia: os dois mudam quando o
    // lançamento volta do servidor.
    String texto(Object o) => jsonEncode(
      o is Map
          ? {
              for (final MapEntry(:key, :value) in o.entries)
                if (key != 'id')
                  '$key': key == 'data' ? '$value'.split('T').first : value,
            }
          : o,
    );
    for (final MapEntry(:key, :value) in la.entries) {
      final meu = aqui[key];
      meu == null
          ? novos++
          : texto(meu) == texto(value)
          ? iguais++
          : diferentes++;
    }
    return (
      novos: novos,
      iguais: iguais,
      diferentes: diferentes,
      soAqui: aqui.keys.where((k) => !la.containsKey(k)).length,
    );
  }

  // Juntar só acrescenta: o que já está aqui fica como está. Trocar deixa o
  // app igual à cópia. Os dois devolvem como desfazer.
  VoidCallback trazerCopia(Copia c, {required bool trocar}) => desfazivel(
    () => _mudar(() {
      if (temExemplos) _tirarExemplos((_) => true);
      final hoje = relogio();
      final daCopia = trocar
          ? null
          : (Carteira._rascunho()..trazerCopia(c, trocar: true));
      final meusSaldos = {for (final l in _lados) l: _ditos(l, hoje)};
      Colecao colecaoDe(Cadastro i) => switch (i) {
        CartaoDeCredito() => _cartoes,
        Fixa() => _fixas,
        Meta() => _metas,
        _ => _categorias,
      };
      if (trocar) {
        final ficam = {
          for (final t in c.lancamentos) t.codigo,
          for (final i in c.cadastros) i.codigo,
        };
        final saem = _lista.where((t) => !ficam.contains(t.codigo)).toList();
        _lista.removeWhere((t) => !ficam.contains(t.codigo));
        saem.forEach(_marcarApagado);
        for (final colecao in _colecoes) {
          final fora = colecao.itens.values.where(
            (i) => !ficam.contains(i.codigo),
          );
          for (final i in fora.toList()) {
            _tirar(colecao, i);
          }
        }
        for (final l in _limites.keys.toList()) {
          if (!c.limites.containsKey(l)) _porLimite(l, null);
        }
        _naoAssina.clear();
        _conhecidos.clear();
        _saldosDitos.clear();
        _duvidas.clear();
        _lerDuvidas(c.preferencias['saldosEmDuvida']);
      }
      for (final i in c.cadastros) {
        final colecao = colecaoDe(i);
        if (trocar || !colecao.itens.containsKey(i.codigo)) _repor(colecao, i);
      }
      final meus = {for (final t in _lista) t.codigo};
      final entram = {
        for (final t in c.lancamentos)
          if (trocar || !meus.contains(t.codigo)) t.codigo: t,
      };
      _lista.removeWhere((t) => entram.containsKey(t.codigo));
      _lista.addAll(entram.values);
      _marcarGuardados(entram.values);
      for (final MapEntry(:key, :value) in c.limites.entries) {
        if (trocar || !_limites.containsKey(key)) _porLimite(key, value);
      }
      if (trocar ? c.negocio != _nomeDoTrabalho : _nomeDoTrabalho == null) {
        if (trocar || c.negocio != null) _porNegocio(c.negocio);
      }
      final p = c.preferencias;
      _naoAssina.addAll((p['naoAssina'] as List? ?? []).cast());
      _conhecidos.addAll((p['conhecidos'] as List? ?? []).cast());
      final gasto = switch (p['gastoPorMes']) {
        final int g when g > 0 => g,
        _ => null,
      };
      _porGasto(trocar ? gasto : _gastoPorMes ?? gasto);
      _saldosDitos.addAll((p['saldosDitos'] as List? ?? []).cast());
      if (p['nomeDaPessoa'] case final String n
          when _nomeDaPessoa.isEmpty && n.isNotEmpty) {
        _porNome(n);
      }
      if (trocar || _conferidos.isEmpty) {
        _conferidos.clear();
        if (p['saldoConferido'] case final String dias) {
          _lerDias(dias, _conferidos);
        }
      }
      if (Lado.values.asNameMap()[p['lado']] case final l? when trocar) {
        _lado = l;
      }
      if (daCopia == null) return;
      _publicarIcones(); // o rascunho publicou os da cópia
      for (final l in _lados) {
        final (meus, dela) = (meusSaldos[l]!, daCopia._ditos(l, hoje));
        if (meus.isNotEmpty) {
          _decidir(l, [...meus, ...dela], hoje);
        } else if (daCopia._duvidas[l] case final d?) {
          _duvidas[l] = d;
        }
      }
    }),
  );

  // Feita sozinha, antes de uma mudança grande. Só a última fica.
  String? get copiaLocal => _copiaLocal;
  Future<void> guardarCopiaLocal() async {
    _copiaLocal = jsonEncode(paraCopia(relogio()));
    await (await SharedPreferences.getInstance()).setString(
      'copia',
      _copiaLocal!,
    );
    notifyListeners();
  }

  List<String> get ilegiveis => List.unmodifiable(_ilegiveis);
  bool get avisarDefeito => _avisarDefeito;
  Future<void> viuDefeito() async {
    _avisarDefeito = false;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool(
      'avisarDefeito',
      false,
    );
  }

  // A API respondeu com tudo o que a conta tem. O que mudou aqui depois do
  // envio continua valendo e vai no próximo.
  void receber(Envio envio, Map<String, dynamic> dados) {
    List<Map<String, dynamic>> parte(String nome) =>
        (dados[nome] as List? ?? []).cast();
    final limites = {
      for (final l in parte('limites'))
        l['categoria'] as String: emCentavos(l['valor'] as num),
    };
    _aGuardar.removeWhere((c, revisao) => envio.guardar[c] == revisao);
    _aApagar.removeWhere((c, revisao) => envio.apagar[c] == revisao);
    _limitesAEnviar.removeWhere((c, revisao) => envio.limites[c] == revisao);

    final hoje = relogio();
    final eram = [..._lista];
    final saldos = {for (final l in _lados) l: _valores(l, hoje)};
    final emDuvida = _lados.where(_emDuvida).toSet();
    final locais = {for (final t in _lista) t.codigo: t};
    final vieram = {for (final mapa in parte('lancamentos')) mapa['codigo']};
    // Ela mudou ou apagou a conta fixa aqui: o que já tinha entrado fica.
    final mexidas = {
      for (final c in [..._cadastrosAEnviar.keys, ...envio.cadastros.keys])
        if (c.startsWith('fixas:')) raizDe(c.substring(6)),
    };
    _marcarGuardados(
      _lista.where(
        (t) =>
            _porConfirmar.contains(t.codigo) &&
            !vieram.contains(t.codigo) &&
            mexidas.contains(raizDe(t.codigo)),
      ),
    );
    _porConfirmar.clear();
    final nova = [
      ...lerItens(
        [
          for (final mapa in parte('lancamentos'))
            if (!_aGuardar.containsKey(mapa['codigo']) &&
                !_aApagar.containsKey(mapa['codigo']))
              mapa,
        ],
        (mapa) => Transacao.daApi(mapa, local: locais[mapa['codigo']]),
        (item) => _separar(_chave, item),
      ),
      ..._lista.where(
        (t) =>
            t.exemplo ||
            _aGuardar.containsKey(t.codigo) ||
            // Sobrou dos exemplos e a pessoa ainda não disse de quem é.
            _ehExemplo(t.codigo) && !vieram.contains(t.codigo),
      ),
    ];
    _lista
      ..clear()
      ..addAll(nova);

    final meus = {
      for (final c in _limitesAEnviar.keys)
        if (_limites[c] != null) c: _limites[c]!,
    };
    _limites
      ..clear()
      ..addAll({
        for (final e in limites.entries)
          if (!_limitesAEnviar.containsKey(e.key)) e.key: e.value,
        ...meus,
      });

    _cadastrosAEnviar.removeWhere((c, r) => envio.cadastros[c] == r);
    _bases.removeWhere((c, _) => !_cadastrosAEnviar.containsKey(c));
    for (final colecao in _colecoes) {
      final mapas = parte(colecao.nome);
      for (final m in colecao == _cartoes ? mapas : const <Map>[]) {
        // A API que ainda não conhece os dias antigos não os devolve.
        final meu = _cartoes.itens[m['codigo']];
        if (meu != null && !m.containsKey('diasAntigos')) {
          m['diasAntigos'] = meu.paraMapa()['diasAntigos'];
        }
      }
      colecao.receber(
        mapas,
        // Exemplo só existe neste aparelho, então também fica.
        espera: (c) =>
            _ehExemplo(c) && colecao.itens.containsKey(c) ||
            _cadastrosAEnviar.containsKey('${colecao.nome}:$c'),
        comDefeito: (item) => _separar(colecao.nome, item),
      );
      for (final deles in mapas) {
        _juntar(colecao, deles);
      }
    }
    _receberNegocio(dados);
    _receberPreferencias(dados);
    _publicarIcones();
    _tirarRestosIntactos();
    lancarAutomaticas(hoje, confirmado: true);
    for (final l in _lados) {
      if (emDuvida.contains(l) && _manterDuvida(l, eram, dados, hoje)) continue;
      _conferirSaldoRecebido(l, saldos[l]!, eram, [
        for (final t in _lista)
          if (vieram.contains(t.codigo)) t,
      ], hoje);
    }

    _ordenar();
    notifyListeners();
    _salvar();
  }

  // Já havia dúvida, e um dos saldos está só aqui, sem subir. Enquanto ela não
  // responder neste aparelho, ele nunca passa por cima do que está na conta.
  bool _manterDuvida(
    Lado l,
    List<Transacao> eram,
    Map<String, dynamic> dados,
    DateTime hoje,
  ) {
    final acertos = _acertosDe(l, eram);
    if (!acertos.any((t) => _aGuardar.containsKey(t.codigo))) return false;
    final subidos = {
      for (final t in acertos)
        if (!_aGuardar.containsKey(t.codigo)) t.comSinal,
    };
    final daqui = {...(_duvidas[l] ?? acertos.map((t) => t.comSinal))}
      ..removeAll(subidos);
    final daConta = {
      for (final m in (dados['lancamentos'] as List).cast<Map>())
        if (m['descricao'] == nomeDoAcerto &&
            (m['trabalho'] == true) == (l == Lado.trabalho) &&
            !_aApagar.containsKey(m['codigo']))
          emCentavos(m['valor'] as num) * (m['tipo'] == 'RECEITA' ? 1 : -1),
    };
    // Apagado lá: na conta, o saldo já bate sem acerto nenhum.
    final apagado = daConta.isEmpty && subidos.isNotEmpty ? 0 : null;
    final resto = _semAcerto(l, hoje);
    _decidir(l, [
      for (final v in {...daqui, ...daConta, ?apagado}) resto + v,
    ], hoje);
    return true;
  }

  // Chegou da conta um "Saldo inicial" que não estava aqui?
  void _conferirSaldoRecebido(
    Lado l,
    List<int> daqui, // os saldos que davam aqui antes desta resposta
    List<Transacao> eram,
    List<Transacao> vieram,
    DateTime hoje,
  ) {
    Set<String> codigos(Iterable<Transacao> lista) => {
      for (final t in _acertosDe(l, lista)) t.codigo,
    };
    final (antes, agora) = (codigos(eram), codigos(_lista));
    final novos = agora.difference(antes);
    // Dito antes de entrar na conta, que ainda não o conhece.
    final sohAqui =
        antes.isEmpty && daqui.isNotEmpty ||
        antes.length == 1 &&
            // Fora da fila, já esteve lá: foi apagado noutro aparelho.
            _aGuardar.containsKey(antes.single) &&
            codigos(vieram).intersection(antes).isEmpty;
    if (daqui.isNotEmpty &&
        novos.isNotEmpty &&
        (antes.isEmpty || agora.length > 1)) {
      // O outro saldo é o de quem o mandou: a conta inteira, ou só o que
      // acabou de chegar, quando o daqui já estava lá.
      final eramDaqui = {for (final t in eram) t.codigo};
      final deles = sohAqui
          ? vieram
          : vieram.where((t) => !eramDaqui.contains(t.codigo));
      return _decidir(l, [...daqui, ..._valores(l, hoje, deles)], hoje);
    }
    if (sohAqui && daqui.length == 1 && agora.isNotEmpty ||
        antes.isEmpty && daqui.isNotEmpty) {
      // A conta tinha história, mas não saldo: vale o que ela disse aqui.
      if (_valores(l, hoje).firstOrNull != daqui.single) {
        _porSaldo(daqui.single, hoje, l);
      }
      if (_duvidas[l]?.length == 1) _duvidas.remove(l);
      return;
    }
    // Já respondeu noutro aparelho.
    if (antes.length > 1 && agora.length < 2) _duvidas.remove(l);
    // Mudou lá o saldo que estava em dúvida aqui: a pergunta mostra o novo.
    if (_duvidas[l] case final d?) {
      final eraDe = {for (final t in _acertosDe(l, eram)) t.codigo: t.comSinal};
      for (final t in _acertosDe(l)) {
        final era = eraDe[t.codigo] ?? t.comSinal;
        if (era == t.comSinal) continue;
        _duvidas[l] = {
          for (final v in d)
            if (v != era) v,
          t.comSinal,
        }.toList();
      }
    }
  }

  // O mesmo cadastro mudou aqui e no outro aparelho: cada campo fica com quem
  // mexeu nele, e os meses pagos dos dois se somam. A API troca o cadastro
  // inteiro, por isso quem junta é o aparelho.
  void _juntar<T extends Cadastro>(
    Colecao<T> colecao,
    Map<String, dynamic> deles,
  ) {
    final chave = '${colecao.nome}:${deles['codigo']}';
    final base = _bases[chave];
    final meu = colecao.itens[deles['codigo']]?.paraMapa();
    if (base == null || meu == null) return;
    bool igual(Object? a, Object? b) =>
        a == b || jsonEncode(a) == jsonEncode(b);
    Object? juntos(String campo) {
      final (era, aqui, la) = (base[campo], meu[campo], deles[campo]);
      if (!deles.containsKey(campo) || igual(la, era)) return aqui;
      if (igual(aqui, era)) return la;
      if (campo != 'faturasPagas' && campo != 'pulados') return aqui;
      final (antes, meus) = (era as List? ?? [], aqui as List);
      return {
        ...(la as List).where((m) => meus.contains(m) || !antes.contains(m)),
        ...meus.where((m) => !antes.contains(m)),
      }.toList();
    }

    colecao.itens[deles['codigo'] as String] = colecao.ler({
      ...deles,
      for (final campo in meu.keys) campo: juntos(campo),
    });
    _bases[chave] = deles;
  }

  // Null: o servidor ainda não sabe o nome (ou é uma API antiga, que nem manda
  // o campo). Vazio: ela juntou tudo de novo em outro aparelho.
  void _receberNegocio(Map<String, dynamic> dados) {
    if (!dados.containsKey('negocio') ||
        _cadastrosAEnviar.containsKey(_negocio)) {
      return;
    }
    switch (dados['negocio'] as String?) {
      case null:
        if (_nomeDoTrabalho != null) _cadastrosAEnviar[_negocio] = ++_revisao;
      case '':
        _nomeDoTrabalho = null;
      case final nome:
        if (_nomeDoTrabalho == null) _lado = Lado.pessoal;
        _nomeDoTrabalho = nome;
    }
  }

  // O mesmo vale para o nome dela e o gasto por mês.
  void _receberPreferencias(Map<String, dynamic> dados) {
    bool vale(String campo, String fila) =>
        dados.containsKey(campo) && !_cadastrosAEnviar.containsKey(fila);
    if (vale('nome', _nome)) {
      if (dados['nome'] case final String nome) {
        _nomeDaPessoa = nome;
      } else if (_nomeDaPessoa.isNotEmpty) {
        _cadastrosAEnviar[_nome] = ++_revisao;
      }
    }
    if (vale('gastoPorMes', _gasto)) {
      if (dados['gastoPorMes'] case final num reais) {
        _gastoPorMes = reais == 0 ? null : emCentavos(reais);
      } else if (_gastoPorMes != null) {
        _cadastrosAEnviar[_gasto] = ++_revisao;
      }
    }
  }

  // Número do código, nome, categoria, reais e dia.
  static const _fixasDeExemplo = [
    (2, 'Salário', 'Salário', 1850, 5),
    (3, 'Conta de luz', 'Moradia', 132, 6),
    (4, 'Internet', 'Moradia', 99, 10),
    (5, 'Streaming', 'Lazer', 28, 12),
  ];

  // Seis meses de lançamentos FICTÍCIOS, para ver o app cheio.
  void adicionarExemplos(DateTime hoje) => _mudar(() {
    final mesAtual = mesDe(hoje);
    final inicio = somarMeses(mesAtual, -5);
    final cartao = CartaoDeCredito(
      codigo: _codigoDeExemplo(1),
      nome: 'Roxinho',
      banco: 'nubank',
      bandeira: 'mastercard',
      fechamento: 3,
      vencimento: 10,
      limite: 200000,
      pagas: {for (var m = -5; m <= 0; m++) somarMeses(mesAtual, m)},
    );
    Fixa fixa((int, String, String, int, int) dados) {
      final (n, nome, categoria, reais, dia) = dados;
      return Fixa(
        codigo: _codigoDeExemplo(n),
        descricao: nome,
        categoria: categoria,
        centavos: reais * 100,
        dia: dia,
        ehEntrada: categoria == 'Salário',
        inicio: inicio,
        cartao: n == 5 ? cartao.codigo : null,
        automatica: n == 5,
      );
    }

    final fixasDeExemplo = {for (final f in _fixasDeExemplo) f.$2: fixa(f)};
    final meta = Meta(
      codigo: _codigoDeExemplo(6),
      nome: 'Viagem',
      alvo: 300000,
      guardado: 84000,
      prazo: somarMeses(mesAtual, 7),
    );
    _cartoes.itens[cartao.codigo] = cartao;
    _metas.itens[meta.codigo] = meta;
    for (final f in fixasDeExemplo.values) {
      _fixas.itens[f.codigo] = f;
    }

    const modelo = [
      // dia, descrição, categoria, reais, entrada?
      (1, 'Ônibus', 'Transporte', 88, false),
      (2, 'Mercado', 'Alimentação', 164, false),
      (4, 'Farmácia', 'Saúde', 47, false),
      (5, 'Salário', 'Salário', 1850, true),
      (6, 'Conta de luz', 'Moradia', 132, false),
      (8, 'Cinema', 'Lazer', 56, false),
      (10, 'Internet', 'Moradia', 99, false),
      (12, 'Streaming', 'Lazer', 28, false),
      (11, 'Livro de Java', 'Estudos', 74, false),
      (13, 'Almoço', 'Alimentação', 38, false),
      (15, 'Logo para um amigo', 'Freela', 320, true),
      (16, 'Mercado', 'Alimentação', 142, false),
      (18, 'Uber', 'Transporte', 27, false),
      (20, 'Show', 'Lazer', 110, false),
      (22, 'Padaria', 'Alimentação', 23, false),
      (24, 'Curso online', 'Estudos', 60, false),
      (25, 'Presente de Natal', 'Outros', 85, false),
      (27, 'Pizza', 'Alimentação', 64, false),
    ];
    const noCartao = {'Streaming', 'Cinema', 'Uber', 'Livro de Java', 'Show'};
    // Cada mês gasta um pouco diferente, senão o gráfico fica repetido.
    const ritmo = [94, 108, 82, 117, 90, 103];
    for (var m = 0; m < 6; m++) {
      final mes = somarMeses(mesDe(hoje), -m);
      for (final (dia, descricao, categoria, reais, entrada) in modelo) {
        if (m == 0 && dia > hoje.day) continue; // nada no futuro
        if (categoria == 'Outros' && mes.month != 12) continue;
        _lista.add(
          Transacao(
            codigo: fixasDeExemplo[descricao]?.codigoEm(mes),
            descricao: descricao,
            centavos: descricao == 'Streaming'
                ? (m < 2 ? 2800 : 2490) // assinatura que subiu de preço
                : entrada
                ? reais * 100
                : reais * ritmo[(m + dia) % 6],
            ehEntrada: entrada,
            categoria: categoria,
            data: DateTime(mes.year, mes.month, dia, 9),
            exemplo: true,
            cartao: noCartao.contains(descricao) ? cartao.codigo : null,
            devedor: descricao == 'Cinema' && m < 2 ? 'Ana' : null,
            detalhes: descricao == 'Conta de luz'
                ? Detalhes(
                    consumo: [13100, 14600, 11600, 15200, 12500, 14100][m],
                  )
                : null,
          ),
        );
      }
    }
  });

  void _mudar(VoidCallback mudanca) {
    mudanca();
    _ordenar();
    notifyListeners();
    _salvar();
    if (conectada) aoMudar?.call();
  }

  // Mais novo primeiro; no mesmo instante, o último criado.
  void _ordenar() => _lista.sort(_maisNovoPrimeiro);
  static int _maisNovoPrimeiro(Transacao a, Transacao b) {
    final porData = b.data.compareTo(a.data);
    return porData != 0 ? porData : b.id.compareTo(a.id);
  }

  int _vezesQueSalvou = 0;
  Future<void> _salvando = Future.value();
  Future<void> _salvar() {
    _vezesQueSalvou++;
    return _salvando = _escrever();
  }

  Future<void> _escrever() async {
    if (demonstracao) return;
    final bases = jsonEncode(_bases);
    final fila = jsonEncode({
      for (final (nome, mapa) in _filas) nome: mapa.keys.toList(),
    });
    final limites = jsonEncode(_limites);
    final naoAssina = _naoAssina.toList();
    final conhecidos = _conhecidos.toList();
    final (nome, lado) = (_nomeDoTrabalho, _lado.name);
    final gasto = _gastoPorMes;
    final saldosDitos = _saldosDitos.toList();
    final comoSeChama = _nomeDaPessoa;
    final conferidos = _escreverDias(_conferidos);
    final adiados = _escreverDias(_adiados);
    final duvidas = _escreverDuvidas();
    final porConfirmar = _porConfirmar.toList();
    final cadastros = {
      for (final colecao in _colecoes)
        colecao.nome: jsonEncode([
          for (final item in colecao.itens.values) item.paraMapa(),
        ]),
    };
    final texto = jsonEncode(_lista.map((t) => t.paraMapa()).toList());
    final prefs = await SharedPreferences.getInstance();
    // A fila vai primeiro: se o app fechar no meio, sobra algo para reenviar,
    // em vez de um lançamento novo que ninguém sabe que falta subir.
    await prefs.setString('pendencias', fila);
    await prefs.setString('bases', bases);
    await _guardarIlegiveis(prefs);
    await prefs.setString('limites', limites);
    await prefs.setStringList('naoAssina', naoAssina);
    await prefs.setStringList('conhecidos', conhecidos);
    await prefs.setStringList('saldosDitos', saldosDitos);
    await prefs.setString('saldoConferido', conferidos);
    await prefs.setString('saldoAdiado', adiados);
    await prefs.setString('saldosEmDuvida', duvidas);
    await prefs.setStringList('porConfirmar', porConfirmar);
    await prefs.setString('nomeDaPessoa', comoSeChama);
    await prefs.setString('lado', lado);
    gasto == null
        ? await prefs.remove('gastoPorMes')
        : await prefs.setInt('gastoPorMes', gasto);
    nome == null
        ? await prefs.remove('nomeDoTrabalho')
        : await prefs.setString('nomeDoTrabalho', nome);
    for (final MapEntry(key: nome, value: lista) in cadastros.entries) {
      await prefs.setString(nome, lista);
    }
    await prefs.setString(_chave, texto);
  }
}

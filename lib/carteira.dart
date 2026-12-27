// =====================================================================
// carteira.dart: guarda tudo o que é da pessoa e salva no aparelho.
// É um ChangeNotifier: quando algo muda, ele avisa e as telas que estão
// "ouvindo" se redesenham.
//
// Com uma conta conectada, ela também anota o que ainda não foi enviado. Quem
// envia é a Conta (conta.dart); o aparelho nunca espera a internet.
// =====================================================================

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'extrato.dart' show codigoDe, simplificar;
import 'planejamento.dart';
import 'plano.dart';
import 'simulador.dart';
import 'transacao.dart';

// O que mudou desde a última sincronização, com a revisão de cada mudança.
class Envio {
  final Map<String, int> guardar, apagar, limites, cadastros;
  final Map<String, dynamic> corpo; // o que vai para a API
  Envio(this.guardar, this.apagar, this.limites, this.cadastros, this.corpo);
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
    Iterable<Map<String, dynamic>> mapas, {
    required bool Function(String codigo) espera,
  }) {
    final novos = mapas.map(ler).where((i) => !espera(i.codigo)).toList();
    itens
      ..removeWhere((codigo, _) => !espera(codigo))
      ..addEntries(novos.map((i) => MapEntry(i.codigo, i)));
  }
}

class Carteira extends ChangeNotifier {
  // A do tutorial: números de mentira que nunca são salvos nem enviados.
  final bool demonstracao;
  Carteira() : demonstracao = false;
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
  bool conectada = false;
  VoidCallback? aoMudar; // a Conta escuta aqui para sincronizar

  bool pronta = false; // já terminou de ler o aparelho?
  bool novata = false; // primeira vez que a pessoa abre o app

  // O que as telas mostram: só o lado escolhido. `todas` é o que está guardado.
  List<Transacao> get lista => verDe(_lista, lado);
  List<Transacao> get todas => List.unmodifiable(_lista);
  Set<String> get conhecidos => Set.unmodifiable(_conhecidos);

  bool get temTrabalho =>
      _nomeDoTrabalho != null ||
      _lista.any((t) => t.trabalho) ||
      todasFixas.any((f) => f.trabalho);
  String get nomeDoTrabalho => _nomeDoTrabalho ?? 'Consultório';
  Lado get lado => temTrabalho ? _lado : Lado.tudo;
  // Limites e metas são da pessoa, e não do negócio.
  Lado get _daPessoa => temTrabalho ? Lado.pessoal : Lado.tudo;
  List<Transacao> get listaDaPessoa => verDe(_lista, _daPessoa);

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
  Simulador simulador(DateTime hoje) =>
      Simulador(panorama(hoje, _daPessoa), metas);

  Panorama panorama(DateTime hoje, [Lado? de]) => Panorama(
    lista: verDe(_lista, de ?? lado),
    fixas: verFixasDe(todasFixas, de ?? lado),
    cartoes: cartoes,
    hoje: hoje,
    inteiro: temTrabalho ? tudo(hoje) : null,
  );

  // Tudo o que está guardado, sem separar: é com isto que se confere o extrato.
  Panorama tudo(DateTime hoje) =>
      Panorama(lista: _lista, fixas: todasFixas, cartoes: cartoes, hoje: hoje);

  Future<void> carregar() async {
    final prefs = await SharedPreferences.getInstance();
    final texto = prefs.getString(_chave);
    if (texto != null) {
      try {
        final mapas = (jsonDecode(texto) as List).cast<Map<String, dynamic>>();
        _lista.addAll(mapas.map(Transacao.deMapa).toList());
        // Lançamentos de versões antigas acabaram de ganhar um código.
        if (mapas.any((m) => m['codigo'] == null)) await _salvar();
      } catch (_) {
        // Dados ilegíveis: guarda uma cópia antes que o próximo salvar
        // escreva por cima, e o app abre vazio em vez de travar.
        await prefs.setString('${_chave}_ilegivel', texto);
      }
    }
    conectada = prefs.containsKey('conta');
    _lerOResto(prefs);
    // Com conta, espera a sincronização: outro aparelho pode já ter lançado.
    if (!conectada) lancarAutomaticas(DateTime.now());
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

  void _lerOResto(SharedPreferences prefs) {
    for (final colecao in _colecoes) {
      final texto = prefs.getString(colecao.nome);
      if (texto == null) continue;
      try {
        colecao.receber(
          (jsonDecode(texto) as List).cast(),
          espera: (_) => false,
        );
      } catch (_) {
        prefs.setString('${colecao.nome}_ilegivel', texto);
      }
    }
    _publicarIcones();
    _naoAssina.addAll(prefs.getStringList('naoAssina') ?? []);
    _conhecidos.addAll(prefs.getStringList('conhecidos') ?? []);
    _nomeDoTrabalho = prefs.getString('nomeDoTrabalho');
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
    } catch (_) {
      // Fila ilegível: reenvia tudo. O código único impede duplicar.
      _marcarTudo();
    }
  }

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
    _lista.removeWhere((x) => codigos.contains(x.codigo));
    _lista.addAll(novos);
    _marcarGuardados(novos);
  });

  void apagarTodos(Iterable<Transacao> velhos) => _mudar(() {
    final codigos = velhos.map((t) => t.codigo).toSet();
    _lista.removeWhere((x) => codigos.contains(x.codigo));
    _pularMeses(codigos, pular: true);
    for (final t in velhos.where((t) => conectada && !t.exemplo)) {
      _aGuardar.remove(t.codigo);
      _aApagar[t.codigo] = ++_revisao;
    }
  });

  // O app só conhece o que foi lançado. Para bater com o banco, a diferença
  // vira um "Saldo inicial" antes do primeiro mês, sem mexer em nenhum outro.
  // Com tudo junto na tela, a diferença fica do lado da pessoa.
  void acertarSaldo(int certo, DateTime hoje, Lado de) {
    final doTrabalho = de == Lado.trabalho;
    final feito = _lista
        .where((t) => t.descricao == nomeDoAcerto && t.trabalho == doTrabalho)
        .firstOrNull;
    final valor =
        certo -
        panorama(hoje, de).saldoHoje +
        (feito == null ? 0 : feito.comSinal);
    if (valor == 0) return feito == null ? null : apagarTodos([feito]);
    final primeiro = _lista
        .map((t) => mesDe(t.data))
        .fold(mesDe(hoje), (a, b) => b.isBefore(a) ? b : a);
    guardarTodos([
      Transacao(
        id: feito?.id,
        codigo: feito?.codigo,
        descricao: nomeDoAcerto,
        centavos: valor.abs(),
        ehEntrada: valor > 0,
        categoria: 'Outros',
        trabalho: doTrabalho,
        data: feito?.data ?? DateTime(primeiro.year, primeiro.month, 0, 12),
      ),
    ]);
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
      final hoje = mesDe(DateTime.now());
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
    lancarAutomaticas(DateTime.now());
  });
  void guardarMeta(Meta m) => _mudar(() => _por(_metas, m));
  void criarCategoria(CategoriaCriada c) => _mudar(() => _por(_categorias, c));

  void marcarFatura(Fatura f, {required bool paga}) => guardarCartao(
    f.cartao.comPagas(
      paga ? {...f.cartao.pagas, f.mes} : ({...f.cartao.pagas}..remove(f.mes)),
    ),
  );

  // "Este mês não teve": a conta fixa volta só no próximo.
  void pularFixa(Fixa f, DateTime mes) =>
      _mudar(() => _por(_fixas, f.real.comPulados({...f.pulados, mes})));

  // O que já foi lançado continua: some só o cadastro.
  void apagarFixa(Fixa f) => _mudar(() => _tirar(_fixas, f));
  void apagarMeta(Meta m) => _mudar(() => _tirar(_metas, m));
  void apagarCategoria(CategoriaCriada c) =>
      _mudar(() => _tirar(_categorias, c));

  // Sem o cartão, as compras dele passam a ter saído da conta.
  void apagarCartao(CartaoDeCredito c) => _mudar(() {
    _tirar(_cartoes, c);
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
  });

  void _por<T extends Cadastro>(Colecao<T> colecao, T item) {
    colecao.itens[item.codigo] = item;
    _marcarCadastro(colecao, item.codigo);
  }

  void _tirar(Colecao colecao, Cadastro item) {
    colecao.itens.remove(item.codigo);
    _marcarCadastro(colecao, item.codigo);
  }

  // Traz a planilha inteira e devolve como desfazer.
  VoidCallback aplicarPlano(Plano plano, DateTime hoje) {
    // O cartão que ela já cadastrou continua sendo o mesmo, com o que ela
    // ajustou; da planilha vem só o que faltava.
    final meus = <String, CartaoDeCredito>{};
    final antes = <CartaoDeCredito>[], criados = <CartaoDeCredito>[];
    for (final c in plano.cartoes) {
      final meu = cartoes
          .where(
            (x) =>
                x.codigo == c.codigo ||
                x.banco != null && x.banco == c.banco ||
                simplificar(x.nome) == simplificar(c.nome),
          )
          .firstOrNull;
      meu == null ? criados.add(c) : antes.add(meu);
      meus[c.codigo] = meu == null
          ? c
          : CartaoDeCredito.deMapa({
              ...meu.paraMapa(),
              'limite': (meu.limite ?? c.limite ?? 0) == 0
                  ? null
                  : (meu.limite ?? c.limite)! / 100,
            }).comPagas({...meu.pagas, ...c.pagas});
    }

    final novos = [
      for (final t in plano.lancamentos)
        t.cartao == null ? t : t.com({'cartao': meus[t.cartao]?.codigo}),
    ];
    final codigos = {for (final t in novos) t.codigo};
    final tirados = _lista
        .where((t) => plano.trouxe(t) || codigos.contains(t.codigo))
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
          codigo: codigoDe('fatura|${meu.codigo}|${diaIso(mes)}'),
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
    });
    apagarTodos(tirados);
    guardarTodos(novos);
    return () {
      apagarTodos(novos);
      _mudar(() {
        criados.forEach(_tirarCartao);
        for (final c in antes) {
          _por(_cartoes, c);
        }
      });
      guardarTodos(tirados);
    };
  }

  void _tirarCartao(CartaoDeCredito c) => _tirar(_cartoes, c);

  void _marcarCadastro(Colecao colecao, String codigo) {
    if (conectada) _cadastrosAEnviar['${colecao.nome}:$codigo'] = ++_revisao;
    _publicarIcones();
  }

  Future<void> apresentar() async {
    novata = false;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool('apresentado', true);
  }

  // O tutorial acabou: as telas voltam a mostrar os dados de verdade.
  void reassumir() {
    _publicarIcones();
    notifyListeners();
  }

  void _publicarIcones() =>
      iconesCriados = {for (final c in categoriasCriadas) c.nome: c.icone};

  // Contas automáticas (e as do cartão) entram sozinhas quando chega o dia.
  void lancarAutomaticas(DateTime hoje) {
    final automaticas = todasFixas.where((f) => f.automatica).toList();
    final prontas = Panorama(
      lista: _lista,
      fixas: automaticas,
      cartoes: const [],
      hoje: hoje,
    ).previstos(mesDe(hoje)).where((t) => !t.data.isAfter(hoje)).toList();
    if (prontas.isEmpty) return;
    _lista.addAll(prontas);
    _marcarGuardados(prontas);
    _ordenar();
    _salvar();
  }

  // Limite de gasto por mês; null tira o limite.
  void definirLimite(String categoria, int? centavos) => _mudar(() {
    centavos == null
        ? _limites.remove(categoria)
        : _limites[categoria] = centavos;
    if (conectada) _limitesAEnviar[categoria] = ++_revisao;
  });

  void ignorarAssinatura(String chave) => _mudar(() => _naoAssina.add(chave));
  void devolverAssinatura(String chave) =>
      _mudar(() => _naoAssina.remove(chave));

  // "Fui eu": este alarme não volta.
  void conhecer(String codigo) => _mudar(() => _conhecidos.add(codigo));

  void separarTrabalho(String nome) => _mudar(() {
    if (_nomeDoTrabalho == null) _lado = Lado.pessoal;
    _nomeDoTrabalho = nome;
  });
  // Só dá para juntar de novo enquanto nada foi marcado como do negócio.
  bool get podeJuntar =>
      !_lista.any((t) => t.trabalho) && !todasFixas.any((f) => f.trabalho);
  void juntarTrabalho() => _mudar(() => _nomeDoTrabalho = null);
  void verLado(Lado l) => _mudar(() => _lado = l);

  // Pagou a conta do ano: o gasto entra e ela recomeça para o ano que vem.
  Transacao pagarAnual(Meta m, int centavos, String categoria, DateTime hoje) {
    final gasto = m.pagar(centavos, categoria, hoje);
    guardarTodos([gasto]);
    guardarMeta(m.proximoAno(centavos));
    return gasto;
  }

  void limparExemplos() => _mudar(() {
    _lista.removeWhere((t) => t.exemplo);
    for (final colecao in _colecoes) {
      colecao.itens.removeWhere((codigo, _) => _ehExemplo(codigo));
    }
  });

  // Os cadastros de exemplo se reconhecem pelo começo do código.
  static const _deExemplo = 'f01d0000-0000-4000-8000-';
  static String _codigoDeExemplo(int n) => '$_deExemplo${n}00000000000';
  bool _ehExemplo(String codigo) => codigo.startsWith(_deExemplo);

  void _marcarGuardados(Iterable<Transacao> itens) {
    for (final t in itens.where((t) => conectada && !t.exemplo)) {
      _aApagar.remove(t.codigo);
      _aGuardar[t.codigo] = ++_revisao;
    }
  }

  // -------------------------- SINCRONIZAÇÃO ---------------------------

  // Entrou numa conta: o que já estava no aparelho sobe junto.
  Future<void> conectar() async {
    conectada = true;
    _lista.removeWhere((t) => t.exemplo);
    _marcarTudo();
    notifyListeners();
    await _salvar();
  }

  // Saiu da conta: os dados ficam na nuvem, e não para a próxima pessoa.
  Future<void> desconectar() async {
    conectada = false;
    _lista.clear();
    _limites.clear();
    _naoAssina.clear();
    _conhecidos.clear();
    _nomeDoTrabalho = null;
    _lado = Lado.tudo;
    for (final colecao in _colecoes) {
      colecao.itens.clear();
    }
    _publicarIcones();
    for (final (_, mapa) in _filas) {
      mapa.clear();
    }
    notifyListeners();
    await _salvar();
  }

  void _marcarTudo() {
    for (final t in _lista.where((t) => !t.exemplo)) {
      _aGuardar[t.codigo] = ++_revisao;
    }
    for (final categoria in _limites.keys) {
      _limitesAEnviar[categoria] = ++_revisao;
    }
    for (final colecao in _colecoes) {
      for (final codigo in colecao.itens.keys.where((c) => !_ehExemplo(c))) {
        _cadastrosAEnviar['${colecao.nome}:$codigo'] = ++_revisao;
      }
    }
  }

  Envio prepararEnvio() {
    Map<String, int> parte(Map<String, int> m) =>
        Map.fromEntries(m.entries.take(_lote));
    final guardar = parte(_aGuardar);
    final apagar = parte(_aApagar);
    final limites = Map.of(_limitesAEnviar);
    final cadastros = Map.fromEntries(_cadastrosAEnviar.entries.take(150));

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
          colecao.nome: {'guardar': guardar, 'apagar': apagar},
    });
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

    final locais = {for (final t in _lista) t.codigo: t};
    final nova = [
      for (final mapa in parte('lancamentos'))
        if (!_aGuardar.containsKey(mapa['codigo']) &&
            !_aApagar.containsKey(mapa['codigo']))
          Transacao.daApi(mapa, local: locais[mapa['codigo']]),
      ..._lista.where((t) => t.exemplo || _aGuardar.containsKey(t.codigo)),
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
    for (final colecao in _colecoes) {
      colecao.receber(
        parte(colecao.nome),
        // Exemplo só existe neste aparelho, então também fica.
        espera: (c) =>
            _ehExemplo(c) ||
            _cadastrosAEnviar.containsKey('${colecao.nome}:$c'),
      );
    }
    _publicarIcones();
    lancarAutomaticas(DateTime.now());

    _ordenar();
    notifyListeners();
    _salvar();
  }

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
    Fixa fixa(int n, String nome, String categoria, int reais, int dia) => Fixa(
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
    final fixasDeExemplo = {
      'Salário': fixa(2, 'Salário', 'Salário', 1850, 5),
      'Conta de luz': fixa(3, 'Conta de luz', 'Moradia', 132, 6),
      'Internet': fixa(4, 'Internet', 'Moradia', 99, 10),
      'Streaming': fixa(5, 'Streaming', 'Lazer', 28, 12),
    };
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
  void _ordenar() => _lista.sort((a, b) {
    final porData = b.data.compareTo(a.data);
    return porData != 0 ? porData : b.id.compareTo(a.id);
  });

  Future<void> _salvar() async {
    if (demonstracao) return;
    final fila = jsonEncode({
      for (final (nome, mapa) in _filas) nome: mapa.keys.toList(),
    });
    final limites = jsonEncode(_limites);
    final naoAssina = _naoAssina.toList();
    final conhecidos = _conhecidos.toList();
    final (nome, lado) = (_nomeDoTrabalho, _lado.name);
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
    await prefs.setString('limites', limites);
    await prefs.setStringList('naoAssina', naoAssina);
    await prefs.setStringList('conhecidos', conhecidos);
    await prefs.setString('lado', lado);
    nome == null
        ? await prefs.remove('nomeDoTrabalho')
        : await prefs.setString('nomeDoTrabalho', nome);
    for (final MapEntry(key: nome, value: lista) in cadastros.entries) {
      await prefs.setString(nome, lista);
    }
    await prefs.setString(_chave, texto);
  }
}

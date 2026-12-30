// =====================================================================
// casca.dart: segura as cinco telas (Início, Cartões, Contas, Análise e Metas), a
// barra de baixo, as folhas que sobem e os avisos.
// =====================================================================

import 'dart:async';
import 'dart:math';
import 'dart:ui';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'abas.dart';
import 'aparelho.dart';
import 'assinaturas.dart';
import 'avisos.dart';
import 'carteira.dart';
import 'componentes.dart';
import 'conta.dart';
import 'copia.dart';
import 'descobertas.dart';
import 'extrato.dart' show adivinharCategoria, adivinharTrabalho;
import 'fala.dart';
import 'esqueleto.dart';
import 'folha_ajustes.dart';
import 'folha_assinatura.dart';
import 'folha_cartao.dart';
import 'folha_chegadas.dart';
import 'folha_compras.dart';
import 'folha_conta.dart';
import 'folha_contador.dart';
import 'folha_copia.dart';
import 'folha_descobertas.dart';
import 'folha_falar.dart';
import 'folha_fixa.dart';
import 'folha_importar.dart';
import 'folha_lancamento.dart';
import 'folha_limite.dart';
import 'folha_meta.dart';
import 'folha_privacidade.dart';
import 'folha_simulador.dart';
import 'folha_trabalho.dart';
import 'lembretes.dart';
import 'organizar.dart';
import 'planejamento.dart';
import 'plano.dart';
import 'primeiro_acesso.dart';
import 'tela_analise.dart';
import 'tela_cartoes.dart';
import 'tela_contas.dart';
import 'tela_inicio.dart';
import 'tela_metas.dart';
import 'tema.dart';
import 'transacao.dart';
import 'tutorial.dart';

class Casca extends StatefulWidget {
  final String api;
  final bool mandaEmail;
  final http.Client? cliente;
  final EscolherArquivo escolherArquivo;
  const Casca({
    super.key,
    required this.api,
    this.mandaEmail = false,
    this.cliente,
    this.escolherArquivo = escolherExtrato,
  });

  @override
  State<Casca> createState() => _CascaState();
}

class _CascaState extends State<Casca> with SingleTickerProviderStateMixin {
  final _minha = Carteira();
  Carteira? _demo; // no tutorial, as telas mostram esta no lugar
  OverlayEntry? _tutorial;
  Carteira get _carteira => _demo ?? _minha;
  final _avisos = Avisos();
  final _lembretes = Lembretes();
  late final _conta = Conta(
    _minha,
    api: widget.api,
    cliente: widget.cliente,
    mandaEmail: widget.mandaEmail,
    aoSair: _avisos.esvaziar,
  );
  // Voltou para o app: busca o que mudou nos outros aparelhos.
  // E, se virou o dia, lança o que é automático.
  late final _vida = AppLifecycleListener(
    onResume: () async {
      // Uma aba parada não ouve a outra: ao voltar, lê o que está guardado.
      if (kIsWeb) await _lerDeNovo();
      if (!mounted) return;
      _minha.lancarAutomaticas(relogio());
      setState(() {});
      unawaited(_conta.sincronizar());
      _avisos.buscar().then((_) => _lancarChegadas());
      _mostrarFora();
      _abrirAtalho();
      await _lembretes.conferir();
      _remarcar();
    },
  );
  // A mesma animação move a folha e recua o app atrás dela, então os dois
  // andam juntos até quando a folha é arrastada com o dedo.
  late final _folha = BottomSheet.createAnimationController(this)
    ..duration = const Duration(milliseconds: 420)
    ..reverseDuration = const Duration(milliseconds: 280);
  DateTime _mes = mesDe(relogio());
  int _aba = 0;
  String? _cartao; // o da frente da pilha
  DateTime? _mesDaFatura;
  int? _recemCriado;
  List<Transacao> _apagados = [];

  @override
  void initState() {
    super.initState();
    _vida;
    _minha.carregar().then((_) async {
      _conta.carregar();
      await _avisos.carregar();
      _lancarChegadas();
      _abrirAtalho();
    });
    _lembretes
      ..addListener(_remarcar)
      ..carregar();
    _minha
      ..addListener(_mostrarFora)
      ..addListener(_remarcar)
      ..aoPoderDesfazer = _oferecerDesfazer;
    ouvirOutrasAbas(() {
      // A outra aba grava várias chaves de uma vez: espera a última.
      _outraAba?.cancel();
      _outraAba = Timer(const Duration(milliseconds: 200), _lerDeNovo);
    });
  }

  // Pagou, apagou, mudou o dia: os lembretes do celular acompanham. Espera um
  // instante, para não refazer tudo a cada letra digitada.
  Timer? _aRemarcar;
  void _remarcar() {
    if (!_lembretes.disponivel || !_minha.pronta) return;
    _aRemarcar?.cancel();
    _aRemarcar = Timer(
      const Duration(milliseconds: 500),
      () => _lembretes.agendar(() => _minha.semExemplos(relogio())),
    );
  }

  Timer? _outraAba;
  Future<void> _lerDeNovo() async {
    if (!mounted || !_minha.pronta) return;
    await _minha.recarregar();
    if (mounted) await _conta.recarregar();
  }

  void _oferecerDesfazer(String texto, VoidCallback desfazer) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(_aviso(texto, 'Desfazer', desfazer));
  }

  void _abrirCopia([Copia? copia]) => _subir<void>(
    FolhaCopia(_minha, _avisos, escolher: widget.escolherArquivo, copia: copia),
  );

  @override
  void dispose() {
    _outraAba?.cancel();
    _aRemarcar?.cancel();
    _lembretes.dispose();
    _folha.dispose();
    _vida.dispose();
    _conta.dispose();
    _avisos.dispose();
    _tutorial?.remove();
    _demo?.dispose();
    _minha.dispose();
    super.dispose();
  }

  // --------------------------- TUTORIAL -------------------------------

  void _mostrarTutorial() {
    if (_demo != null) return;
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    setState(() {
      _demo = Carteira.demonstracao(relogio());
      _recemCriado = null;
      _mes = mesDe(relogio());
    });
    final passos = passosDoFold(lancou: () => _recemCriado != null);
    // Fica acima das folhas, para também explicar dentro delas.
    Overlay.of(context).insert(
      _tutorial = OverlayEntry(
        builder: (_) => Tutorial(
          passos,
          aoMudarAba: (i) => setState(() => _aba = i),
          aoFecharFolha: () => Navigator.of(context).pop(),
          aoTerminar: _fecharTutorial,
        ),
      ),
    );
  }

  void _fecharTutorial() {
    if (_demo == null) return;
    _tutorial?.remove();
    _tutorial = null;
    Navigator.of(context).popUntil((r) => r.isFirst);
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    setState(() {
      _demo = null;
      _aba = 0;
      _recemCriado = null;
      _mes = mesDe(relogio());
    });
    _minha.reassumir();
    _lancarChegadas();
  }

  Future<void> _abrirAjustes() async {
    switch (await _subir<Ajuste>(FolhaAjustes(_minha, _conta, _lembretes))) {
      case Ajuste.conta:
        await _subir<void>(FolhaConta(_conta, aoVerCopia: _abrirCopia));
      case Ajuste.importar:
        await _importar();
      case Ajuste.copia:
        _abrirCopia();
      case Ajuste.contador:
        await _subir<void>(FolhaContador(_minha));
      case Ajuste.privacidade:
        await _subir<void>(const FolhaPrivacidade());
      case Ajuste.ajuda:
        _minha.prepararDicas(); // rever é rever tudo
        _mostrarTutorial();
      case null:
    }
  }

  // As compras de uma categoria no mês; sem categoria, a busca.
  Future<void> _verCompras([String? categoria]) async {
    final t = await _subir<Transacao>(
      FolhaCompras(_carteira, categoria: categoria, mes: _mes),
    );
    if (t != null) await _abrirFolha(t);
  }

  Future<T?> _subir<T>(Widget folha) async {
    // Uma folha abriu outra: espera a primeira terminar de descer.
    if (_folha.isAnimating) await _folha.reverse();
    if (!mounted) return null;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    if (MediaQuery.disableAnimationsOf(context)) {
      _folha.duration = _folha.reverseDuration = Duration.zero;
    }
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.55),
      barrierLabel: 'Fechar',
      constraints: const BoxConstraints(maxWidth: 480),
      transitionAnimationController: _folha,
      sheetAnimationStyle: const AnimationStyle(
        curve: curvaFolha,
        reverseCurve: curvaFolha,
      ),
      builder: (_) => folha,
    );
  }

  // ------------------------- A TELA DE FORA ---------------------------

  // O widget do Z Flip repete o número grande do Início.
  void _mostrarFora() {
    if (!Aparelho.disponivel || !_minha.pronta) return;
    final hoje = relogio();
    final simulador = _minha.simulador(hoje);
    final livre = simulador.livre;
    final naoSei = !simulador.sabe && livre.total > 0;
    final atrasada = _atrasada(hoje);
    Aparelho.mostrar(
      valor: naoSei ? 'Não sei' : formatarDinheiro(max(0, livre.hoje)),
      detalhe:
          atrasada ??
          (naoSei
              ? 'Abra o Fold e diga quanto gasta por mês'
              : livre.hoje > 0
              ? 'Já gastou ${formatarDinheiro(livre.gastoHoje)} hoje'
              : 'Hoje, melhor não gastar'),
      dia: hoje,
    );
  }

  String? _atrasada(DateTime hoje) {
    final contas = _minha
        .tudo(hoje)
        .aPagar()
        .where((c) => c.atrasado(hoje))
        .toList();
    return switch (contas.length) {
      0 => null,
      1 => 'Atrasou: ${contas.single.titulo}',
      final n => '$n contas atrasadas',
    };
  }

  // Tocou num botão do widget.
  Future<void> _abrirAtalho() async {
    final atalho = await Aparelho.atalho();
    if (atalho == null || !mounted) return;
    _fecharTutorial(); // o que vem do atalho é de verdade
    Navigator.of(context).popUntil((r) => r.isFirst);
    switch (atalho) {
      case 'falar':
        await _falar();
      case 'lancar':
        await _abrirFolha();
      case 'simular':
        await _simular();
    }
  }

  Future<void> _abrirFolha([Transacao? editar, Compra? compra]) async {
    if (editar != null && editar.ehRetirada) {
      return _subir<void>(FolhaRetirada(_carteira, editar: editar));
    }
    final resultado = await _subir<ResultadoDaFolha>(
      FolhaLancamento(_carteira, editar: editar, compra: compra),
    );
    if (!mounted || resultado == null) return;
    switch (resultado) {
      case Guardar(:final transacoes):
        HapticFeedback.mediumImpact();
        final primeira = transacoes.first;
        final mes = _carteira.mesQuePesaria(transacoes);
        final antes = _situacao(primeira.categoria, mes);
        setState(() {
          _mostrarMes(mes);
          _recemCriado = editar == null ? primeira.id : null;
        });
        final volta = _carteira.desfazivel(
          () => _carteira.guardarTodos(transacoes),
        );
        final avisou =
            !primeira.ehEntrada &&
            !primeira.trabalho &&
            _avisarLimite(primeira.categoria, mes, antes);
        // Um aviso de cada vez: o do limite também prova que salvou.
        if (!avisou) {
          _oferecerDesfazer(
            _salvou(transacoes, mes, mudou: editar != null),
            volta,
          );
        }
      case Agendar(:final contas):
        _agendar(
          contas,
          tirar: () {
            if (editar != null) _carteira.apagarTodos([editar]);
          },
        );
      case Apagar():
        _apagar(editar!);
      case NaoReconhecer():
        await _abrirGolpe(editar!);
    }
  }

  // Ainda vai acontecer: fica em Contas até ela marcar. [tirar] é o que esta
  // conta substitui.
  void _agendar(List<Fixa> contas, {VoidCallback? tirar}) {
    HapticFeedback.mediumImpact();
    final volta = _carteira.desfazivel(() {
      tirar?.call();
      _carteira.guardarFixas(contas);
    });
    final f = contas.first;
    final dia = f.vencimento(f.inicio);
    _oferecerDesfazer(
      '${f.descricao}: ${f.ehEntrada ? 'a receber' : 'a pagar'} em ${dia.day} de ${nomeDoMes(dia)}\nEstá em Contas',
      volta,
    );
  }

  // Marcada para uma vez só: muda como um lançamento comum, data inclusive.
  Future<void> _abrirAgendada(Fixa f) async {
    final resultado = await _subir<ResultadoDaFolha>(
      FolhaLancamento(_carteira, editar: f.em(f.inicio), agendado: true),
    );
    if (!mounted) return;
    void tirar() => _carteira.tirarFixa(f);
    switch (resultado) {
      case Agendar(:final contas):
        _agendar(contas, tirar: tirar);
      case Guardar(:final transacoes):
        HapticFeedback.mediumImpact();
        final volta = _carteira.desfazivel(() {
          tirar();
          _carteira.guardarTodos(transacoes);
        });
        _oferecerDesfazer(
          _salvou(transacoes, _carteira.mesQuePesaria(transacoes)),
          volta,
        );
      case Apagar():
        _carteira.apagarFixa(f);
      case NaoReconhecer() || null:
    }
  }

  // Compra no cartão que ainda vai vencer não leva a tela para um mês que nem
  // começou: ela aparece nos últimos lançamentos.
  void _mostrarMes(DateTime mes) {
    final atual = mesDe(relogio());
    _mes = mes.isAfter(atual) ? atual : mes;
  }

  String _salvou(List<Transacao> novas, DateTime mes, {bool mudou = false}) {
    final t = novas.first;
    final total = novas.fold(0, (s, x) => s + x.centavos);
    return [
      '${mudou ? 'Mudou: ' : ''}${t.descricao}: ${t.ehEntrada ? '+ ' : ''}${formatarDinheiro(total)}',
      if (_carteira.cartoes.any((c) => c.codigo == t.cartao))
        'Entra na fatura de ${nomeDoMes(mes)}',
    ].join('\n');
  }

  // "E se eu comprar?". Decidiu comprar: o lançamento já vem preenchido.
  Future<void> _simular([int centavos = 0, int vezes = 1]) async {
    final compra = await _subir<Compra>(
      FolhaSimulador(_carteira, centavos: centavos, vezes: vezes),
    );
    if (compra != null) await _abrirFolha(null, compra);
  }

  // "Gastei 30 na padaria", de onde saiu, e pronto: salva com Desfazer.
  Future<void> _falar() async {
    switch (await _subir<Pedido>(FolhaFalar(_carteira))) {
      case Lancar(:final frase, :final cartao):
        final categoria = adivinharCategoria(
          frase.descricao,
          _carteira.todas,
          ehEntrada: frase.ehEntrada,
        );
        final t = Transacao(
          descricao: frase.descricao.isEmpty ? categoria : frase.descricao,
          centavos: frase.centavos,
          ehEntrada: frase.ehEntrada,
          categoria: categoria,
          data: frase.data,
          cartao: cartao,
          trabalho:
              adivinharTrabalho(
                frase.descricao,
                _carteira.todas,
                ehEntrada: frase.ehEntrada,
                cartao: cartao,
              ) ??
              _carteira.lado == Lado.trabalho,
        );
        final todas = frase.vezes == 1 || frase.centavos < frase.vezes
            ? [t]
            : parcelar(t, frase.vezes);
        if (podeAgendar(t, relogio())) {
          _agendar(agendar(t, todas.length));
          return;
        }
        HapticFeedback.mediumImpact();
        final mes = _carteira.mesQuePesaria(todas);
        final antes = _situacao(categoria, mes);
        setState(() {
          _mostrarMes(mes);
          _recemCriado = todas.first.id;
        });
        _carteira.guardarTodos(todas);
        if (!mounted) return;
        final fim = await ScaffoldMessenger.of(context)
            .showSnackBar(
              _aviso(
                _salvou(todas, mes),
                'Desfazer',
                () => _carteira.apagarTodos(todas),
              ),
            )
            .closed;
        // Os dois avisos não cabem juntos: o do limite vem depois.
        if (mounted &&
            fim == SnackBarClosedReason.timeout &&
            !t.ehEntrada &&
            !t.trabalho) {
          _avisarLimite(categoria, mes, antes);
        }
      case Comprar(:final centavos, :final vezes):
        await _simular(centavos, vezes);
      case Responder() || null:
    }
  }

  // --------------------------- DESCOBERTAS ----------------------------

  Future<void> _abrirGolpe(Transacao t) =>
      _subir<void>(FolhaGolpe(_carteira, t));

  Future<void> _abrirEstranha(Estranha e) async {
    switch (await _subir<AcaoDaEstranha>(FolhaEstranha(_carteira, e))) {
      case AcaoDaEstranha.apagar:
        _apagar(e.t);
      case AcaoDaEstranha.golpe:
        await _abrirGolpe(e.t);
      case null:
    }
  }

  Future<void> _verSalario() async {
    final valor = await _subir<int>(FolhaSalario(_carteira));
    if (valor == null) return;
    await _subir<void>(
      FolhaRetirada(_carteira, sugestao: valor, todoMes: true),
    );
  }

  Situacao _situacao(String categoria, DateTime mes) {
    final limite = _carteira.limites[categoria];
    if (limite == null) return Situacao.tranquilo;
    final panorama = _carteira.simulador(relogio()).panorama;
    final gasto = panorama.gastoDe(categoria, mes);
    return situacaoDoLimite(gasto, limite);
  }

  // Só avisa quando ESTE gasto piorou a situação, para não virar bronca.
  bool _avisarLimite(String categoria, DateTime mes, Situacao antes) {
    final agora = _situacao(categoria, mes);
    if (agora.index <= antes.index) return false;
    ScaffoldMessenger.of(context).showSnackBar(
      _aviso(
        agora == Situacao.estourado
            ? '$categoria passou do limite'
            : '$categoria está perto do limite',
        // No computador a análise já está ao lado.
        MediaQuery.sizeOf(context).width >= 960 ? 'Ok' : 'Ver',
        () => setState(() {
          _aba = 3;
          _mes = mes;
        }),
      ),
    );
    return true;
  }

  Future<void> _abrirLimite([String? categoria]) async {
    final limite = await _subir<Limite>(
      FolhaLimite(
        limites: _carteira.limites,
        categorias: _carteira.categorias(entrada: false),
        categoria: categoria,
        costume: _carteira.simulador(relogio()).panorama.costume,
      ),
    );
    if (limite == null) return;
    HapticFeedback.mediumImpact();
    _carteira.definirLimite(limite.categoria, limite.centavos);
  }

  // ----------------------------- CONTAS -------------------------------

  // O círculo da lista: marca como pago hoje, ou desfaz.
  void _marcar(Compromisso c) {
    HapticFeedback.mediumImpact();
    if (c.fatura case final fatura?) {
      return _carteira.marcarFatura(fatura, paga: !c.pago);
    }
    if (c.lancamento case final feito?) {
      // Desfazer uma automática é dizer que ela não existiu: dá para voltar.
      return c.fixa!.automatica
          ? _apagar(feito)
          : _carteira.apagarTodos([feito]);
    }
    _carteira.guardarTodos([
      Transacao.deMapa({
        ...c.fixa!.em(c.mes).paraMapa(),
        'data': relogio().toIso8601String(),
      }),
    ]);
  }

  // Tocar na linha deixa mudar o valor antes: conta de luz nunca é igual.
  Future<void> _abrirCompromisso(Compromisso c) async {
    if (c.fatura case final fatura?) {
      return _abrirCartao(fatura.cartao, fatura.mes);
    }
    if (c.lancamento case final feito?) return _abrirFolha(feito);
    if (c.fixa!.ehRetirada) return _abrirFixa(c.fixa);
    final resultado = await _subir<ResultadoDaFolha>(
      FolhaLancamento(_carteira, editar: c.fixa!.em(c.mes), previsto: true),
    );
    switch (resultado) {
      case Guardar(:final transacoes):
        HapticFeedback.mediumImpact();
        _carteira.guardarTodos(transacoes);
      case Apagar():
        c.fixa!.umaVez
            ? _carteira.apagarFixa(c.fixa!)
            : _carteira.pularFixa(c.fixa!, c.mes);
      case Agendar() || NaoReconhecer() || null:
    }
  }

  Future<void> _abrirFixa([Fixa? f]) =>
      f != null && f.umaVez && f.cartao == null && !f.ehRetirada
      ? _abrirAgendada(f)
      : _subir<void>(
          f != null && f.ehRetirada
              ? FolhaRetirada(_carteira, fixa: f)
              : FolhaFixa(_carteira, editar: f),
        );

  void _abrirCartao(CartaoDeCredito cartao, DateTime mes) => setState(() {
    _aba = 1;
    _cartao = cartao.codigo;
    _mesDaFatura = mes;
  });

  // O cartão novo já aparece na frente da pilha.
  Future<void> _criarCartao() async {
    final antes = {for (final c in _carteira.cartoes) c.codigo};
    await _subir<void>(FolhaCartao(_carteira));
    final novo = _carteira.cartoes
        .where((c) => !antes.contains(c.codigo))
        .firstOrNull;
    if (mounted && novo != null) setState(() => _cartao = novo.codigo);
  }

  Future<void> _abrirMeta(Meta meta) async {
    final depois = await _subir<VoidCallback>(
      FolhaGuardar(
        _carteira,
        meta,
        aoEditar: () => _subir<void>(FolhaMeta(_carteira, editar: meta)),
      ),
    );
    depois?.call();
  }

  // ------------------------- AVISOS DO BANCO --------------------------

  // Com "Lançar sem perguntar", o que não deixa dúvida entra direto.
  void _lancarChegadas() {
    if (!mounted || _demo != null || !_avisos.sozinho) return;
    final certas = conferirChegadas(
      _avisos.chegadas,
      _carteira.tudo(relogio()),
    ).where((c) => c.certa).toList();
    if (certas.isEmpty) return;
    _lancarAvisos(
      [for (final c in certas) ...c.transacoes()],
      {for (final c in certas) c.chegada.linha.codigo},
    );
  }

  void _lancarAvisos(List<Transacao> novos, Set<String> codigos) {
    HapticFeedback.mediumImpact();
    final tirados = _avisos.chegadas
        .where((c) => codigos.contains(c.linha.codigo))
        .toList();
    // Volta ao estado de antes: uma conta fixa que ganhou baixa continua
    // valendo neste mês.
    final volta = _carteira.desfazivel(() => _carteira.guardarTodos(novos));
    _avisos.tirar(codigos);
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(
        _aviso(
          tirados.length == 1
              ? '"${tirados.single.linha.descricao}" lançado'
              : '${tirados.length} lançamentos do banco',
          'Desfazer',
          () {
            volta();
            _avisos.devolver(tirados);
          },
        ),
      );
  }

  void _abrirChegadas() =>
      _subir<void>(FolhaChegadas(_carteira, _avisos, aoLancar: _lancarAvisos));

  void _abrirAssinatura(Assinatura a) => _subir<void>(
    FolhaAssinatura(
      _carteira,
      a,
      aoIgnorar: () {
        _carteira.ignorarAssinatura(a.chave);
        ScaffoldMessenger.of(context).showSnackBar(
          _aviso(
            '"${a.ultima.descricao}" saiu da lista',
            'Desfazer',
            () => _carteira.devolverAssinatura(a.chave),
          ),
        );
      },
    ),
  );

  Future<void> _importar() async {
    final pronta = await _subir<Object>(
      FolhaImportar(
        _carteira,
        escolher: widget.escolherArquivo,
        aoUsarAvisos: _avisos.disponivel ? _abrirChegadas : null,
        aoVerCopia: _demo == null ? _abrirCopia : null,
      ),
    );
    if (pronta == null || !mounted) return;
    HapticFeedback.mediumImpact();
    final terminar = _carteira.observar();
    _carteira.manterSaldo(
      relogio(),
      () => pronta is Plano
          ? _carteira.aplicarPlano(pronta, relogio())
          : _trazer(pronta as Importacao),
    );
    if (pronta is Plano) setState(() => _mes = mesDe(relogio()));
    await _confirmarSaldo();
    if (!mounted) return;
    final (n, contas) = pronta is Importacao
        ? (pronta.transacoes.length, pronta.contas.length)
        : (0, 0);
    ScaffoldMessenger.of(context).showSnackBar(
      _aviso(
        pronta is Plano
            ? 'Planilha no Fold'
            : [
                if (n > 0 || contas == 0)
                  n == 1
                      ? '1 lançamento importado'
                      : '$n lançamentos importados',
                if (contas > 0) '$contas em Contas',
              ].join(' · '),
        'Desfazer',
        terminar(),
      ),
    );
  }

  // Ela já tinha dito quanto tem. O que veio agora é passado, então o saldo
  // ficou igual; mas quem sabe se ainda é esse é ela.
  Future<void> _confirmarSaldo() async {
    final emDuvida = _carteira.saldosEmDuvida(relogio());
    for (final lado in _carteira.saldosInformados) {
      if (emDuvida.containsKey(lado)) continue; // o Início já pergunta
      if (!mounted) return;
      await _subir<void>(
        FolhaSaldo(
          _carteira,
          lado: lado,
          continua: _carteira.panorama(relogio(), lado).saldoHoje,
        ),
      );
    }
  }

  void _trazer(Importacao importacao) {
    final (:transacoes, :contas, :cartao) = importacao;
    if (contas.isNotEmpty) _carteira.guardarFixas(contas);
    if (transacoes.isEmpty) return;
    _carteira.guardarTodos(transacoes);
    final ultimo = mesDe(
      transacoes.map((t) => t.data).reduce((a, b) => a.isAfter(b) ? a : b),
    );
    final atual = mesDe(relogio()); // planilha costuma ir até o futuro
    setState(() => _mes = ultimo.isAfter(atual) ? atual : ultimo);

    // Fatura antiga que veio no arquivo já foi paga: não é conta atrasada.
    final hoje = soDia(relogio());
    final antes = _carteira.cartoes
        .where((c) => c.codigo == cartao)
        .firstOrNull;
    if (antes != null) {
      final vencidas = {
        for (final t in transacoes)
          if (antes.vencimentoDa(antes.faturaDe(t.data)).isBefore(hoje))
            antes.faturaDe(t.data),
      };
      _carteira.guardarCartao(antes.comPagas({...antes.pagas, ...vencidas}));
    }
  }

  // Apagar uma parcela apaga a compra inteira: ela foi lançada de uma vez.
  // Apagar vários em seguida junta tudo num aviso só, e o "Desfazer"
  // devolve todos.
  void _apagar(Transacao t) {
    HapticFeedback.mediumImpact();
    final compra = t.parcela?.compra;
    final alvos = compra == null
        ? [t]
        : _carteira.todas.where((x) => x.parcela?.compra == compra).toList();
    // Aqui ele vale por dois ou mais: o desfazer precisa trazer todos.
    if (t.descricao == nomeDoAcerto &&
        _carteira.saldosEmDuvida(relogio()).isNotEmpty) {
      return _carteira.comDesfazer(
        '"${t.descricao}" apagado',
        () => _carteira.apagarTodos(alvos),
      );
    }
    final primeiro = _apagados.isEmpty;
    _carteira.apagarTodos(alvos);
    _apagados = [..._apagados, ...alvos];
    final lote = _apagados;
    final avisos = ScaffoldMessenger.of(context)..removeCurrentSnackBar();
    avisos
        .showSnackBar(
          _aviso(
            lote.length == 1
                ? '"${t.descricao}" apagado'
                : primeiro
                ? '"${t.descricao}" apagado (${lote.length} parcelas)'
                : '${lote.length} lançamentos apagados',
            'Desfazer',
            () => _carteira.restaurar(lote),
          ),
        )
        .closed
        .then((_) {
          // Sumiu sem outro apagado no meio: o próximo começa um lote novo.
          if (identical(_apagados, lote)) _apagados = [];
        });
  }

  void _verExemplos() {
    _carteira.adicionarExemplos(relogio());
  }

  SnackBar _aviso(String texto, String acao, VoidCallback aoTocar) {
    final cores = Cores.de(context);
    final lado = max(16.0, (MediaQuery.sizeOf(context).width - 480) / 2);
    return SnackBar(
      behavior: SnackBarBehavior.floating,
      persist: false,
      duration: const Duration(seconds: 5),
      // No computador o aviso fica no centro, e não de ponta a ponta.
      margin: EdgeInsets.fromLTRB(lado, 0, lado, 96),
      padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
      elevation: 0,
      backgroundColor: cores.tinta,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      content: Text(
        texto,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: 'Manrope',
          fontSize: 14,
          height: 1.35,
          fontWeight: FontWeight.w600,
          color: cores.fundo,
        ),
      ),
      action: SnackBarAction(
        label: acao,
        textColor: cores.fundo,
        onPressed: aoTocar,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final escuro = cores == Cores.escuro;
    final tela = MediaQuery.sizeOf(context);
    final larga = tela.width >= 960;
    // A tela de fora do Z Flip: só o número e os três botões cabem.
    final deFora = tela.width < 480 && tela.height < 480;

    final conteudo = ListenableBuilder(
      listenable: Listenable.merge([_carteira, _conta, _avisos]),
      builder: (context, _) {
        // Entrou na conta num aparelho vazio: os dados ainda estão vindo.
        final vindo =
            _conta.estado == EstadoDaConta.enviando &&
            _carteira.todas.isEmpty &&
            _carteira.cartoes.isEmpty;
        if (!_carteira.pronta || vindo) return const EsqueletoDoInicio();
        final hoje = relogio();
        if (deFora) {
          return ResumoDeFora(
            _carteira.simulador(hoje),
            atrasada: _atrasada(hoje),
            aoFalar: _falar,
            aoLancar: _abrirFolha,
            aoSimular: _simular,
          );
        }
        final ultimo = _carteira.panorama(hoje).ultimoMes;
        final adiante =
            (ultimo.year - hoje.year) * 12 + ultimo.month - hoje.month;
        final inicio = TelaInicio(
          carteira: _carteira,
          conta: _conta,
          avisos: _avisos,
          aoVerChegadas: _abrirChegadas,
          aoAjustes: _abrirAjustes,
          aoBuscar: _verCompras,
          aoVerCopia: _abrirCopia,
          mes: _mes,
          hoje: hoje,
          recemCriado: _recemCriado,
          aoMudarMes: (m) => setState(() => _mes = m),
          aoEditar: _abrirFolha,
          aoApagar: _apagar,
          aoVerExemplos: _verExemplos,
          aoImportar: _importar,
          aoSimular: _simular,
          aoExplicar: () => _subir<void>(FolhaLivre(_carteira)),
          aoInformarSaldo: ([lado]) => _subir<void>(
            FolhaSaldo(
              _carteira,
              lado: (lado ?? _carteira.lado) == Lado.trabalho
                  ? Lado.trabalho
                  : Lado.pessoal,
            ),
          ),
          aoFalar: _falar,
          aoVerSalario: _verSalario,
          aoRetirar: () => _subir<void>(FolhaRetirada(_carteira)),
          aoAbrirEstranha: _abrirEstranha,
          aoAbrirGolpe: _abrirGolpe,
          aoAbrirMeta: _abrirMeta,
          aoAbrirCartao: _abrirCartao,
          aoAbrirAssinatura: _abrirAssinatura,
          aoVerAnalise: () => setState(() {
            _aba = 3;
            _mes = mesDe(hoje);
          }),
          aoVerContas: () => setState(() {
            _aba = 2;
            _mes = mesDe(hoje);
          }),
          adiante: larga ? max(12, adiante) : adiante,
        );
        final cartoes = TelaCartoes(
          carteira: _carteira,
          aberto: _cartao,
          mes: _mesDaFatura,
          hoje: hoje,
          comTitulo: !larga,
          aoVer: _abrirCartao,
          aoCriar: _criarCartao,
          aoEditarCartao: (c) =>
              _subir<void>(FolhaCartao(_carteira, editar: c)),
          aoEditar: _abrirFolha,
        );
        final contas = TelaContas(
          carteira: _carteira,
          mes: _mes,
          hoje: hoje,
          comTitulo: !larga,
          aoMudarMes: (m) => setState(() => _mes = m),
          aoMarcar: _marcar,
          aoAbrirCompromisso: _abrirCompromisso,
          aoAbrirFixa: _abrirFixa,
          aoAbrirMeta: _abrirMeta,
          aoCriarAnual: (nome, prazo) => _subir<void>(
            FolhaMeta(_carteira, anual: (nome: nome, prazo: prazo)),
          ),
          aoEditar: _abrirFolha,
          aoAbrirConsumo: (contas) => _subir<void>(FolhaConsumo(contas)),
          aoSepararTrabalho: () => _subir<void>(FolhaTrabalho(_carteira)),
          aoAbrirDivida: (nome) =>
              _subir<void>(FolhaDivida(_carteira, nome: nome, ate: _mes)),
          aoAbrirAssinatura: _abrirAssinatura,
        );
        final metas = TelaMetas(
          carteira: _carteira,
          hoje: hoje,
          comTitulo: !larga,
          aoCriar: () => _subir<void>(FolhaMeta(_carteira)),
          aoAbrir: _abrirMeta,
        );
        final analise = TelaAnalise(
          carteira: _carteira,
          mes: _mes,
          hoje: hoje,
          aoMudarMes: (m) => setState(() => _mes = m),
          aoAbrirLimite: _abrirLimite,
          aoVerCompras: _verCompras,
          adiante: adiante,
          comSeletor: !larga, // lado a lado, o do Início já basta
        );
        // No computador o Início fica sempre à vista e as outras se revezam.
        if (larga) {
          final outra = _aba == 0 ? 1 : _aba - 1;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1040),
              child: Row(
                children: [
                  Expanded(child: Marco('tela-0', child: inicio)),
                  Expanded(
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                          child: Alternador(
                            opcoes: const [
                              'Cartões',
                              'Contas',
                              'Análise',
                              'Metas',
                            ],
                            atual: outra,
                            aoMudar: (i) => setState(() => _aba = i + 1),
                          ),
                        ),
                        Expanded(
                          child: IndexedStack(
                            index: outra,
                            children: [
                              for (final (i, tela) in [
                                cartoes,
                                contas,
                                analise,
                                metas,
                              ].indexed)
                                Marco('tela-${i + 1}', child: tela),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: IndexedStack(
              index: _aba,
              children: [
                for (final (i, tela) in [
                  inicio,
                  cartoes,
                  contas,
                  analise,
                  metas,
                ].indexed)
                  Marco('tela-$i', child: tela),
              ],
            ),
          ),
        );
      },
    );

    final app = Scaffold(
      body: Stack(
        children: [
          // A luz do topo.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: larga ? 900 : 460,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, -1.3),
                  radius: larga ? 1 : 1.25,
                  colors: [cores.brilho, cores.brilho.withValues(alpha: 0)],
                ),
              ),
            ),
          ),
          Positioned.fill(child: SafeArea(bottom: false, child: conteudo)),
          // O conteúdo some aos poucos embaixo da barra, sem linha dura.
          if (!deFora)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 120,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [cores.fundo, cores.fundo.withValues(alpha: 0)],
                    ),
                  ),
                ),
              ),
            ),
          if (!deFora)
            Align(
              alignment: larga ? Alignment.bottomRight : Alignment.bottomCenter,
              child: SafeArea(
                minimum: EdgeInsets.only(
                  bottom: larga ? 24 : 16,
                  right: larga ? 24 : 0,
                ),
                child: _Barra(
                  aba: larga ? null : _aba,
                  aoMudar: (i) => setState(() => _aba = i),
                  aoAdicionar: _abrirFolha,
                ),
              ),
            ),
          if (!deFora)
            Positioned.fill(
              child: ListenableBuilder(
                listenable: _minha,
                builder: (context, _) => _minha.novata
                    // O app atrás não existe ainda para o leitor de tela.
                    ? BlockSemantics(
                        child: PrimeiroAcesso(
                          carteira: _minha,
                          conta: _conta,
                          aoImportar: _importar,
                          aoTerminar: (comTutorial) {
                            _minha.apresentar();
                            if (comTutorial) _mostrarTutorial();
                          },
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ),
        ],
      ),
    );

    return AnnotatedRegion(
      value: escuro ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: ColoredBox(
        color: Colors.black,
        child: AnimatedBuilder(
          animation: _folha,
          child: app,
          builder: (context, filho) {
            final t = larga ? 0.0 : curvaFolha.transform(_folha.value);
            return Transform.scale(
              scale: 1 - 0.07 * t,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(32 * t),
                child: filho,
              ),
            );
          },
        ),
      ),
    );
  }
}

// Barra flutuante de vidro com as telas e, ao lado, o botão de adicionar.
class _Barra extends StatelessWidget {
  final int? aba; // null no computador, onde só resta o botão de adicionar
  final ValueChanged<int> aoMudar;
  final VoidCallback aoAdicionar;
  const _Barra({
    required this.aba,
    required this.aoMudar,
    required this.aoAdicionar,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final adicionar = Marco(
      'mais',
      child: Toque(
        aoTocar: aoAdicionar,
        rotulo: 'Novo lançamento',
        raio: 28,
        escala: 0.92,
        child: Container(
          height: 56,
          width: aba == null ? null : 56,
          padding: EdgeInsets.symmetric(horizontal: aba == null ? 24 : 0),
          decoration: BoxDecoration(
            color: cores.tinta,
            borderRadius: BorderRadius.circular(28),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.add_rounded, color: cores.fundo, size: 28),
              if (aba == null) ...[
                const SizedBox(width: 8),
                Text(
                  'Novo lançamento',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: cores.fundo,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    if (aba == null) return adicionar;

    // Em telas estreitas os botões encolhem um pouco para caber.
    final largura = min(64.0, (MediaQuery.sizeOf(context).width - 94) / 5);
    Widget botao(int i, IconData icone, String nome) => Toque(
      aoTocar: () => aoMudar(i),
      rotulo: nome,
      marcado: aba == i,
      raio: 28,
      child: SizedBox(
        width: largura,
        height: 56,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icone,
              size: 24,
              color: aba == i ? cores.tinta : cores.tintaSuave,
            ),
            const SizedBox(height: 2),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  nome,
                  maxLines: 1,
                  softWrap: false,
                  // A barra tem altura fixa: a letra cresce só até caber.
                  textScaler: MediaQuery.textScalerOf(
                    context,
                  ).clamp(maxScaleFactor: 1.2),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: aba == i ? cores.tinta : cores.tintaSuave,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    final telas = ClipRRect(
      borderRadius: BorderRadius.circular(36),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: cores.superficie.withValues(alpha: 0.82),
            borderRadius: BorderRadius.circular(36),
            border: Border.all(color: cores.tinta.withValues(alpha: 0.07)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              botao(0, Icons.home_rounded, 'Início'),
              botao(1, Icons.credit_card_rounded, 'Cartões'),
              botao(2, Icons.receipt_long_rounded, 'Contas'),
              botao(3, Icons.donut_small_rounded, 'Análise'),
              botao(4, Icons.flag_rounded, 'Metas'),
            ],
          ),
        ),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [telas, adicionar],
    );
  }
}

// =====================================================================
// folha_simulador.dart: "E se eu comprar?", a explicação do "livre para
// gastar hoje" e o acerto do saldo.
// =====================================================================

import 'dart:math';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'aparelho.dart';
import 'carteira.dart';
import 'componentes.dart';
import 'fala.dart' show lerEtiqueta;
import 'folha_fixa.dart' show EscolhaDePagamento;
import 'folha_lancamento.dart' show Compra;
import 'planejamento.dart';
import 'simulador.dart';
import 'teclado.dart';
import 'tema.dart';
import 'transacao.dart';

const _ambar = Color(0xFFE2B01F);

class FolhaSimulador extends StatefulWidget {
  final Carteira carteira;
  // O que a pessoa já disse: "posso comprar um tênis de 200 em 3x?"
  final int centavos, vezes;
  const FolhaSimulador(
    this.carteira, {
    super.key,
    this.centavos = 0,
    this.vezes = 1,
  });

  @override
  State<FolhaSimulador> createState() => _FolhaSimuladorState();
}

enum _Aberto { teclado, parcelas, pagamento }

class _FolhaSimuladorState extends State<FolhaSimulador> with DigitaValor {
  late Simulador _simulador = widget.carteira.simulador(relogio());
  _Aberto _aberto = _Aberto.teclado;
  late int _vezes = widget.vezes.clamp(1, Simulador.maximoDeVezes);
  String? _cartao;
  bool _escolheu = false; // até a pessoa escolher, vale o melhor cartão

  String? _recado; // o que houve com a foto

  @override
  void initState() {
    super.initState();
    centavos = widget.centavos;
  }

  // Aponta a câmera para o preço, e a resposta vem pronta.
  Future<void> _lerEtiqueta() async {
    String? recado;
    try {
      final linhas = await Aparelho.lerFoto();
      if (!mounted || linhas == null) return;
      final preco = lerEtiqueta(linhas);
      if (preco == null) {
        recado = 'Não achei o preço. Chegue mais perto ou digite.';
      } else {
        centavos = preco.centavos;
        _vezes = preco.vezes;
        erros = 0;
        recado =
            'Li ${formatarDinheiro(preco.centavos)}. Confira com a etiqueta.';
      }
    } on PlatformException {
      recado = 'Não consegui ler a foto. Digite o preço.';
    }
    if (mounted) setState(() => _recado = recado);
  }

  // "Esperando até dia 30, você só paga em 7 de fevereiro."
  String? _espera(CartaoDeCredito? cartao, Simulacao agora) {
    if (cartao == null || centavos == 0) return null;
    final e = _simulador.espera(cartao);
    if (e == null) return null;
    final depois = _simulador.simular(centavos, _vezes, cartao, e.dia);
    final resolve =
        agora.veredito == Veredito.naoCabe &&
        const [Veredito.cabe, Veredito.aperta].contains(depois.veredito);
    return 'Espere até dia ${e.dia.day}: você só paga em ${e.vence.day} de ${nomeDoMes(e.vence)}${resolve ? ', e aí cabe' : ''}.';
  }

  CartaoDeCredito? get _pagamento => _escolheu
      ? widget.carteira.cartoes.where((c) => c.codigo == _cartao).firstOrNull
      : _simulador.melhorCartao(centavos);

  void _alternar(_Aberto qual) =>
      setState(() => _aberto = _aberto == qual ? _Aberto.teclado : qual);

  void _comprar() {
    if (centavos < _vezes || centavos == 0) return recusar();
    Navigator.pop<Compra>(context, (
      centavos: centavos,
      vezes: _vezes,
      cartao: _pagamento?.codigo,
      pago: _escolheu || _pagamento != null,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final cartao = _pagamento;
    final resultado = _simulador.simular(centavos, _vezes, cartao);
    final cartoes = widget.carteira.cartoes;
    return Focus(
      autofocus: true,
      onKeyEvent: tecla,
      child: Folha(
        rodape: BotaoPrincipal(
          'Comprei, pode lançar',
          rotulo: 'Comprei',
          discreto: centavos == 0,
          aoTocar: _comprar,
        ),
        child: Column(
          children: [
            TopoDaFolha(
              centro: const TituloDaFolha('E se eu comprar?'),
              acao: Aparelho.disponivel
                  ? BotaoRedondo(
                      Icons.photo_camera_rounded,
                      'Ler o preço na etiqueta',
                      _lerEtiqueta,
                    )
                  : null,
            ),
            if (_recado case final r?)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Text(
                  r,
                  textAlign: TextAlign.center,
                  style: letra(context, 13, suave: true),
                ),
              ),
            const SizedBox(height: 12),
            ValorGrande(
              centavos: centavos,
              erros: erros,
              mensagem: centavos == 0
                  ? 'Digite quanto custa'
                  : 'Valor pequeno demais para ${_vezes}x',
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  _Resposta(
                    resultado,
                    centavos: centavos,
                    vezes: _vezes,
                    falta: _simulador.falta,
                    metas: widget.carteira.metas,
                    semLimite:
                        cartao != null &&
                        !_simulador.temLimite(cartao, centavos),
                  ),
                  if (_simulador.falta case final falta?) ...[
                    BotaoDoQueFalta(
                      widget.carteira,
                      falta,
                      aoInformar: () => setState(
                        () => _simulador = widget.carteira.simulador(relogio()),
                      ),
                    ),
                  ] else ...[
                    const SizedBox(height: 12),
                    _Meses(resultado),
                  ],
                  if (_espera(cartao, resultado) case final dica?)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.schedule_rounded,
                            size: 18,
                            color: Cores.de(context).entrada,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(dica, style: letra(context, 14)),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 0, // a pílula já traz a folga do toque
                    alignment: WrapAlignment.center,
                    children: [
                      Pilula(
                        _vezes == 1
                            ? 'À vista'
                            : centavos < _vezes
                            ? '${_vezes}x'
                            : descreverParcelas(centavos, _vezes),
                        rotulo:
                            'Parcelas: ${_vezes == 1 ? 'À vista' : '${_vezes}x'}',
                        aberta: _aberto == _Aberto.parcelas,
                        aoTocar: () => _alternar(_Aberto.parcelas),
                      ),
                      if (cartoes.isNotEmpty)
                        Pilula(
                          cartao == null
                              ? semCartaoCurto
                              : '${cartao.nome} · ${_simulador.prazo(cartao)} dias',
                          rotulo: cartao == null
                              ? 'Pagamento: $pagoNaHora'
                              : 'Pagamento: ${cartao.nome}, vence em ${_simulador.prazo(cartao)} dias',
                          icone: cartao == null
                              ? Icons.payments_rounded
                              : Icons.credit_card_rounded,
                          aberta: _aberto == _Aberto.pagamento,
                          aoTocar: () => _alternar(_Aberto.pagamento),
                        ),
                      if (resultado.veredito == Veredito.naoCabe)
                        if (resultado.vezesQueCabem case final v?)
                          Pilula(
                            'Em ${v}x cabe',
                            icone: Icons.auto_awesome_rounded,
                            aberta: true,
                            aoTocar: () => setState(() => _vezes = v),
                          ),
                    ],
                  ),
                ],
              ),
            ),
            AnimatedSize(
              duration: duracao(context, 240),
              curve: curvaSaida,
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: switch (_aberto) {
                  _Aberto.teclado => Teclado(
                    aoDigitar: digitar,
                    aoVoltar: voltar,
                    aoLimpar: () => voltar(tudo: true),
                  ),
                  _Aberto.parcelas => Grade<int>(
                    opcoes: [
                      (1, 'À vista'),
                      for (var v = 2; v <= Simulador.maximoDeVezes; v++)
                        (v, '${v}x'),
                    ],
                    atual: _vezes,
                    aoEscolher: (v) => setState(() {
                      _vezes = v;
                      erros = 0;
                      _aberto = _Aberto.teclado;
                    }),
                  ),
                  _Aberto.pagamento => EscolhaDePagamento(
                    cartoes: cartoes,
                    atual: cartao?.codigo,
                    aoEscolher: (c) => setState(() {
                      _cartao = c;
                      _escolheu = true;
                      _aberto = _Aberto.teclado;
                    }),
                  ),
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// A resposta em uma frase, e o motivo embaixo.
class _Resposta extends StatelessWidget {
  final Simulacao r;
  final int centavos, vezes;
  final Falta? falta;
  final bool semLimite;
  final List<Meta> metas;
  const _Resposta(
    this.r, {
    required this.centavos,
    required this.vezes,
    required this.falta,
    required this.semLimite,
    required this.metas,
  });

  String _mes(DateTime m) => m.year == relogio().year || r.meses.length <= 12
      ? nomeDoMes(m)
      : '${nomeDoMes(m)} de ${m.year}';

  String get _titulo {
    if (centavos == 0) return 'Digite o valor e veja se cabe';
    if (semLimite) return 'Passa do limite do cartão';
    return switch (r.veredito) {
      Veredito.naoSei => 'Ainda não sei dizer',
      Veredito.cabe => 'Cabe',
      Veredito.aperta => 'Cabe, mas aperta em ${_mes(r.mes)}',
      Veredito.naoCabe when r.jaFaltava =>
        'Já falta dinheiro em ${_mes(r.mes)}, mesmo sem ela',
      Veredito.naoCabe =>
        'Não cabe: faltam ${formatarDinheiro(-r.sobra)} em ${_mes(r.mes)}',
    };
  }

  String get _motivo {
    if (centavos == 0) {
      return 'Conto suas contas, faturas, metas e o que você costuma gastar.';
    }
    if (r.veredito == Veredito.naoSei) return explicarFalta(falta!);
    if (r.veredito != Veredito.naoCabe) {
      return 'No mês mais apertado, ${_mes(r.mes)}, ainda sobram ${formatarDinheiro(r.sobra).replaceAll(' ', '\u00a0')}.';
    }
    final com = metas.where((m) => m.porMes(relogio()) != null).toList();
    final atraso = '${r.atraso} ${r.atraso == 1 ? 'mês' : 'meses'}';
    return [
      if (falta != null)
        'E isso sem contar o que você gasta no dia a dia.'
      else if (r.vezesQueCabem == null)
        r.quandoCabe == null
            ? 'Nem em 12x. Melhor esperar.'
            : 'Se esperar, caberia em ${nomeDoMes(r.quandoCabe!)}${r.quandoCabe!.year == relogio().year ? '' : ' de ${r.quandoCabe!.year}'}.',
      if (r.atraso > 0)
        com.length == 1
            ? 'Assim, "${com.single.nome}" atrasa $atraso.'
            : 'Assim, suas metas atrasam $atraso.',
      if (r.vezesQueCabem != null && r.atraso == 0) 'Dividindo mais, dá certo.',
    ].join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final naoCabe = semLimite || r.veredito == Veredito.naoCabe;
    final (
      icone,
      cor,
    ) = centavos == 0 || r.veredito == Veredito.naoSei && !semLimite
        ? (Icons.help_rounded, cores.tintaSuave)
        : naoCabe
        ? (Icons.cancel_rounded, cores.gasto)
        : r.veredito == Veredito.aperta
        ? (Icons.error_rounded, _ambar)
        : (Icons.check_circle_rounded, cores.entrada);
    return Semantics(
      liveRegion: true,
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedSwitcher(
                duration: duracao(context, 180),
                child: Icon(icone, key: ValueKey(icone), size: 22, color: cor),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(_titulo, style: letra(context, 17, peso: 800)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          // Altura fixa: a tela não pula enquanto a pessoa digita.
          ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: MediaQuery.textScalerOf(context).scale(38),
            ),
            child: Text(
              _motivo,
              textAlign: TextAlign.center,
              style: letra(context, 13, suave: true).copyWith(height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

// O que sobra no fim de cada mês. Atrás, apagado, como seria sem a compra.
class _Meses extends StatelessWidget {
  static const _altura = 64.0;
  final Simulacao r;
  const _Meses(this.r);

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final maior = r.meses.fold(
      1,
      (m, x) => max(m, max(x.antes.abs(), x.depois.abs())),
    );
    double altura(int v) => max(4, v.abs() / maior * _altura);

    Widget barra(int valor, Color cor) => AnimatedContainer(
      duration: duracao(context, 240),
      curve: curvaSaida,
      height: altura(valor),
      decoration: BoxDecoration(
        color: cor,
        borderRadius: BorderRadius.circular(6),
      ),
    );

    return Semantics(
      label: 'Quanto sobra no fim de cada mês com esta compra',
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
        decoration: BoxDecoration(
          color: cores.relevo,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: r.meses.length > 6 ? 4 : 8,
          children: [
            for (final (n, m) in r.meses.indexed)
              Expanded(
                child: Semantics(
                  label:
                      '${nomeDoMes(m.mes)}: ${m.depois < 0 ? 'faltam' : 'sobram'} ${formatarDinheiro(m.depois.abs())}',
                  excludeSemantics: true,
                  child: Column(
                    children: [
                      if (r.meses.length <= 6)
                        FittedBox(
                          child: Text(
                            formatarInteiro(m.depois),
                            style: letra(
                              context,
                              12,
                              peso: 700,
                              suave: n != r.pior,
                              cor: m.depois < 0 ? cores.gasto : null,
                            ),
                          ),
                        ),
                      const SizedBox(height: 4),
                      SizedBox(
                        height: _altura,
                        child: Stack(
                          alignment: Alignment.bottomCenter,
                          children: [
                            barra(
                              max(0, m.antes),
                              cores.tintaSuave.withValues(alpha: 0.22),
                            ),
                            barra(
                              m.depois,
                              m.depois < 0
                                  ? cores.gasto
                                  : n == r.pior && r.veredito == Veredito.aperta
                                  ? _ambar
                                  : cores.entrada,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        r.meses.length > 6
                            ? nomeDoMes(m.mes)[0].toUpperCase()
                            : mesCurto(m.mes),
                        maxLines: 1,
                        style: letra(context, 12, suave: true),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ------------------------- O QUE FALTA SABER -------------------------

String explicarFalta(Falta falta) => switch (falta) {
  Falta.saldo => 'Falta saber quanto você tem no banco hoje.',
  Falta.gasto =>
    'Falta saber quanto você gasta por mês com mercado, transporte e lazer.',
};

// Resolve na hora o que falta para a previsão valer.
class BotaoDoQueFalta extends StatelessWidget {
  final Carteira carteira;
  final Falta falta;
  final VoidCallback? aoInformar;
  const BotaoDoQueFalta(
    this.carteira,
    this.falta, {
    super.key,
    this.aoInformar,
  });

  @override
  Widget build(BuildContext context) => Pilula(
    falta == Falta.saldo
        ? 'Informar quanto tenho no banco'
        : 'Informar quanto gasto por mês',
    aberta: true,
    aoTocar: () async {
      await subirPorCima<void>(
        context,
        falta == Falta.saldo ? FolhaSaldo(carteira) : FolhaGasto(carteira),
      );
      aoInformar?.call();
    },
  );
}

// "Mais ou menos" já serve: com três meses anotados, vale a média de verdade.
class FolhaGasto extends StatefulWidget {
  final Carteira carteira;
  const FolhaGasto(this.carteira, {super.key});

  @override
  State<FolhaGasto> createState() => _FolhaGastoState();
}

class _FolhaGastoState extends State<FolhaGasto> with DigitaValor {
  @override
  void initState() {
    super.initState();
    centavos = widget.carteira.gastoPorMes ?? 0;
  }

  void _salvar() {
    if (centavos == 0) return recusar();
    widget.carteira.informarGasto(centavos);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    onKeyEvent: tecla,
    child: Folha(
      rodape: BotaoPrincipal('Salvar', aoTocar: _salvar),
      child: Column(
        children: [
          const TopoDaFolha(
            centro: TituloDaFolha('Quanto você gasta por mês?'),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
            child: Text(
              'Mais ou menos: mercado, transporte, lazer. Contas fixas, como o aluguel, ficam de fora.',
              textAlign: TextAlign.center,
              style: letra(context, 14, suave: true).copyWith(height: 1.45),
            ),
          ),
          const SizedBox(height: 8),
          ValorGrande(centavos: centavos, erros: erros),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Teclado(
              aoDigitar: digitar,
              aoVoltar: voltar,
              aoLimpar: () => voltar(tudo: true),
            ),
          ),
        ],
      ),
    ),
  );
}

// ----------------------------- POR QUÊ? ------------------------------

// Cada linha da conta do "livre para gastar hoje". Nada de número mágico.
class FolhaLivre extends StatelessWidget {
  final Carteira carteira;
  const FolhaLivre(this.carteira, {super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: carteira,
    builder: (context, _) {
      final hoje = relogio();
      final simulador = carteira.simulador(hoje);
      final l = simulador.livre;
      final temRenda = simulador.panorama.fixas.any((f) => f.ehEntrada);
      final porMes = simulador.diaADia;
      final fim = '${diasNoMes(l.mes)} de ${mesCurto(l.mes)}';

      Widget linha(String nome, String valor, {bool forte = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            Expanded(
              child: Text(
                nome,
                style: letra(context, 15, peso: forte ? 800 : 600),
              ),
            ),
            const SizedBox(width: 12),
            Text(valor, style: letra(context, 15, peso: forte ? 800 : 700)),
          ],
        ),
      );
      Widget? parte(String nome, int valor, {bool soma = false}) => valor == 0
          ? null
          : linha(nome, '${soma ? '+' : '−'} ${formatarDinheiro(valor)}');

      return Folha(
        child: Column(
          children: [
            const TopoDaFolha(centro: TituloDaFolha('Por que esse valor?')),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'O mês mais apertado é ${nomeDoMes(l.mes)}. O dinheiro precisa durar até o fim dele, então dividi o que sobra pelos dias até lá.',
                    style: letra(
                      context,
                      14,
                      suave: true,
                    ).copyWith(height: 1.45),
                  ),
                  const SizedBox(height: 10),
                  linha(
                    l.gastoHoje > 0 ? 'Na conta, antes de hoje' : 'Na conta',
                    formatarDinheiro(l.naConta),
                  ),
                  ?parte('Ainda vai entrar', l.entradas, soma: true),
                  ?parte('Contas para pagar', l.contas),
                  ?parte('Faturas dos cartões', l.faturas),
                  ?parte('Separado para as metas', l.metas),
                  linha(
                    'Sobra até $fim',
                    formatarDinheiro(l.total),
                    forte: true,
                  ),
                  Divider(color: Cores.de(context).linha, height: 12),
                  linha('Dividido por', '${l.dias} dias'),
                  ?parte('Já gastou hoje', l.gastoHoje),
                  linha(
                    'Livre para hoje',
                    formatarDinheiro(l.hoje),
                    forte: true,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    [
                      if (!temRenda)
                        'Seu salário não está nas contas fixas, então não entrou aqui. Cadastre na aba Contas, em Contas fixas.',
                      if (porMes != null && porMes > 0)
                        'Você costuma gastar ${formatarDinheiro(porMes ~/ 30)} por dia.',
                      if (carteira.metas.isEmpty)
                        'Quer proteger uma parte do dinheiro? Crie uma meta, e ela sai desta conta.',
                    ].join(' '),
                    style: letra(
                      context,
                      13,
                      suave: true,
                    ).copyWith(height: 1.45),
                  ),
                  const SizedBox(height: 16),
                  BotaoPrincipal(
                    'Meu saldo no banco é outro',
                    discreto: true,
                    aoTocar: () =>
                        subirPorCima<void>(context, FolhaSaldo(carteira)),
                  ),
                  if (carteira.gastoPorMes != null) ...[
                    const SizedBox(height: 8),
                    BotaoPrincipal(
                      'Mudar quanto gasto por mês',
                      discreto: true,
                      aoTocar: () =>
                          subirPorCima<void>(context, FolhaGasto(carteira)),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

// Digita o saldo que o banco mostra; o Fold lança a diferença lá no começo.
class FolhaSaldo extends StatefulWidget {
  final Carteira carteira;
  final Lado lado;
  // Depois de importar: o saldo que o app manteve, para ela confirmar.
  final int? continua;
  const FolhaSaldo(
    this.carteira, {
    super.key,
    this.lado = Lado.pessoal,
    this.continua,
  });

  @override
  State<FolhaSaldo> createState() => _FolhaSaldoState();
}

class _FolhaSaldoState extends State<FolhaSaldo> with DigitaValor {
  bool _devendo = false;
  late bool _digitar = widget.continua == null;
  int? _certo; // o que ela disse que tem; daqui em diante, só as perguntas

  // O que devia ter caído e não foi marcado, uma pergunta para cada conta. Se
  // já caiu, está dentro do saldo que ela informou: contar outra vez liberaria
  // um dinheiro que não existe.
  late final _perguntas = () {
    final porFixa = <String, List<Compromisso>>{};
    for (final c
        in widget.carteira.panorama(relogio(), widget.lado).entradasVencidas) {
      (porFixa[c.fixa!.codigo] ??= []).add(c);
    }
    return porFixa.values.toList();
  }();
  final _cairam = <Compromisso>[];

  void _acertar(int valor) {
    _certo = valor;
    if (_perguntas.isNotEmpty) return setState(() {});
    widget.carteira
      ..guardarTodos([for (final c in _cairam) c.fixa!.em(c.mes)])
      ..acertarSaldo(valor, relogio(), widget.lado)
      ..conferirSaldo(relogio(), widget.lado);
    Navigator.pop(context);
  }

  void _responder(Iterable<Compromisso> cairam) {
    _cairam.addAll(cairam);
    _perguntas.removeAt(0);
    _acertar(_certo!);
  }

  @override
  Widget build(BuildContext context) => _certo != null && _perguntas.isNotEmpty
      ? _jaCaiu(_perguntas.first)
      : _digitar
      ? _teclado()
      : _continua(widget.continua!);

  Widget _pergunta({
    required String titulo,
    required String texto,
    required String valor,
    required List<Widget> botoes,
  }) => Folha(
    child: Column(
      children: [
        TopoDaFolha(centro: TituloDaFolha(titulo)),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              Text(
                valor,
                textAlign: TextAlign.center,
                style: letra(context, 32, peso: 800),
              ),
              Text(
                texto,
                textAlign: TextAlign.center,
                style: letra(context, 15, suave: true).copyWith(height: 1.45),
              ),
              const SizedBox(height: 8),
              ...botoes,
            ],
          ),
        ),
      ],
    ),
  );

  Widget _continua(int saldo) => _pergunta(
    titulo: 'Seu saldo mudou?',
    valor: formatarDinheiro(saldo),
    texto: widget.lado == Lado.trabalho
        ? 'O que você trouxe é do passado, então o saldo de ${widget.carteira.nomeDoTrabalho} continua este. Está certo?'
        : 'O que você trouxe é do passado, então seu saldo de hoje continua este. Está certo?',
    botoes: [
      BotaoPrincipal('Sim, continua', aoTocar: () => _acertar(saldo)),
      BotaoPrincipal(
        'Não, é outro valor',
        discreto: true,
        aoTocar: () => setState(() => _digitar = true),
      ),
    ],
  );

  Widget _jaCaiu(List<Compromisso> quais) {
    final nome = quais.first.titulo;
    final dia = quais.last.vencimento;
    final varios = quais.length > 1;
    return _pergunta(
      titulo: 'Já caiu na conta?',
      valor: formatarDinheiro(quais.fold(0, (s, c) => s + c.centavos)),
      texto: varios
          ? '"$nome" de ${nomeDoMes(quais.first.mes)} a ${nomeDoMes(quais.last.mes)} não está marcado como recebido. Esse dinheiro já está no saldo que você informou?'
          : '"$nome" era para ${dia.day} de ${nomeDoMes(dia)} e não está marcado como recebido. Esse dinheiro já está no saldo que você informou?',
      botoes: [
        BotaoPrincipal('Já caiu', aoTocar: () => _responder(quais)),
        if (varios)
          BotaoPrincipal(
            'Falta só o de ${nomeDoMes(quais.last.mes)}',
            discreto: true,
            aoTocar: () => _responder(quais.take(quais.length - 1)),
          ),
        BotaoPrincipal(
          'Ainda não',
          discreto: true,
          aoTocar: () => _responder(const []),
        ),
      ],
    );
  }

  Widget _teclado() => Focus(
    autofocus: true,
    onKeyEvent: tecla,
    child: Folha(
      rodape: BotaoPrincipal(
        'Acertar',
        rotulo: 'Acertar saldo',
        aoTocar: () => _acertar(_devendo ? -centavos : centavos),
      ),
      child: Column(
        children: [
          const TopoDaFolha(centro: TituloDaFolha('Acertar o saldo')),
          const SizedBox(height: 16),
          Text(
            widget.lado == Lado.trabalho
                ? 'Quanto há hoje em ${widget.carteira.nomeDoTrabalho}?'
                : widget.carteira.temTrabalho
                ? 'Quanto há hoje nas suas contas pessoais?'
                : 'Quanto o banco mostra agora, somando suas contas?',
            textAlign: TextAlign.center,
            style: letra(context, 14, suave: true),
          ),
          ValorGrande(centavos: centavos, erros: erros),
          SizedBox(
            width: 240,
            child: Alternador(
              opcoes: const ['Tenho', 'Estou devendo'],
              atual: _devendo ? 1 : 0,
              aoMudar: (i) => setState(() => _devendo = i == 1),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Teclado(
              aoDigitar: digitar,
              aoVoltar: voltar,
              aoLimpar: () => voltar(tudo: true),
            ),
          ),
        ],
      ),
    ),
  );
}

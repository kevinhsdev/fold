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
  late final _simulador = widget.carteira.simulador(DateTime.now());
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
        depois.veredito != Veredito.naoCabe;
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
                    aprendendo: _simulador.diaADia == null,
                    metas: widget.carteira.metas,
                    semLimite:
                        cartao != null &&
                        !_simulador.temLimite(cartao, centavos),
                  ),
                  const SizedBox(height: 12),
                  _Meses(resultado),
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
                    runSpacing: 8,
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
                              ? 'Da conta'
                              : '${cartao.nome} · ${_simulador.prazo(cartao)} dias',
                          rotulo: cartao == null
                              ? 'Pagamento: da conta'
                              : 'Pagamento: ${cartao.nome}, vence em ${_simulador.prazo(cartao)} dias',
                          icone: cartao == null
                              ? Icons.account_balance_rounded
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
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: BotaoPrincipal(
                'Comprei, pode lançar',
                rotulo: 'Comprei',
                discreto: centavos == 0,
                aoTocar: _comprar,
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
  final bool aprendendo, semLimite;
  final List<Meta> metas;
  const _Resposta(
    this.r, {
    required this.centavos,
    required this.vezes,
    required this.aprendendo,
    required this.semLimite,
    required this.metas,
  });

  String _mes(DateTime m) =>
      m.year == DateTime.now().year || r.meses.length <= 12
      ? nomeDoMes(m)
      : '${nomeDoMes(m)} de ${m.year}';

  String get _titulo {
    if (centavos == 0) return 'Digite o valor e veja se cabe';
    if (semLimite) return 'Passa do limite do cartão';
    return switch (r.veredito) {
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
      return aprendendo
          ? 'Por enquanto conto só as contas marcadas. Com um mês completo de gastos, conto também o seu dia a dia.'
          : 'Já conto suas contas, faturas, metas e o que você costuma gastar.';
    }
    if (r.veredito != Veredito.naoCabe) {
      return 'No mês mais apertado, ${_mes(r.mes)}, ainda sobram ${formatarDinheiro(r.sobra).replaceAll(' ', '\u00a0')}.';
    }
    final com = metas.where((m) => m.porMes(DateTime.now()) != null).toList();
    final atraso = '${r.atraso} ${r.atraso == 1 ? 'mês' : 'meses'}';
    return [
      if (r.vezesQueCabem == null)
        r.quandoCabe == null
            ? 'Nem em 12x. Melhor esperar.'
            : 'Se esperar, caberia em ${nomeDoMes(r.quandoCabe!)}${r.quandoCabe!.year == DateTime.now().year ? '' : ' de ${r.quandoCabe!.year}'}.',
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
    final (icone, cor) = centavos == 0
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

// ----------------------------- POR QUÊ? ------------------------------

// Cada linha da conta do "livre para gastar hoje". Nada de número mágico.
class FolhaLivre extends StatelessWidget {
  final Carteira carteira;
  const FolhaLivre(this.carteira, {super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: carteira,
    builder: (context, _) {
      final hoje = DateTime.now();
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
                        'Seu salário não está nas contas fixas, então não entrou aqui. Cadastre em Contas.',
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
  const FolhaSaldo(this.carteira, {super.key, this.lado = Lado.pessoal});

  @override
  State<FolhaSaldo> createState() => _FolhaSaldoState();
}

class _FolhaSaldoState extends State<FolhaSaldo> with DigitaValor {
  bool _devendo = false;

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    onKeyEvent: tecla,
    child: Folha(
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
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: BotaoPrincipal(
              'Acertar',
              rotulo: 'Acertar saldo',
              aoTocar: () {
                widget.carteira.acertarSaldo(
                  _devendo ? -centavos : centavos,
                  DateTime.now(),
                  // Sem separar, tudo é da pessoa.
                  widget.lado,
                );
                Navigator.pop(context);
              },
            ),
          ),
        ],
      ),
    ),
  );
}

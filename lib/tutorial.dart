// =====================================================================
// tutorial.dart: escurece a tela, acende uma parte por vez e explica. As
// partes se apresentam sozinhas: quem quer ser explicado veste um Marco.
// =====================================================================

import 'package:material_ui/material_ui.dart';
import 'componentes.dart';
import 'tema.dart';

class Marco extends StatefulWidget {
  final String nome;
  final bool pronto; // a pessoa já fez o que o passo pede aqui?
  final Widget child;
  const Marco(this.nome, {super.key, this.pronto = false, required this.child});

  static final Map<String, _MarcoState> _todos = {};
  static BuildContext? de(String nome) => _todos[nome]?.context;
  static bool visto(String nome) => _todos.containsKey(nome);
  static bool estaPronto(String nome) => _todos[nome]?.widget.pronto ?? false;

  @override
  State<Marco> createState() => _MarcoState();
}

class _MarcoState extends State<Marco> {
  @override
  void initState() {
    super.initState();
    Marco._todos[widget.nome] = this;
  }

  @override
  void didUpdateWidget(Marco antigo) {
    super.didUpdateWidget(antigo);
    if (antigo.nome == widget.nome) return;
    if (Marco._todos[antigo.nome] == this) Marco._todos.remove(antigo.nome);
    Marco._todos[widget.nome] = this;
  }

  @override
  void dispose() {
    if (Marco._todos[widget.nome] == this) Marco._todos.remove(widget.nome);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class Passo {
  final String titulo, texto;
  final List<String> alvos; // sem nenhum, a explicação fica no meio da tela
  final List<(IconData, String, String)> itens;
  final int? aba;
  final bool tocar; // o dedo passa pelo destaque
  final bool exige; // só segue quando o primeiro alvo estiver pronto
  final bool Function()? feito; // segue sozinho quando a pessoa faz
  final bool naFolha; // acontece dentro do lançamento
  final String botao;
  const Passo(
    this.titulo,
    this.texto, {
    this.alvos = const [],
    this.itens = const [],
    this.aba,
    this.tocar = false,
    this.exige = false,
    this.feito,
    this.naFolha = false,
    this.botao = 'Próximo',
  });
}

class Tutorial extends StatefulWidget {
  final List<Passo> passos;
  final ValueChanged<int> aoMudarAba;
  final VoidCallback aoTerminar;
  const Tutorial(
    this.passos, {
    super.key,
    required this.aoMudarAba,
    required this.aoTerminar,
  });

  @override
  State<Tutorial> createState() => _TutorialState();
}

class _TutorialState extends State<Tutorial>
    with SingleTickerProviderStateMixin {
  late final _luz = AnimationController(vsync: this);
  int _atual = 0;
  bool _pronto = false;
  List<Rect> _alvos = []; // onde o destaque está agora
  Rect? _antes; // de onde ele veio
  Passo get _passo => widget.passos[_atual];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _ir(0);
    });
    WidgetsBinding.instance.addPostFrameCallback(_olhar);
  }

  @override
  void dispose() {
    _luz.dispose();
    super.dispose();
  }

  void _ir(int n) {
    if (n >= widget.passos.length) return widget.aoTerminar();
    _antes = _alvos.firstOrNull;
    setState(() => _atual = n);
    if (_passo.aba case final aba?) widget.aoMudarAba(aba);
    _luz
      ..duration = duracao(context, 420)
      ..forward(from: 0);
    WidgetsBinding.instance.addPostFrameCallback((_) => _trazerParaVista(n));
  }

  // As listas só montam o que está perto da vista: rola até o alvo existir.
  Future<void> _trazerParaVista(int n) async {
    final nome = _passo.alvos.firstOrNull;
    if (nome == null || !mounted) return;
    if (!Marco.visto(nome) && _passo.aba != null) {
      final lista = _listaDe(Marco.de('tela-${_passo.aba}'));
      for (var y = 0.0; lista != null && !Marco.visto(nome); y += 300) {
        if (y > lista.maxScrollExtent + 300) break;
        lista.jumpTo(y.clamp(0, lista.maxScrollExtent));
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted || _atual != n) return;
      }
    }
    // A lista só descobre o próprio tamanho conforme rola, e pode parar antes
    // do alvo: insiste até ele não sair mais do lugar.
    for (Rect? antes; mounted && _atual == n;) {
      final alvo = Marco.de(nome);
      final area = _areaDe(nome);
      if (alvo == null || area == null || area == antes) return;
      antes = area;
      final alto = area.height > MediaQuery.sizeOf(context).height * 0.5;
      await Scrollable.ensureVisible(
        alvo,
        alignment: alto ? 0 : 0.2,
        duration: duracao(context, 320),
        curve: curvaSaida,
      );
      await WidgetsBinding.instance.endOfFrame;
    }
  }

  ScrollPosition? _listaDe(BuildContext? tela) {
    ScrollPosition? achada;
    void olhar(Element e) {
      if (achada != null) return;
      if (e is StatefulElement && e.state is ScrollableState) {
        final p = (e.state as ScrollableState).position;
        if (p.axis == Axis.vertical) achada = p;
      }
      e.visitChildElements(olhar);
    }

    tela?.visitChildElements(olhar);
    return achada;
  }

  // Depois de cada quadro que o app desenha: o alvo andou? O passo foi feito?
  // Com a tela parada não há quadro, então isto não gasta nada.
  void _olhar(Duration _) {
    if (!mounted) return;
    final passo = _passo;
    if (passo.feito?.call() ?? false) {
      _ir(_atual + 1);
    } else if (passo.naFolha && !Marco.visto('salvar')) {
      // Fechou a folha no meio: volta para o passo que a abre.
      _ir(widget.passos.lastIndexWhere((p) => !p.naFolha, _atual));
    }
    final alvos = [
      for (final nome in _passo.alvos)
        if (_areaDe(nome) case final area?) area,
    ];
    final pronto =
        !_passo.exige || Marco.estaPronto(_passo.alvos.firstOrNull ?? '');
    if (pronto != _pronto || !_iguais(alvos, _alvos)) {
      setState(() {
        _pronto = pronto;
        _alvos = alvos;
      });
    }
    WidgetsBinding.instance.addPostFrameCallback(_olhar);
  }

  bool _iguais(List<Rect> a, List<Rect> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if ((a[i].topLeft - b[i].topLeft).distance > 0.5 ||
          (a[i].bottomRight - b[i].bottomRight).distance > 0.5) {
        return false;
      }
    }
    return true;
  }

  Rect? _areaDe(String nome) {
    final caixa = Marco.de(nome)?.findRenderObject();
    final minha = context.findRenderObject();
    if (caixa is! RenderBox || !caixa.attached || !caixa.hasSize) return null;
    final tela = MediaQuery.sizeOf(context);
    final area = MatrixUtils.transformRect(
      caixa.getTransformTo(minha),
      Offset.zero & caixa.size,
    ).inflate(8);
    // Alvo maior que a tela: acende só o começo, para sobrar onde explicar.
    final topo = area.top.clamp(4.0, tela.height);
    return Rect.fromLTRB(
      area.left.clamp(4.0, tela.width),
      topo,
      area.right.clamp(0.0, tela.width - 4),
      area.bottom.clamp(topo, topo + tela.height * 0.52),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tela = MediaQuery.sizeOf(context);
    // Na tela de fora do Z Flip não cabe explicação: espera abrir.
    if (tela.width < 480 && tela.height < 480) return const SizedBox.shrink();
    return Material(
      type: MaterialType.transparency,
      child: AnimatedBuilder(
        animation: _luz,
        builder: (context, _) {
          final t = curvaFolha.transform(_luz.value);
          final furos = [
            for (final alvo in _alvos)
              Rect.lerp(_antes ?? alvo.inflate(40), alvo, t)!,
          ];
          return Stack(
            children: [
              // Fora do destaque nada responde; dentro, só quando é para tocar.
              Positioned.fill(
                child: ClipPath(
                  clipper: _Fora(_passo.tocar ? furos : const []),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {},
                    onVerticalDragStart: (_) {},
                    onHorizontalDragStart: (_) {},
                    excludeFromSemantics: true,
                  ),
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _Sombra(furos, tocar: _passo.tocar),
                  ),
                ),
              ),
              _explicacao(context, t),
            ],
          );
        },
      ),
    );
  }

  // A explicação vai para o maior espaço livre em volta dos destaques.
  Widget _explicacao(BuildContext context, double t) {
    final tela = MediaQuery.sizeOf(context);
    final margem = MediaQuery.paddingOf(context);
    final (cima, baixo) = (margem.top + 12, tela.height - margem.bottom - 12);
    final ordem = [..._alvos]..sort((a, b) => a.top.compareTo(b.top));
    var (inicio, fim) = (cima, baixo);
    var alinhar = Alignment.center;
    if (ordem.isNotEmpty) {
      final vaos = [
        (cima, ordem.first.top - 12, Alignment.bottomCenter),
        for (var i = 1; i < ordem.length; i++)
          (ordem[i - 1].bottom + 12, ordem[i].top - 12, Alignment.center),
        (ordem.last.bottom + 12, baixo, Alignment.topCenter),
      ]..sort((a, b) => (b.$2 - b.$1).compareTo(a.$2 - a.$1));
      (inicio, fim, alinhar) = vaos.first;
      // Em tela larga, a explicação acompanha o alvo para o lado dele.
      final sobra = tela.width - 32 - 400;
      if (sobra > 0) {
        final x = (ordem.first.center.dx - 216) / sobra * 2 - 1;
        alinhar = Alignment(x.clamp(-1.0, 1.0), alinhar.y);
      }
    }
    return Positioned(
      left: 16,
      right: 16,
      top: inicio,
      height: (fim - inicio).clamp(0, tela.height),
      child: Align(
        alignment: alinhar,
        child: Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 10 * (1 - t)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: _balao(context),
            ),
          ),
        ),
      ),
    );
  }

  Widget _balao(BuildContext context) {
    final cores = Cores.de(context);
    final passo = _passo;
    final fim = _atual == widget.passos.length - 1;
    return Container(
      decoration: BoxDecoration(
        color: cores == Cores.escuro ? cores.relevo : cores.superficie,
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          BoxShadow(
            color: Color(0x40000000),
            blurRadius: 30,
            offset: Offset(0, 12),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Semantics(
                key: ValueKey(_atual),
                liveRegion: true,
                container: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(passo.titulo, style: letra(context, 18, peso: 800)),
                    const SizedBox(height: 4),
                    Text(
                      passo.texto,
                      style: letra(
                        context,
                        15,
                        peso: 500,
                      ).copyWith(height: 1.4),
                    ),
                    for (final (icone, nome, texto) in passo.itens)
                      Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(icone, size: 22, color: cores.entrada),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    nome,
                                    style: letra(context, 15, peso: 800),
                                  ),
                                  Text(
                                    texto,
                                    style: letra(
                                      context,
                                      14,
                                      peso: 500,
                                      suave: true,
                                    ).copyWith(height: 1.4),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Text(
                  '${_atual + 1} de ${widget.passos.length}',
                  style: letra(context, 13, suave: true),
                ),
                const SizedBox(width: 4),
                if (!fim)
                  Toque(
                    aoTocar: widget.aoTerminar,
                    rotulo: 'Pular tutorial',
                    raio: 22,
                    child: Container(
                      height: 44,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Text(
                        'Pular',
                        style: letra(context, 13, suave: true),
                      ),
                    ),
                  ),
                const Spacer(),
                if (passo.feito != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(
                      'Toque no destaque',
                      style: letra(context, 13, peso: 700, cor: cores.entrada),
                    ),
                  )
                else if (!_pronto)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(
                      'Toque nos números',
                      style: letra(context, 13, peso: 700, cor: cores.entrada),
                    ),
                  )
                else
                  Toque(
                    aoTocar: () => _ir(_atual + 1),
                    rotulo: passo.botao,
                    raio: 22,
                    child: Container(
                      height: 44,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      decoration: BoxDecoration(
                        color: cores.tinta,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Text(
                        passo.botao,
                        style: letra(context, 14, peso: 700, cor: cores.fundo),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Path _semFuros(Size s, List<Rect> furos) {
  final caminho = Path()
    ..fillType = PathFillType.evenOdd
    ..addRect(Offset.zero & s);
  for (final f in furos) {
    caminho.addRRect(RRect.fromRectAndRadius(f, const Radius.circular(26)));
  }
  return caminho;
}

class _Fora extends CustomClipper<Path> {
  final List<Rect> furos;
  const _Fora(this.furos);

  @override
  Path getClip(Size size) => _semFuros(size, furos);
  @override
  bool shouldReclip(_Fora antigo) => true;
}

class _Sombra extends CustomPainter {
  final List<Rect> furos;
  final bool tocar;
  const _Sombra(this.furos, {required this.tocar});

  @override
  void paint(Canvas tela, Size s) {
    tela.drawPath(
      _semFuros(s, furos),
      Paint()..color = const Color(0xB3000000),
    );
    final borda = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = tocar ? 3 : 1.5
      ..color = tocar ? const Color(0xFF5DD69B) : const Color(0x66FFFFFF);
    for (final f in furos) {
      tela.drawRRect(
        RRect.fromRectAndRadius(f, const Radius.circular(26)),
        borda,
      );
    }
  }

  @override
  bool shouldRepaint(_Sombra antigo) => true;
}

// O caminho de quem abre o app para entender o próprio dinheiro: primeiro
// quanto dá para gastar, depois lançar, conferir, planejar e guardar.
List<Passo> passosDoFold({required bool Function() lancou}) => [
  const Passo(
    'Vamos dar uma volta',
    'São uns três minutos. Os números que você vai ver são de mentira, então pode mexer sem medo: os seus dados ficam intocados.',
    aba: 0,
    botao: 'Vamos',
  ),
  const Passo(
    'Olhe aqui primeiro',
    'É quanto você pode gastar hoje sem faltar para as contas e faturas que ainda vão vencer. Todo dia ele se refaz sozinho.',
    alvos: ['livre'],
    aba: 0,
  ),
  Passo(
    'Agora, um gasto de exemplo',
    'Comprou algo? É sempre neste botão. Toque nele.',
    alvos: const ['mais'],
    aba: 0,
    tocar: true,
    feito: () => Marco.visto('salvar'),
  ),
  const Passo(
    'Digite o valor',
    'Os dois últimos números são centavos. Para R\$ 30,00, digite 3000.',
    alvos: ['valor', 'teclado'],
    tocar: true,
    exige: true,
    naFolha: true,
  ),
  const Passo(
    'Com o que foi?',
    'Escolha o assunto do gasto. É assim que o Fold descobre para onde vai o seu dinheiro.',
    alvos: ['categoria'],
    tocar: true,
    naFolha: true,
  ),
  Passo(
    'De onde saiu?',
    'Todo gasto sai de algum lugar. Toque em Cartão para dizer de onde.',
    alvos: const ['cartao'],
    tocar: true,
    naFolha: true,
    feito: () => Marco.visto('pagamento'),
  ),
  Passo(
    'Escolha uma opção',
    'No cartão de crédito, a compra vai para a fatura certa. No dinheiro, Pix ou débito, sai na hora.',
    alvos: const ['pagamento'],
    tocar: true,
    naFolha: true,
    feito: () => Marco.estaPronto('cartao'),
  ),
  Passo(
    'Salve',
    'É só isso. Leva uns dez segundos por compra.',
    alvos: const ['salvar'],
    tocar: true,
    naFolha: true,
    feito: lancou,
  ),
  const Passo(
    'Está anotado',
    'Seu gasto entrou na lista do dia. Errou? Toque nele para corrigir ou apagar.',
    alvos: ['recem'],
    aba: 0,
  ),
  const Passo(
    'O mês em dois números',
    'Quanto entrou e quanto saiu. Se saiu mais do que entrou, algo precisa mudar no mês que vem.',
    alvos: ['mes'],
    aba: 0,
  ),
  const Passo(
    'Todos os seus cartões',
    'A aba Cartões junta todos os bancos. Passe o dedo ou toque em outro cartão, e a fatura dele aparece logo abaixo.',
    alvos: ['pilha'],
    aba: 1,
  ),
  const Passo(
    'As contas do mês',
    'Na aba Contas ficam as contas fixas e as faturas. Pagou uma? Toque no círculo ao lado dela: verde quer dizer que está em dia.',
    alvos: ['vencer'],
    aba: 2,
  ),
  const Passo(
    'Para onde foi o dinheiro',
    'A aba Análise separa os gastos por assunto. Procure a maior fatia: cortar um pouco ali vale mais do que cortar tudo no resto.',
    alvos: ['rosca'],
    aba: 3,
  ),
  const Passo(
    'Ponha um limite',
    'Escolha o máximo por mês para um assunto, e o Fold avisa antes de você passar.',
    alvos: ['limites'],
    aba: 3,
  ),
  const Passo(
    'Guarde com um motivo',
    'Em Metas, diga o que quer e até quando. O Fold calcula quanto separar por mês e já tira isso do livre para gastar.',
    alvos: ['metas'],
    aba: 4,
  ),
  const Passo(
    'Na dúvida, pergunte antes',
    'Vai comprar algo grande? Aqui você vê se cabe no bolso, à vista ou parcelado, antes de pagar.',
    alvos: ['ese'],
    aba: 0,
  ),
  const Passo(
    'Não quer digitar tudo?',
    'Traga o extrato do banco, a fatura ou a sua planilha por este botão.',
    alvos: ['importar'],
    aba: 0,
  ),
  const Passo(
    'Sua rotina',
    'Três hábitos bastam para ter o dinheiro na mão:',
    itens: [
      (
        Icons.today_rounded,
        'Todo dia',
        'Veja o livre para gastar e lance o que comprou.',
      ),
      (
        Icons.event_available_rounded,
        'Toda semana',
        'Abra Contas e marque o que já pagou.',
      ),
      (
        Icons.pie_chart_rounded,
        'No fim do mês',
        'Abra Análise, ache a maior fatia e ajuste um limite.',
      ),
    ],
    aba: 0,
    botao: 'Ir para o meu Fold',
  ),
];

// =====================================================================
// tutorial.dart: escurece a tela, acende uma parte por vez e explica. As
// partes se apresentam sozinhas: quem quer ser explicado veste um Marco.
// =====================================================================

import 'package:material_ui/material_ui.dart';
import 'carteira.dart';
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
  final VoidCallback aoTerminar, aoFecharFolha;
  const Tutorial(
    this.passos, {
    super.key,
    required this.aoMudarAba,
    required this.aoTerminar,
    required this.aoFecharFolha,
  });

  @override
  State<Tutorial> createState() => _TutorialState();
}

class _TutorialState extends State<Tutorial>
    with SingleTickerProviderStateMixin {
  late final _luz = AnimationController(vsync: this);
  int _atual = 0;
  bool _pronto = false;
  bool _jaFeito = false; // voltou a um passo que já tinha feito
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
    setState(() {
      _atual = n;
      _jaFeito = _passo.feito?.call() ?? false;
    });
    if (_passo.aba case final aba?) widget.aoMudarAba(aba);
    _luz
      ..duration = duracao(context, 420)
      ..forward(from: 0);
    WidgetsBinding.instance.addPostFrameCallback((_) => _trazerParaVista(n));
  }

  // Sair da folha para trás é fechá-la: quem percebe e volta o passo é _olhar.
  void _voltar() => _passo.naFolha && !widget.passos[_atual - 1].naFolha
      ? widget.aoFecharFolha()
      : _ir(_atual - 1);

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
    for (Rect? antes; _atual == n;) {
      if (!mounted) return;
      final alvo = Marco.de(nome);
      final area = _areaDe(nome);
      if (alvo == null || !alvo.mounted) return;
      if (area == null || area == antes) return;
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
    if (!_jaFeito && (passo.feito?.call() ?? false)) {
      _ir(_atual + 1);
    } else if (passo.naFolha && !Marco.visto('salvar')) {
      // Fechou a folha no meio: volta para o passo que a abre.
      _ir(widget.passos.lastIndexWhere((p) => !p.naFolha, _atual));
    }
    final alvos = [for (final nome in _passo.alvos) ?_areaDe(nome)];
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
    // O leitor de tela só alcança o que está atrás quando é para tocar lá.
    return BlockSemantics(
      blocking: !_passo.tocar,
      child: Material(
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

  Widget _discreto(String texto, VoidCallback aoTocar, {String? rotulo}) =>
      Toque(
        aoTocar: aoTocar,
        rotulo: rotulo ?? texto,
        raio: 22,
        child: Container(
          height: 44,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(texto, style: letra(context, 13, suave: true)),
        ),
      );

  Widget _balao(BuildContext context) {
    final cores = Cores.de(context);
    final passo = _passo;
    final fim = _atual == widget.passos.length - 1;
    final texto = Padding(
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
              style: letra(context, 15, peso: 500).copyWith(height: 1.4),
            ),
          ],
        ),
      ),
    );
    // Em tela estreita ou com letra grande, a ação desce de linha.
    final rodape = SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${_atual + 1} de ${widget.passos.length}',
                style: letra(context, 13, suave: true),
              ),
              const SizedBox(width: 4),
              // No último o gasto já foi salvo: não há para onde voltar.
              if (_atual > 0 && !fim) _discreto('Voltar', _voltar),
              if (!fim)
                _discreto('Pular', widget.aoTerminar, rotulo: 'Pular tutorial'),
            ],
          ),
          if (passo.feito != null && !_jaFeito)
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

                padding: const EdgeInsets.symmetric(horizontal: 20),
                decoration: BoxDecoration(
                  color: cores.tinta,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    passo.botao,
                    style: letra(context, 14, peso: 700, cor: cores.fundo),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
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
      child: LayoutBuilder(
        builder: (context, espaco) {
          const vao = SizedBox(height: 10);
          final tudo = espaco.maxHeight < 170;
          final coluna = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (tudo)
                texto
              else
                Flexible(child: SingleChildScrollView(child: texto)),
              vao,
              rodape,
            ],
          );
          // O texto rola, o botão fica à vista; sem altura para isso, rola tudo.
          return tudo ? SingleChildScrollView(child: coluna) : coluna;
        },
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

// Só o que faz o app funcionar: ver quanto dá para gastar e anotar um gasto.
// Cada aba se explica quando ela abrir pela primeira vez (DicaDaAba).
List<Passo> passosDoFold({required bool Function() lancou}) => [
  const Passo(
    'Olhe aqui primeiro',
    'É quanto você pode gastar hoje sem faltar para as contas e faturas que vão vencer. Estes números são de mentira: pode mexer sem medo.',
    alvos: ['livre'],
    aba: 0,
  ),
  Passo(
    'Anote um gasto',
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
  Passo(
    'De onde saiu?',
    'Toque em Cartão e escolha. No crédito, a compra vai para a fatura certa. No Pix, sai na hora.',
    alvos: const ['cartao', 'pagamento'],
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
    'Errou? Toque no gasto para corrigir ou apagar. Quando você abrir as outras abas, eu explico cada uma.',
    alvos: ['recem'],
    aba: 0,
    botao: 'Ir para o meu Fold',
  ),
];

// A explicação de uma aba, na primeira vez que ela é aberta.
class DicaDaAba extends StatelessWidget {
  final Carteira carteira;
  final int aba;
  const DicaDaAba(this.carteira, this.aba, {super.key});

  static const _textos = {
    1: (
      'Todos os seus cartões',
      'Cadastre os de qualquer banco. Passe o dedo para trocar de cartão, e a fatura dele aparece embaixo.',
    ),
    2: (
      'O que vence no mês',
      'Pagou uma conta? Toque no círculo ao lado dela. O que se repete todo mês fica em Organizar, mais abaixo.',
    ),
    3: (
      'Para onde foi o dinheiro',
      'Toque numa categoria para ver as compras. Em Limites, escolha o máximo por mês, e o app mostra quando chegar perto.',
    ),
    4: (
      'Guarde com um motivo',
      'Diga o que quer e até quando. O Fold calcula quanto separar por mês e já tira isso do livre para gastar.',
    ),
  };

  @override
  Widget build(BuildContext context) {
    if (!carteira.temDica(aba)) return const SizedBox.shrink();
    final (titulo, texto) = _textos[aba]!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Cartao(
        recuo: const EdgeInsets.fromLTRB(20, 16, 20, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titulo, style: letra(context, 17, peso: 800)),
            const SizedBox(height: 4),
            Text(
              texto,
              style: letra(
                context,
                14,
                peso: 500,
                suave: true,
              ).copyWith(height: 1.45),
            ),
            const SizedBox(height: 8),
            Pilula('Entendi', aoTocar: () => carteira.viuDica(aba)),
          ],
        ),
      ),
    );
  }
}

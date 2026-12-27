// =====================================================================
// pilha_de_cartoes.dart: todos os cartões da pessoa, um atrás do outro, como
// na carteira. O da frente é o que está aberto embaixo.
// =====================================================================

import 'package:material_ui/material_ui.dart';
import 'bancos.dart';
import 'componentes.dart';
import 'planejamento.dart';
import 'tema.dart';

class PilhaDeCartoes extends StatelessWidget {
  static const _atras = 2; // quantos aparecem por trás do da frente
  static const _ponta = 44.0; // o bastante para ver a marca e acertar o dedo

  final List<Fatura> faturas; // uma por cartão, todas do mesmo mês
  final int atual;
  final int Function(CartaoDeCredito) usado;
  final DateTime hoje;
  final ValueChanged<int> aoEscolher;
  const PilhaDeCartoes({
    super.key,
    required this.faturas,
    required this.atual,
    required this.usado,
    required this.hoje,
    required this.aoEscolher,
  });

  // O arrasto escolhe o vizinho: para a esquerda, o próximo.
  void _passar(int passo) => aoEscolher((atual + passo) % faturas.length);

  @override
  Widget build(BuildContext context) {
    final n = faturas.length;
    final altura = CartaoVisual.altura(context);
    final pontas = (n - 1).clamp(0, _atras) * _ponta;
    final tempo = duracao(context, 380);
    // Do fundo para a frente, porque o Stack desenha nessa ordem.
    final ordem = [
      for (var fundo = n - 1; fundo >= 0; fundo--) (atual + fundo) % n,
    ];
    var andou = 0.0;
    return Column(
      children: [
        GestureDetector(
          // O da frente não recebe toque, mas o dedo pode começar nele.
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: n == 1 ? null : (_) => andou = 0,
          onHorizontalDragUpdate: n == 1 ? null : (d) => andou += d.delta.dx,
          onHorizontalDragEnd: n == 1
              ? null
              : (d) {
                  final v = d.primaryVelocity ?? 0;
                  // Vale o peteleco rápido e também o arrasto devagar.
                  final peteleco = v.abs() > 120;
                  final rumo = peteleco ? v : andou;
                  if (peteleco || andou.abs() > 60) _passar(rumo < 0 ? 1 : -1);
                },
          child: SizedBox(
            width: CartaoVisual.largura,
            height: altura + pontas,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (final i in ordem) _cartao(context, i, pontas, tempo),
              ],
            ),
          ),
        ),
        if (n > 1) ...[
          const SizedBox(height: 14),
          _Marcas(faturas, atual: atual, aoEscolher: aoEscolher),
        ],
      ],
    );
  }

  Widget _cartao(BuildContext context, int i, double pontas, Duration tempo) {
    final fatura = faturas[i];
    final fundo = (i - atual) % faturas.length;
    final escondido = fundo > _atras;
    return AnimatedPositioned(
      key: ValueKey(fatura.cartao.codigo),
      duration: tempo,
      curve: curvaFolha,
      left: 0,
      right: 0,
      top: pontas - (escondido ? _atras : fundo) * _ponta,
      child: ExcludeSemantics(
        excluding: fundo > 0, // para o leitor de tela bastam as marcas
        child: IgnorePointer(
          ignoring: escondido || fundo == 0,
          child: AnimatedOpacity(
            duration: tempo,
            opacity: escondido ? 0 : 1,
            child: AnimatedScale(
              duration: tempo,
              curve: curvaFolha,
              alignment: Alignment.topCenter,
              scale: 1 - 0.06 * (escondido ? _atras : fundo),
              child: GestureDetector(
                onTap: () => aoEscolher(i),
                child: CartaoVisual(
                  fatura.cartao,
                  fatura: fatura,
                  usado: usado(fatura.cartao),
                  hoje: hoje,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// Todos os cartões à vista, mesmo os que a pilha esconde.
class _Marcas extends StatefulWidget {
  final List<Fatura> faturas;
  final int atual;
  final ValueChanged<int> aoEscolher;
  const _Marcas(this.faturas, {required this.atual, required this.aoEscolher});

  @override
  State<_Marcas> createState() => _MarcasState();
}

class _MarcasState extends State<_Marcas> {
  late final _chaves = [for (final _ in widget.faturas) GlobalKey()];

  void _mostrar() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    final alvo = _chaves[widget.atual].currentContext;
    if (alvo == null) return;
    // Só a fila anda: Scrollable.ensureVisible rolaria a tela inteira junto.
    Scrollable.of(alvo).position.ensureVisible(
      alvo.findRenderObject()!,
      alignment: 0.5,
      duration: duracao(context, 280),
      curve: curvaSaida,
    );
  });

  @override
  void initState() {
    super.initState();
    _mostrar();
  }

  @override
  void didUpdateWidget(_Marcas antigo) {
    super.didUpdateWidget(antigo);
    if (antigo.atual != widget.atual) _mostrar();
  }

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        spacing: 4,
        children: [
          for (final (i, f) in widget.faturas.indexed)
            Toque(
              key: _chaves[i],
              aoTocar: () => widget.aoEscolher(i),
              rotulo: 'Ver ${f.cartao.nome}',
              marcado: i == widget.atual,
              raio: 14,
              child: AnimatedContainer(
                duration: duracao(context, 200),
                constraints: const BoxConstraints(minHeight: 48, minWidth: 60),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: i == widget.atual
                      ? cores.relevo
                      : cores.relevo.withValues(alpha: 0),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: MiniCartao(f.cartao),
              ),
            ),
        ],
      ),
    );
  }
}

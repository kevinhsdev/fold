// =====================================================================
// componentes.dart: peças reutilizadas pelas telas.
// =====================================================================

import 'package:material_ui/material_ui.dart';
import 'tema.dart';

// Tudo que se toca no app passa por aqui: encolhe NO INSTANTE em que o dedo
// encosta, aceita teclado (Tab + Enter) e se anuncia ao leitor de tela.
class Toque extends StatefulWidget {
  final Widget child;
  final VoidCallback? aoTocar;
  final VoidCallback? aoSegurar;
  final String rotulo; // o que o leitor de tela fala
  final bool? marcado;
  final double raio; // cantos do contorno de foco
  final double escala;

  const Toque({
    super.key,
    required this.child,
    required this.aoTocar,
    required this.rotulo,
    this.aoSegurar,
    this.marcado,
    this.raio = 20,
    this.escala = 0.96,
  });

  @override
  State<Toque> createState() => _ToqueState();
}

class _ToqueState extends State<Toque> {
  bool _apertado = false;
  bool _focado = false;
  Offset _inicio = Offset.zero;

  void _apertar(bool valor) {
    if (_apertado != valor) setState(() => _apertado = valor);
  }

  @override
  Widget build(BuildContext context) {
    final ativo = widget.aoTocar != null;
    return Semantics(
      button: true,
      enabled: ativo,
      selected: widget.marcado,
      label: widget.rotulo,
      onTap: widget.aoTocar,
      excludeSemantics: true,
      child: FocusableActionDetector(
        enabled: ativo,
        mouseCursor: ativo ? SystemMouseCursors.click : MouseCursor.defer,
        onShowFocusHighlight: (v) => setState(() => _focado = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => widget.aoTocar?.call(),
          ),
        },
        // O Listener avisa antes do GestureDetector, que espera para saber se
        // o gesto é um toque ou uma rolagem.
        child: Listener(
          onPointerDown: (e) {
            _inicio = e.position;
            if (ativo) _apertar(true);
          },
          onPointerMove: (e) {
            if ((e.position - _inicio).distance > 10) _apertar(false);
          },
          onPointerUp: (_) => _apertar(false),
          onPointerCancel: (_) => _apertar(false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.aoTocar,
            onLongPress: widget.aoSegurar,
            child: AnimatedScale(
              scale: _apertado && !MediaQuery.disableAnimationsOf(context)
                  ? widget.escala
                  : 1,
              duration: Duration(milliseconds: _apertado ? 90 : 220),
              curve: curvaSaida,
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(widget.raio),
                  border: _focado
                      ? Border.all(color: Cores.de(context).entrada, width: 2)
                      : null,
                ),
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// Número em que cada algarismo rola até o novo valor, como num hodômetro.
class NumeroRolante extends StatelessWidget {
  final String texto;
  final TextStyle estilo;

  const NumeroRolante(this.texto, {super.key, required this.estilo});

  @override
  Widget build(BuildContext context) {
    final fixo = DefaultTextStyle.of(
      context,
    ).style.merge(estilo).copyWith(fontFeatures: algarismosFixos);
    return Semantics(
      label: texto,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // A chave conta a partir do FIM: a casa das unidades continua sendo
          // a mesma quando o número ganha mais um algarismo na frente.
          for (var i = 0; i < texto.length; i++)
            int.tryParse(texto[i]) == null
                ? Text(
                    texto[i],
                    key: ValueKey('s${texto.length - i}'),
                    style: fixo,
                  )
                : _Algarismo(
                    int.parse(texto[i]),
                    key: ValueKey(texto.length - i),
                    estilo: fixo,
                  ),
        ],
      ),
    );
  }
}

class _Algarismo extends StatelessWidget {
  final int valor;
  final TextStyle estilo;
  const _Algarismo(this.valor, {super.key, required this.estilo});

  @override
  Widget build(BuildContext context) => ClipRect(
    child: TweenAnimationBuilder<double>(
      tween: Tween(end: valor.toDouble()),
      duration: duracao(context, 520),
      curve: curvaSaida,
      builder: (context, v, _) {
        final base = v.floor();
        final fracao = v - base;
        Widget face(int n, double desvio) => FractionalTranslation(
          translation: Offset(0, desvio),
          child: Text('${n % 10}', style: estilo),
        );
        return Stack(
          children: [
            face(base, -fracao),
            if (fracao > 0) face(base + 1, 1 - fracao),
          ],
        );
      },
    ),
  );
}

class IconeCategoria extends StatelessWidget {
  final String categoria;
  final double tamanho;
  const IconeCategoria(this.categoria, {super.key, this.tamanho = 44});

  @override
  Widget build(BuildContext context) => Container(
    width: tamanho,
    height: tamanho,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: corDe(categoria).withValues(alpha: 0.16),
    ),
    child: Icon(
      iconeDe(categoria),
      color: corDe(categoria),
      size: tamanho * 0.48,
    ),
  );
}

class Cartao extends StatelessWidget {
  final Widget child;
  final EdgeInsets recuo;
  const Cartao({
    super.key,
    required this.child,
    this.recuo = const EdgeInsets.all(20),
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: recuo,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: Cores.de(context).superficie,
      borderRadius: BorderRadius.circular(28),
    ),
    child: child,
  );
}

// Opções lado a lado com a marca deslizando de uma para a outra.
class Alternador extends StatelessWidget {
  final List<String> opcoes;
  final int atual;
  final ValueChanged<int> aoMudar;
  const Alternador({
    super.key,
    required this.opcoes,
    required this.atual,
    required this.aoMudar,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: cores.relevo,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            alignment: Alignment(-1 + 2 * atual / (opcoes.length - 1), 0),
            duration: duracao(context, 260),
            curve: curvaSaida,
            child: FractionallySizedBox(
              widthFactor: 1 / opcoes.length,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: cores.tinta,
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final (i, nome) in opcoes.indexed)
                Expanded(
                  child: Toque(
                    aoTocar: () => aoMudar(i),
                    rotulo: nome,
                    marcado: i == atual,
                    raio: 18,
                    child: SizedBox.expand(
                      child: Center(
                        child: AnimatedDefaultTextStyle(
                          duration: duracao(context, 160),
                          style: TextStyle(
                            fontFamily: 'Manrope',
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: i == atual ? cores.fundo : cores.tintaSuave,
                          ),
                          child: Text(nome),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

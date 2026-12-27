// =====================================================================
// esqueleto.dart: o contorno da tela enquanto os dados não chegam. A pessoa
// já vê onde cada coisa vai aparecer, e nada pula de lugar depois.
// =====================================================================

import 'package:material_ui/material_ui.dart';
import 'tema.dart';

// Um brilho só passa por todos os blocos de dentro, no mesmo ritmo.
class Esqueleto extends StatefulWidget {
  final Widget child;
  const Esqueleto({super.key, required this.child});

  @override
  State<Esqueleto> createState() => _EsqueletoState();
}

class _EsqueletoState extends State<Esqueleto>
    with SingleTickerProviderStateMixin {
  late final _tempo = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    MediaQuery.disableAnimationsOf(context) ? _tempo.stop() : _tempo.repeat();
  }

  @override
  void dispose() {
    _tempo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final luz = Color.lerp(cores.relevo, cores.tintaSuave, 0.28)!;
    return Semantics(
      label: 'Carregando',
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: _tempo,
          builder: (context, filho) => ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (area) => LinearGradient(
              colors: [cores.relevo, luz, cores.relevo],
              stops: const [0.35, 0.5, 0.65],
              transform: _Passa(_tempo.value),
            ).createShader(area),
            child: filho,
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

class _Passa extends GradientTransform {
  final double t;
  const _Passa(this.t);

  @override
  Matrix4 transform(Rect area, {TextDirection? textDirection}) =>
      Matrix4.translationValues(area.width * (t * 2 - 1), 0, 0);
}

class Bloco extends StatelessWidget {
  final double? largura;
  final double altura, raio;
  const Bloco(this.altura, {super.key, this.largura, this.raio = 12});

  @override
  Widget build(BuildContext context) => Container(
    width: largura,
    height: altura,
    decoration: BoxDecoration(
      color: Cores.de(context).relevo,
      borderRadius: BorderRadius.circular(raio),
    ),
  );
}

class EsqueletoDeLinhas extends StatelessWidget {
  final int quantas;
  const EsqueletoDeLinhas(this.quantas, {super.key});

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var i = 0; i < quantas; i++)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              const Bloco(40, largura: 40, raio: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Bloco(13, largura: i.isEven ? 130 : 96),
                    const SizedBox(height: 7),
                    const Bloco(11, largura: 72),
                  ],
                ),
              ),
              const Bloco(14, largura: 68),
            ],
          ),
        ),
    ],
  );
}

// O desenho do Início: número grande, botões, cartões e lançamentos.
class EsqueletoDoInicio extends StatelessWidget {
  const EsqueletoDoInicio({super.key});

  @override
  Widget build(BuildContext context) => Esqueleto(
    child: SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 128),
      child: Column(
        children: [
          const Row(
            children: [
              SizedBox(width: 4),
              Bloco(32, largura: 32, raio: 8),
              SizedBox(width: 10),
              Bloco(20, largura: 56),
              Spacer(),
              Bloco(44, largura: 44, raio: 22),
              SizedBox(width: 8),
              Bloco(44, largura: 44, raio: 22),
            ],
          ),
          const SizedBox(height: 32),
          const Bloco(14, largura: 160),
          const SizedBox(height: 12),
          const Bloco(56, largura: 230, raio: 18),
          const SizedBox(height: 12),
          const Bloco(30, largura: 130, raio: 15),
          const SizedBox(height: 28),
          const Row(
            children: [
              Expanded(child: Bloco(76, raio: 28)),
              SizedBox(width: 12),
              Bloco(76, largura: 88, raio: 28),
            ],
          ),
          const SizedBox(height: 24),
          const EsqueletoDeLinhas(6),
        ],
      ),
    ),
  );
}

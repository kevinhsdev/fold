// =====================================================================
// abertura.dart: a logo se monta enquanto o app lê o que está guardado.
// Na web quem faz isso é o index.html, que aparece antes do Flutter chegar.
// =====================================================================

import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'tema.dart';

const _verde = Color(0xFF5DD69B), _escuro = Color(0xFF0A2A1E);

class Abertura extends StatefulWidget {
  final Widget child;
  final bool ligada;
  const Abertura({super.key, required this.child, this.ligada = !kIsWeb});

  @override
  State<Abertura> createState() => _AberturaState();
}

class _AberturaState extends State<Abertura>
    with SingleTickerProviderStateMixin {
  late final _tempo = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1350),
  );
  late bool _acabou = !widget.ligada;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_acabou || _tempo.isAnimating) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _acabou = true;
      return;
    }
    _tempo.forward().whenComplete(() {
      if (mounted) setState(() => _acabou = true);
    });
  }

  @override
  void dispose() {
    _tempo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    // O app já trabalha por baixo: a abertura não atrasa nada.
    children: [
      widget.child,
      if (!_acabou)
        Positioned.fill(
          child: ExcludeSemantics(
            child: AnimatedBuilder(
              animation: _tempo,
              builder: (context, _) {
                final ms = _tempo.value * 1350;
                return Opacity(
                  opacity: 1 - ((ms - 1130) / 220).clamp(0.0, 1.0),
                  child: ColoredBox(
                    color: Cores.de(context).fundo,
                    child: Center(
                      child: CustomPaint(
                        size: const Size.square(112),
                        painter: LogoPainter((ms / 1000).clamp(0.0, 1.0)),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
    ],
  );
}

// O mesmo desenho de docs/icone.svg. De 0 a 1 ele se monta: o fundo cresce, o
// corpo sobe, a aba dobra por cima e o fecho prende.
class LogoPainter extends CustomPainter {
  final double t;
  const LogoPainter([this.t = 1]);

  double _parte(double de, double ate, [Curve curva = curvaSaida]) =>
      curva.transform(((t - de) / (ate - de)).clamp(0.0, 1.0));

  @override
  void paint(Canvas tela, Size s) {
    tela.scale(s.width / 100);
    final fundo = _parte(0, 0.4);
    if (fundo == 0) return;
    tela
      ..save()
      ..translate(50, 50)
      ..scale(0.8 + 0.2 * fundo)
      ..translate(-50, -50)
      ..drawRRect(
        RRect.fromLTRBR(0, 0, 100, 100, const Radius.circular(24)),
        Paint()..color = _verde.withValues(alpha: fundo),
      )
      ..clipRRect(RRect.fromLTRBR(0, 0, 100, 100, const Radius.circular(24)))
      ..translate(20, 22);

    final corpo = _parte(0.15, 0.6);
    final tinta = Paint()..color = _escuro.withValues(alpha: min(1, corpo * 2));
    tela
      ..save()
      ..translate(0, 60 * (1 - corpo))
      ..drawPath(
        Path()..addRRect(
          RRect.fromLTRBAndCorners(
            0,
            15,
            60,
            56,
            topRight: const Radius.circular(12),
            bottomRight: const Radius.circular(12),
            bottomLeft: const Radius.circular(12),
          ),
        ),
        tinta,
      )
      ..restore();

    // A aba gira na dobra, de aberta (para cima) até fechada.
    final aba = _parte(0.45, 0.8);
    if (aba > 0) {
      tela
        ..save()
        ..translate(0, 10)
        ..scale(1, aba)
        ..translate(0, -10)
        ..drawRRect(
          RRect.fromLTRBAndCorners(
            0,
            0,
            50,
            10,
            topLeft: const Radius.circular(10),
            topRight: const Radius.circular(10),
          ),
          Paint()..color = _escuro,
        )
        ..restore();
    }
    tela
      ..drawCircle(
        const Offset(46, 35.5),
        6 * _parte(0.72, 1, Curves.easeOutBack),
        Paint()..color = _verde,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(LogoPainter antigo) => antigo.t != t;
}

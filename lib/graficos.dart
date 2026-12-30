// =====================================================================
// graficos.dart: os três gráficos, desenhados com CustomPainter.
// =====================================================================

import 'dart:math';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'componentes.dart';
import 'planejamento.dart';
import 'tema.dart';
import 'transacao.dart';

// Gasto acumulado do mês contra o mês anterior (tracejado).
// Arraste o dedo (ou passe o mouse) para ver quanto era em cada dia.
class CartaoRitmo extends StatefulWidget {
  final Panorama panorama;
  final DateTime mes;
  const CartaoRitmo(this.panorama, {super.key, required this.mes});

  @override
  State<CartaoRitmo> createState() => _CartaoRitmoState();
}

class _CartaoRitmoState extends State<CartaoRitmo> {
  int? _dia; // dia sob o dedo

  @override
  void didUpdateWidget(CartaoRitmo antigo) {
    super.didUpdateWidget(antigo);
    if (antigo.mes != widget.mes) _dia = null;
  }

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final mes = widget.mes;
    final anterior = somarMeses(mes, -1);
    final atual = widget.panorama.acumulado(mes);
    final passado = widget.panorama.acumulado(anterior);
    final ultimoDia = atual.length;

    final dia = min(_dia ?? ultimoDia, ultimoDia);
    final valor = atual[dia - 1];
    final antes = passado[min(dia, passado.length) - 1];
    final diferenca = valor - antes;
    final comparacao = passado.last == 0
        ? 'Sem gastos em ${nomeDoMes(anterior)} para comparar'
        : diferenca == 0
        ? 'Igual a ${nomeDoMes(anterior)} até esse dia'
        : '${formatarDinheiro(diferenca.abs())} '
              '${diferenca < 0 ? 'a menos' : 'a mais'} que '
              '${dia < diasNoMes(mes) ? 'até $dia de ${mesCurto(anterior)}' : 'em ${nomeDoMes(anterior)}'}';

    void apontar(double x, double largura) {
      final novo = (x / largura * 30).round().clamp(0, ultimoDia - 1) + 1;
      if (novo == _dia) return;
      HapticFeedback.selectionClick();
      setState(() => _dia = novo);
    }

    void soltar() => setState(() => _dia = null);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _dia == null
                ? 'Gastos em ${nomeDoMes(mes)}'
                : 'Até ${dia == 1 ? '1º' : dia} de ${nomeDoMes(mes)}',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: cores.tintaSuave,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            formatarDinheiro(valor),
            style: TextStyle(
              fontSize: 26,
              height: 1.2,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.6,
              color: cores.tinta,
              fontFeatures: algarismosFixos,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            comparacao,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: passado.last == 0 || diferenca == 0
                  ? cores.tintaSuave
                  : diferenca < 0
                  ? cores.entrada
                  : cores.gasto,
              fontFeatures: algarismosFixos,
            ),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, caixa) => Semantics(
              label:
                  'Gráfico do gasto acumulado em ${nomeDoMes(mes)}, comparado com ${nomeDoMes(anterior)}',
              child: MouseRegion(
                onHover: (e) => apontar(e.localPosition.dx, caixa.maxWidth),
                onExit: (_) => soltar(),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (e) =>
                      apontar(e.localPosition.dx, caixa.maxWidth),
                  onHorizontalDragUpdate: (e) =>
                      apontar(e.localPosition.dx, caixa.maxWidth),
                  onHorizontalDragEnd: (_) => soltar(),
                  onHorizontalDragCancel: soltar,
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey(mes), // desenha de novo a cada mês
                    tween: Tween(begin: 0, end: 1),
                    duration: duracao(context, 700),
                    curve: curvaSaida,
                    builder: (context, t, _) => CustomPaint(
                      size: Size(caixa.maxWidth, 132),
                      painter: _Ritmo(atual, passado, _dia, t, cores),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Stack(
            children: [
              for (final d in [1, 10, 20, diasNoMes(mes)])
                Align(
                  alignment: Alignment((d - 1) / 15 - 1, 0),
                  child: Text(
                    '$d',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: cores.tintaSuave,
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

class _Ritmo extends CustomPainter {
  final List<int> atual, passado;
  final int? dia;
  final double t;
  final Cores cores;
  _Ritmo(this.atual, this.passado, this.dia, this.t, this.cores);

  @override
  void paint(Canvas canvas, Size size) {
    final topo = max(max(atual.last, passado.last), 1) * 1.08;
    Offset ponto(List<int> v, int i) =>
        Offset(i / 30 * size.width, size.height * (1 - v[i] / topo));

    // Mês passado, tracejado.
    final traco = Paint()
      ..color = cores.tintaSuave.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    if (passado.last > 0) {
      final linha = _curva([
        for (var i = 0; i < passado.length; i++) ponto(passado, i),
      ]);
      for (final trecho in linha.computeMetrics()) {
        for (var d = 0.0; d < trecho.length; d += 8) {
          canvas.drawPath(trecho.extractPath(d, d + 2.5), traco);
        }
      }
    }

    // Mês atual: a linha aparece da esquerda para a direita.
    final pontos = [for (var i = 0; i < atual.length; i++) ponto(atual, i)];
    final linha = _curva(pontos);
    final fim = pontos.last.dx;
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(-4, -8, fim * t + 4, size.height + 4));
    final area = Path.from(linha)
      ..lineTo(fim, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            cores.entrada.withValues(alpha: 0.28),
            cores.entrada.withValues(alpha: 0),
          ],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      linha,
      Paint()
        ..color = cores.entrada
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();

    // Bolinha: no último dia, ou no dia sob o dedo (com a linha-guia).
    final alvo = pontos[min((dia ?? atual.length) - 1, pontos.length - 1)];
    if (dia != null) {
      canvas.drawLine(
        Offset(alvo.dx, 0),
        Offset(alvo.dx, size.height),
        Paint()
          ..color = cores.tinta.withValues(alpha: 0.25)
          ..strokeWidth = 1.5,
      );
    }
    if (dia != null || t > 0.95) {
      canvas.drawCircle(alvo, 8, Paint()..color = cores.superficie);
      canvas.drawCircle(alvo, 5, Paint()..color = cores.entrada);
    }
  }

  // Curva suave que nunca passa dos pontos (interpolação cúbica monótona):
  // gasto acumulado não pode parecer que desceu.
  Path _curva(List<Offset> p) {
    final caminho = Path()..moveTo(p[0].dx, p[0].dy);
    if (p.length < 2) return caminho;
    final passo = p[1].dx - p[0].dx;
    final rampa = [
      for (var i = 0; i < p.length - 1; i++) (p[i + 1].dy - p[i].dy) / passo,
    ];
    double inclinacao(int i) {
      if (i == 0) return rampa.first;
      if (i == p.length - 1) return rampa.last;
      final (a, b) = (rampa[i - 1], rampa[i]);
      return a * b <= 0 ? 0 : 2 * a * b / (a + b); // média harmônica
    }

    for (var i = 0; i < p.length - 1; i++) {
      caminho.cubicTo(
        p[i].dx + passo / 3,
        p[i].dy + inclinacao(i) * passo / 3,
        p[i + 1].dx - passo / 3,
        p[i + 1].dy - inclinacao(i + 1) * passo / 3,
        p[i + 1].dx,
        p[i + 1].dy,
      );
    }
    return caminho;
  }

  @override
  bool shouldRepaint(_Ritmo antigo) => true;
}

// Rosca dos gastos por categoria.
class Rosca extends StatelessWidget {
  final List<MapEntry<String, int>> partes;
  final Widget centro;
  const Rosca({super.key, required this.partes, required this.centro});

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 220,
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duracao(context, 700),
      curve: curvaSaida,
      builder: (context, t, filho) => CustomPaint(
        painter: _Rosca(partes, t),
        child: Center(child: filho),
      ),
      child: Padding(padding: const EdgeInsets.all(36), child: centro),
    ),
  );
}

class _Rosca extends CustomPainter {
  final List<MapEntry<String, int>> partes;
  final double t;
  _Rosca(this.partes, this.t);

  @override
  void paint(Canvas canvas, Size size) {
    const grossura = 20.0;
    final area = (Offset.zero & size).deflate(grossura / 2 + 2);
    final total = partes.fold(0, (s, p) => s + p.value);
    final folga = partes.length == 1 ? 0.0 : 0.035; // espaço entre as fatias
    var inicio = -pi / 2;
    for (final p in partes) {
      final fatia = p.value / total * 2 * pi * t;
      canvas.drawArc(
        area,
        inicio + folga / 2,
        max(fatia - folga, 0.01),
        false,
        Paint()
          ..color = corDe(p.key)
          ..style = PaintingStyle.stroke
          ..strokeWidth = grossura,
      );
      inicio += fatia;
    }
  }

  @override
  bool shouldRepaint(_Rosca antigo) => true;
}

// Entradas e gastos dos últimos seis meses. Tocar num mês abre ele.
class BarrasDosMeses extends StatelessWidget {
  final Panorama panorama;
  final DateTime mes;
  final ValueChanged<DateTime> aoEscolher;
  const BarrasDosMeses(
    this.panorama, {
    super.key,
    required this.mes,
    required this.aoEscolher,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final meses = [
      for (var i = 5; i >= 0; i--)
        (() {
          final m = somarMeses(mesDe(panorama.hoje), -i);
          final (:entrou, :saiu) = panorama.movimento(m);
          return (mes: m, entrou: entrou, saiu: saiu);
        })(),
    ];
    final maior = meses.fold(1, (a, m) => max(a, max(m.entrou, m.saiu)));

    Widget barra(int valor, Color cor) => TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: valor / maior),
      duration: duracao(context, 600),
      curve: curvaSaida,
      builder: (context, v, _) => Container(
        width: 10,
        height: max(4, 112 * v),
        decoration: BoxDecoration(
          color: valor == 0 ? cores.linha : cor,
          borderRadius: BorderRadius.circular(5),
        ),
      ),
    );

    return Row(
      children: [
        for (final m in meses)
          Expanded(
            child: Toque(
              aoTocar: () => aoEscolher(m.mes),
              rotulo:
                  '${nomeDoMes(m.mes)}: entrou ${formatarDinheiro(m.entrou)}, saiu ${formatarDinheiro(m.saiu)}',
              marcado: m.mes == mes,
              raio: 16,
              child: AnimatedContainer(
                duration: duracao(context, 200),
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: m.mes == mes
                      ? cores.relevo
                      : cores.relevo.withValues(alpha: 0),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    SizedBox(
                      height: 112,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          barra(m.entrou, cores.entrada),
                          const SizedBox(width: 4),
                          barra(m.saiu, cores.gasto),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      mesCurto(m.mes),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: m.mes == mes ? cores.tinta : cores.tintaSuave,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// Com quanto a pessoa termina cada um dos próximos meses. Arraste o dedo (ou
// passe o mouse) para ver um mês.
class LinhaDosMeses extends StatefulWidget {
  final List<({DateTime mes, int sobra})> meses;
  const LinhaDosMeses(this.meses, {super.key});

  @override
  State<LinhaDosMeses> createState() => _LinhaDosMesesState();
}

class _LinhaDosMesesState extends State<LinhaDosMeses> {
  int? _qual; // mês sob o dedo

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final meses = widget.meses;
    final n = _qual ?? meses.length - 1;
    final m = meses[n];

    void apontar(double x, double largura) {
      final novo = (x / largura * (meses.length - 1)).round().clamp(
        0,
        meses.length - 1,
      );
      if (novo == _qual) return;
      HapticFeedback.selectionClick();
      setState(() => _qual = novo);
    }

    void soltar() => setState(() => _qual = null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'No fim de ${nomeDoMes(m.mes)}${m.mes.year == meses.first.mes.year ? '' : ' de ${m.mes.year}'}',
          style: letra(context, 13, suave: true),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            formatarDinheiro(m.sobra),
            style: letra(
              context,
              24,
              peso: 800,
              cor: m.sobra < 0 ? cores.gasto : null,
            ),
          ),
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, caixa) => Semantics(
            label: [
              'Com quanto você termina cada mês',
              for (final x in meses)
                '${nomeDoMes(x.mes)}: ${formatarDinheiro(x.sobra)}',
            ].join('. '),
            child: MouseRegion(
              onHover: (e) => apontar(e.localPosition.dx, caixa.maxWidth),
              onExit: (_) => soltar(),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (e) => apontar(e.localPosition.dx, caixa.maxWidth),
                onHorizontalDragUpdate: (e) =>
                    apontar(e.localPosition.dx, caixa.maxWidth),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: duracao(context, 700),
                  curve: curvaSaida,
                  builder: (context, t, _) => CustomPaint(
                    size: Size(caixa.maxWidth, 112),
                    painter: _Meses(
                      [for (final x in meses) x.sobra],
                      n,
                      t,
                      cores,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        ExcludeSemantics(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final i in [0, meses.length ~/ 2, meses.length - 1])
                Text(
                  '${mesCurto(meses[i].mes)} ${meses[i].mes.year % 100}',
                  style: letra(context, 12, suave: true),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Meses extends CustomPainter {
  final List<int> v;
  final int qual;
  final double t;
  final Cores cores;
  _Meses(this.v, this.qual, this.t, this.cores);

  @override
  void paint(Canvas canvas, Size size) {
    // O zero sempre aparece: é ele que diz se falta dinheiro.
    final alto = max(0, v.reduce(max)), baixo = min(0, v.reduce(min));
    final faixa = max(1, alto - baixo);
    double y(num valor) => 8 + (size.height - 16) * (alto - valor) / faixa;
    Offset ponto(int i) =>
        Offset(i / (v.length - 1) * (size.width - 12) + 6, y(v[i]));
    canvas.drawLine(
      Offset(0, y(0)),
      Offset(size.width, y(0)),
      Paint()
        ..color = cores.tintaSuave.withValues(alpha: 0.5)
        ..strokeWidth = 1,
    );
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(-4, -8, size.width * t + 4, size.height + 8));
    // Retas: entre um mês e outro não há o que inventar.
    for (var i = 0; i < v.length - 1; i++) {
      canvas.drawLine(
        ponto(i),
        ponto(i + 1),
        Paint()
          ..color = v[i + 1] < 0 ? cores.gasto : cores.entrada
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
    }
    canvas.restore();
    if (t > 0.95) {
      final alvo = ponto(qual);
      canvas.drawCircle(alvo, 8, Paint()..color = cores.superficie);
      canvas.drawCircle(
        alvo,
        5,
        Paint()..color = v[qual] < 0 ? cores.gasto : cores.entrada,
      );
    }
  }

  @override
  bool shouldRepaint(_Meses antigo) => true;
}

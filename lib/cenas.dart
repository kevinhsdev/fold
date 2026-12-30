// =====================================================================
// cenas.dart: os desenhos animados do primeiro acesso. Cada pergunta tem o
// seu, e ele reage à resposta. Tudo é feito com as peças do próprio app.
// =====================================================================

import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'abertura.dart' show LogoPainter;
import 'bancos.dart';
import 'planejamento.dart';
import 'tema.dart';

const _ouro = Color(0xFFF2BE3E), _ouroEscuro = Color(0xFF7A5200);
const _roxo = Color(0xFF8C6CF0), _agua = Color(0xFF17A9A3);
const _rosa = Color(0xFFE9557A), _laranja = Color(0xFFF28A3C);

// Onde está cada coisa em função do tempo, em segundos. Depois de [_fim] o
// desenho descansa: movimento sem parar cansa e gasta bateria.
const _fim = 14.0, _volta = 3.5;

double _parte(double s, double de, double ate, [Curve curva = curvaSaida]) =>
    curva.transform(((s - de) / (ate - de)).clamp(0.0, 1.0));

// De 0 a 1 a cada volta, terminando sempre com a cena completa.
double _ciclo(double s) => s >= _fim ? 1 : (s % _volta) / _volta;

// Um balanço leve, que some antes de a cena parar.
double _boia(double s, [double fase = 0]) =>
    sin(s * 1.8 + fase) * _parte(s, 0.6, 1.6) * (1 - _parte(s, 12, _fim));

class Cena extends StatefulWidget {
  final List<Widget> Function(BuildContext context, double s) desenho;
  const Cena(this.desenho, {super.key});

  static const tamanho = Size(320, 210);

  @override
  State<Cena> createState() => _CenaState();
}

class _CenaState extends State<Cena> with SingleTickerProviderStateMixin {
  late final _tempo = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: (_fim * 1000).round()),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _tempo.value = 1;
    } else if (_tempo.value == 0) {
      _tempo.forward();
    }
  }

  @override
  void dispose() {
    _tempo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: FittedBox(
        child: SizedBox.fromSize(
          size: Cena.tamanho,
          // É desenho: a letra dele não cresce com a do aparelho.
          child: MediaQuery.withNoTextScaling(
            child: AnimatedBuilder(
              animation: _tempo,
              builder: (context, _) => Stack(
                clipBehavior: Clip.none,
                children: [
                  _em(
                    160,
                    105,
                    210,
                    210,
                    DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Cores.de(context).entrada.withValues(alpha: 0.1),
                      ),
                    ),
                    escala: 0.8 + 0.2 * _parte(_tempo.value * _fim, 0, 0.7),
                  ),
                  ...widget.desenho(context, _tempo.value * _fim),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

// Põe uma peça pelo centro dela.
Widget _em(
  double x,
  double y,
  double largura,
  double altura,
  Widget peca, {
  double escala = 1,
  double giro = 0,
  double opacidade = 1,
}) => Positioned(
  left: x - largura / 2,
  top: y - altura / 2,
  width: largura,
  height: altura,
  child: Opacity(
    opacity: opacidade.clamp(0, 1),
    child: Transform.rotate(
      angle: giro,
      child: Transform.scale(scale: escala, child: peca),
    ),
  ),
);

class _Moeda extends StatelessWidget {
  const _Moeda();

  @override
  Widget build(BuildContext context) => const FittedBox(
    child: SizedBox.square(
      dimension: 40,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _ouro,
          border: Border.fromBorderSide(
            BorderSide(color: Color(0xFFFFDC83), width: 4),
          ),
        ),
        child: Center(
          child: Text(
            r'R$',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: _ouroEscuro,
            ),
          ),
        ),
      ),
    ),
  );
}

// Um círculo cheio com o ícone em branco.
class _Selo extends StatelessWidget {
  final IconData icone;
  final Color cor;
  const _Selo(this.icone, this.cor, {super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => DecoratedBox(
      decoration: BoxDecoration(shape: BoxShape.circle, color: cor),
      child: Icon(icone, size: c.maxWidth * 0.54, color: Colors.white),
    ),
  );
}

Widget _barra(Color cor) => DecoratedBox(
  decoration: BoxDecoration(color: cor, borderRadius: BorderRadius.circular(9)),
);

BoxDecoration _papel(BuildContext context, double raio) => BoxDecoration(
  color: Theme.of(context).brightness == Brightness.dark
      ? Cores.escuro.relevo
      : Colors.white,
  borderRadius: BorderRadius.circular(raio),
  boxShadow: [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.16),
      blurRadius: 20,
      spreadRadius: -6,
      offset: const Offset(0, 10),
    ),
  ],
);

CartaoDeCredito _de(String banco) =>
    CartaoDeCredito(nome: '', banco: banco, fechamento: 28, vencimento: 5);

// Os cartões saem de trás da carteira.
Widget cenaDeOla() => Cena((context, s) {
  const lugares = [
    ('itau', 50.0, 74.0, -0.26),
    ('bb', 270.0, 74.0, 0.26),
    ('nubank', 112.0, 36.0, -0.1),
    ('santander', 208.0, 36.0, 0.1),
  ];
  return [
    for (final (i, (banco, x, y, giro)) in lugares.indexed)
      if (_parte(s, 0.8 + i * 0.1, 1.6 + i * 0.1) case final t when t > 0)
        _em(
          160 + (x - 160) * t,
          130 + (y - 130) * t + 4 * _boia(s, i * 1.4),
          84,
          56,
          MiniCartao(_de(banco), largura: 84),
          escala: 0.6 + 0.4 * t,
          giro: giro * t,
          opacidade: t * 3,
        ),
    for (final (i, (x, y, lado)) in const [
      (56.0, 150.0, 38.0),
      (268.0, 156.0, 30.0),
    ].indexed)
      _em(
        x,
        y + 5 * _boia(s, i * 2.0 + 1),
        lado,
        lado,
        const _Moeda(),
        escala: _parte(s, 1.3 + i * 0.15, 1.9 + i * 0.15, Curves.easeOutBack),
      ),
    _em(
      160,
      132,
      112,
      112,
      CustomPaint(painter: LogoPainter(s.clamp(0, 1).toDouble())),
    ),
  ];
});

// O nome vai aparecendo no cartão enquanto a pessoa escreve.
Widget cenaDoNome(String nome) => Cena((context, s) {
  final entra = _parte(s, 0, 0.8);
  final aceno = _parte(s, 0.6, 1.1, Curves.easeOutBack);
  return [
    _em(
      160,
      116 + 40 * (1 - entra),
      236,
      148,
      Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()
          ..setEntry(3, 2, 0.0012)
          ..rotateY(0.22 * _boia(s))
          ..rotateX(-0.1 * _boia(s, 1)),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: const LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [Color(0xFF1F9A66), Color(0xFF0A3A26)],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const CustomPaint(size: Size.square(34), painter: LogoPainter()),
              const Spacer(),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  nome.isEmpty ? 'Seu nome' : nome,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: Colors.white.withValues(
                      alpha: nome.isEmpty ? 0.5 : 1,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      opacidade: entra * 2,
    ),
    _em(
      268,
      46,
      64,
      64,
      const _Selo(Icons.waving_hand_rounded, _laranja),
      escala: aceno,
      // Acena três vezes e para; volta a acenar de tempos em tempos.
      giro: _ciclo(s) < 0.45 ? 0.35 * sin(_ciclo(s) / 0.45 * 6 * pi) : 0,
    ),
  ];
});

// As moedas moram na casa; com um negócio, metade se muda para lá.
Widget cenaDoNegocio(bool separa) => Cena((context, s) {
  Widget muda(double x, double y, double lado, Widget peca, {int ms = 520}) =>
      AnimatedPositioned(
        duration: duracao(context, ms),
        curve: curvaFolha,
        left: x - lado / 2,
        top: y - lado / 2,
        width: lado,
        height: lado,
        child: peca,
      );
  final entra = _parte(s, 0, 0.7, Curves.easeOutBack);
  return [
    muda(
      separa ? 236 : 160,
      136,
      108,
      AnimatedScale(
        duration: duracao(context, 520),
        curve: curvaFolha,
        scale: separa ? 1 : 0.5,
        child: const _Selo(Icons.storefront_rounded, _agua),
      ),
    ),
    muda(
      separa ? 84 : 160,
      136,
      108,
      Transform.scale(
        scale: entra,
        child: const _Selo(Icons.home_rounded, _roxo),
      ),
    ),
    for (var i = 0; i < 6; i++)
      () {
        final noNegocio = separa && i.isOdd;
        // Um arco de seis moedas; separadas, viram dois arcos de três.
        final angulo = separa
            ? -pi / 2 + (i ~/ 2 - 1) * 0.62
            : -pi / 2 + (i - 2.5) * 0.46;
        final centro = separa ? (noNegocio ? 236.0 : 84.0) : 160.0;
        final t = _parte(s, 0.4 + i * 0.07, 1 + i * 0.07, Curves.easeOutBack);
        return muda(
          centro + 86 * cos(angulo),
          136 + 86 * sin(angulo) + 3 * _boia(s, i * 1.1),
          34,
          Transform.scale(scale: t, child: const _Moeda()),
          ms: 420 + i * 60,
        );
      }(),
  ];
});

// A mesma pilha da aba Cartões: primeiro com bancos de exemplo, depois com os
// cartões da pessoa. O novo desce por cima dos outros.
Widget cenaDosCartoes(List<CartaoDeCredito> meus) {
  const escala = 0.56, ponta = 25.0;
  final cartoes = meus.isEmpty
      ? [
          for (final b in const ['itau', 'bb', 'santander', 'inter', 'nubank'])
            _de(b),
        ]
      : meus.sublist(max(0, meus.length - 5));
  return Cena((context, s) {
    final altura = 192 * escala;
    final topo = (210 - altura - (cartoes.length - 1) * ponta) / 2;
    return [
      for (final (i, c) in cartoes.indexed)
        TweenAnimationBuilder<double>(
          key: ValueKey(meus.isEmpty ? c.banco : c.codigo),
          tween: Tween(begin: meus.isEmpty ? 0 : -70, end: topo + i * ponta),
          duration: duracao(context, 600),
          curve: curvaFolha,
          builder: (context, y, filho) {
            final sobe = _parte(s, i * 0.09, 0.7 + i * 0.09);
            return _em(
              160,
              y + altura / 2 + 70 * (1 - sobe) + 2.5 * _boia(s, i * 0.6),
              CartaoVisual.largura * escala,
              altura,
              filho!,
              // Os de trás ficam um pouco menores, como na mesa.
              escala: 1 - 0.035 * (cartoes.length - 1 - i),
              opacidade: sobe * 3,
            );
          },
          child: FittedBox(child: CartaoVisual(c, hoje: DateTime(2026))),
        ),
    ];
  });
}

// A luz lê a folha e cada linha sai do outro lado já com o seu assunto.
Widget cenaDeImportar() => Cena((context, s) {
  final cores = Cores.de(context);
  final entra = _parte(s, 0, 0.7);
  final t = _ciclo(max(0, s));
  const assuntos = ['Alimentação', 'Moradia', 'Transporte', 'Lazer'];
  return [
    _em(
      84,
      105 + 30 * (1 - entra),
      124,
      172,
      DecoratedBox(decoration: _papel(context, 18)),
      giro: -0.05,
      opacidade: entra * 2,
    ),
    for (var i = 0; i < 4; i++)
      _em(
        82,
        48 + i * 38,
        i.isEven ? 84 : 66,
        10,
        _barra(
          t > 0.1 + i * 0.13
              ? corDe(assuntos[i])
              : cores.tintaSuave.withValues(alpha: 0.35),
        ),
        giro: -0.05,
        opacidade: entra,
      ),
    if (t < 0.62)
      _em(
        84,
        30 + 160 * _parte(t, 0.05, 0.6, Curves.linear),
        140,
        8,
        _barra(cores.entrada),
        opacidade: min(t / 0.05, (0.62 - t) / 0.06),
      ),
    for (var i = 0; i < 4; i++)
      if (_parte(t, 0.12 + i * 0.13, 0.32 + i * 0.13) case final v
          when v > 0) ...[
        _em(
          100 + 106 * v,
          30 + i * 50,
          38,
          38,
          _Selo(iconeDe(assuntos[i]), corDe(assuntos[i])),
          escala: 0.5 + 0.5 * v,
          opacidade: v * 2,
        ),
        _em(
          266,
          30 + i * 50,
          62,
          10,
          _barra(cores.tinta.withValues(alpha: 0.75)),
          opacidade: _parte(t, 0.24 + i * 0.13, 0.36 + i * 0.13),
        ),
      ],
  ];
});

// O porquinho engorda um pouco a cada moeda.
Widget cenaDoSaldo() => Cena((context, s) {
  final t = _ciclo(s);
  final entra = _parte(s, 0, 0.7, Curves.easeOutBack);
  var pulo = 0.0;
  for (var i = 0; i < 3; i++) {
    final v = (t - (0.26 + i * 0.2)) / 0.12;
    if (v > 0 && v < 1) pulo = sin(v * pi);
  }
  return [
    for (var i = 0; i < 3; i++)
      if ((t - (0.1 + i * 0.2)) / 0.16 case final v when v > 0 && v < 1)
        _em(
          160,
          -6 + 84 * v * v,
          40,
          40,
          const _Moeda(),
          giro: (i - 1) * 0.5 * (1 - v),
          opacidade: v * 5,
        ),
    _em(
      160,
      130 + 4 * pulo,
      132,
      132,
      Transform.scale(
        alignment: Alignment.bottomCenter,
        scaleX: 1 + 0.07 * pulo,
        scaleY: 1 - 0.07 * pulo,
        child: const _Selo(Icons.savings_rounded, _rosa),
      ),
      escala: entra,
    ),
    for (final (i, (x, y)) in const [
      (58.0, 178.0),
      (58.0, 166.0),
      (58.0, 154.0),
      (262.0, 178.0),
      (262.0, 166.0),
    ].indexed)
      _em(
        x,
        y - 40 * (1 - _parte(s, 0.5 + i * 0.1, 0.9 + i * 0.1, Curves.easeIn)),
        44,
        14,
        const DecoratedBox(
          decoration: BoxDecoration(
            color: _ouro,
            borderRadius: BorderRadius.all(Radius.circular(7)),
            border: Border.fromBorderSide(
              BorderSide(color: Color(0xFFFFDC83), width: 2),
            ),
          ),
        ),
        opacidade: _parte(s, 0.5 + i * 0.1, 0.7 + i * 0.1),
      ),
  ];
});

// Os gastos do mês vão para a sacola; com a resposta, ela fecha a conta.
Widget cenaDoGasto(bool respondeu) => Cena((context, s) {
  final cores = Cores.de(context);
  const assuntos = ['Alimentação', 'Transporte', 'Lazer', 'Saúde'];
  const lugares = [(52.0, 70.0), (112.0, 30.0), (208.0, 30.0), (268.0, 70.0)];
  final t = _ciclo(s);
  final entra = _parte(s, 0, 0.7, Curves.easeOutBack);
  return [
    for (final (i, (x, y)) in lugares.indexed)
      if (_parte(t, 0.12 + i * 0.13, 0.36 + i * 0.13, Curves.easeInOut)
          case final v)
        _em(
          x + (160 - x) * v,
          y + (132 - y) * v * v + 3 * _boia(s, i * 1.3),
          44,
          44,
          _Selo(iconeDe(assuntos[i]), corDe(assuntos[i])),
          escala: _parte(s, 0.2 + i * 0.1, 0.8 + i * 0.1) * (1 - 0.6 * v),
          opacidade: respondeu ? 0 : (1 - v) * 4,
        ),
    _em(
      160,
      132,
      120,
      120,
      AnimatedSwitcher(
        duration: duracao(context, 260),
        switchInCurve: curvaSaida,
        child: _Selo(
          respondeu ? Icons.check_rounded : Icons.shopping_basket_rounded,
          respondeu ? cores.entrada : _laranja,
          key: ValueKey(respondeu),
        ),
      ),
      escala: entra,
    ),
    // O que era solto vira uma lista curta, com o tamanho de cada gasto.
    if (respondeu)
      for (final (i, x) in const [52.0, 268.0, 52.0, 268.0].indexed)
        _em(
          x,
          i < 2 ? 100 : 164,
          48,
          48,
          _Selo(iconeDe(assuntos[i]), corDe(assuntos[i])),
          escala: _parte(s, 0.1 + i * 0.08, 0.6 + i * 0.08),
        ),
  ];
});

// No calendário, a moeda cai no dia da renda.
Widget cenaDaRenda(int dia) => Cena((context, s) {
  final cores = Cores.de(context);
  final entra = _parte(s, 0, 0.7);
  final t = _ciclo(s);
  final n = dia.clamp(1, 28) - 1;
  double xDe(int i) => 88 + (i % 7) * 24;
  double yDe(int i) => 88 + (i ~/ 7) * 26;
  final cai = _parte(t, 0.12, 0.34, Curves.easeIn);
  final bate = _parte(t, 0.34, 0.5, Curves.easeOutBack);
  return [
    _em(
      160,
      108 + 30 * (1 - entra),
      196,
      176,
      Container(
        decoration: _papel(context, 24),
        clipBehavior: Clip.antiAlias,
        alignment: Alignment.topCenter,
        child: Container(height: 40, color: cores.entrada),
      ),
      opacidade: entra * 2,
    ),
    for (final x in const [110.0, 210.0])
      _em(x, 22, 12, 26, _barra(cores.tinta), opacidade: _parte(s, 0.4, 0.7)),
    for (var i = 0; i < 28; i++)
      _em(
        xDe(i),
        yDe(i),
        14,
        14,
        DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: i == n && t > 0.34
                ? cores.entrada
                : cores.tintaSuave.withValues(alpha: 0.28),
          ),
        ),
        escala: _parte(s, 0.3 + i * 0.015, 0.6 + i * 0.015),
      ),
    if (t > 0.34)
      _em(
        xDe(n),
        yDe(n),
        40,
        40,
        DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: cores.entrada.withValues(
              alpha: 0.4 * (1 - bate).clamp(0, 1),
            ),
          ),
        ),
        escala: 0.6 + bate,
      ),
    _em(
      xDe(n),
      yDe(n) - 130 * (1 - cai),
      38,
      38,
      const _Moeda(),
      escala: 0.86 + 0.14 * bate,
      opacidade: t < 0.12 ? 0 : cai * 6,
    ),
  ];
});

// O gasto lançado no celular aparece no computador.
Widget cenaDaConta() => Cena((context, s) {
  final cores = Cores.de(context);
  final entra = _parte(s, 0, 0.8);
  final t = _ciclo(s);
  final vai = _parte(t, 0.2, 0.55, Curves.easeInOutCubic);
  Widget linha(double x, double y, double largura, double visivel) => _em(
    x,
    y,
    largura,
    9,
    _barra(cores.tintaSuave.withValues(alpha: 0.35)),
    opacidade: visivel,
  );
  Widget aparelho(double raio) => Container(
    padding: const EdgeInsets.all(6),
    decoration: BoxDecoration(
      color: cores.tinta,
      borderRadius: BorderRadius.circular(raio),
    ),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: cores.superficie,
        borderRadius: BorderRadius.circular(raio - 5),
      ),
    ),
  );
  const gasto = _Selo(Icons.restaurant_rounded, _laranja);
  return [
    _em(206 + 40 * (1 - entra), 92, 184, 122, aparelho(16), opacidade: entra),
    _em(
      206 + 40 * (1 - entra),
      160,
      214,
      14,
      _barra(cores.tinta),
      opacidade: entra,
    ),
    linha(230, 70, 80, entra),
    linha(222, 92, 64, entra),
    linha(228, 114, 76, entra),
    _em(66 - 40 * (1 - entra), 118, 82, 152, aparelho(20), opacidade: entra),
    linha(66, 104, 48, entra),
    linha(66, 124, 48, entra),
    linha(66, 144, 36, entra),
    _em(
      66,
      74,
      34,
      34,
      gasto,
      escala: _parte(t, 0.04, 0.16, Curves.easeOutBack),
    ),
    if (vai > 0)
      _em(66 + 92 * vai, 74 + 16 * vai - 60 * sin(vai * pi), 38, 38, gasto),
    _em(
      262,
      42,
      36,
      36,
      _Selo(Icons.check_rounded, Cores.claro.entrada),
      escala: _parte(t, 0.58, 0.7, Curves.easeOutBack),
    ),
  ];
});

// Festa: a carteira pronta e papel picado.
Widget cenaDoFim() => Cena((context, s) {
  final sorte = Random(7);
  final voo = (s - 0.6).clamp(0.0, 3.0);
  const cores = [_ouro, _roxo, _agua, _rosa, _laranja, Color(0xFF5DD69B)];
  return [
    if (voo > 0 && voo < 3)
      for (var i = 0; i < 44; i++)
        () {
          final angulo = -pi / 2 + (sorte.nextDouble() - 0.5) * 2.6;
          final forca = 130 + sorte.nextDouble() * 190;
          final gira = sorte.nextDouble() * 8 - 4;
          final freio = 1 - exp(-2.2 * voo); // o ar segura o papel
          return _em(
            160 + cos(angulo) * forca * freio * 0.9,
            110 + sin(angulo) * forca * freio * 0.7 + 34 * voo * voo,
            i.isEven ? 9 : 7,
            i.isEven ? 14 : 7,
            _barra(cores[i % cores.length]),
            giro: gira * voo,
            opacidade: (3 - voo) / 0.8,
          );
        }(),
    _em(
      160,
      112 + 4 * _boia(s),
      120,
      120,
      const CustomPaint(painter: LogoPainter()),
      escala: _parte(s, 0, 0.7, Curves.easeOutBack),
    ),
    _em(
      214,
      62 + 4 * _boia(s),
      50,
      50,
      _Selo(Icons.check_rounded, Cores.claro.entrada),
      escala: _parte(s, 0.5, 0.9, Curves.easeOutBack),
    ),
  ];
});

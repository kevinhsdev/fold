// =====================================================================
// teclado.dart: digitar um valor em centavos, como no Pix, e escolher a
// categoria. Usado para lançar e para definir limites.
// =====================================================================

import 'dart:math';
import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'componentes.dart';
import 'tema.dart';
import 'transacao.dart';

// O que toda folha com valor sabe fazer. O 1 5 0 0 vira 15,00.
mixin DigitaValor<T extends StatefulWidget> on State<T> {
  static const _maximo = 999999999; // R$ 9.999.999,99

  int centavos = 0;
  int erros = 0; // cada tentativa de salvar sem valor sacode o número

  // Enquanto um campo de texto tem o foco, as teclas são dele.
  bool get escrevendo => false;

  void digitar(String tecla) {
    final novo = int.parse('$centavos$tecla');
    if (novo > _maximo) return;
    HapticFeedback.selectionClick();
    setState(() {
      centavos = novo;
      erros = 0;
    });
  }

  void voltar({bool tudo = false}) {
    HapticFeedback.selectionClick();
    setState(() => centavos = tudo ? 0 : centavos ~/ 10);
  }

  void recusar() {
    HapticFeedback.heavyImpact();
    setState(() => erros++);
  }

  // Teclado do computador.
  KeyEventResult tecla(FocusNode _, KeyEvent evento) {
    if (evento is KeyUpEvent || escrevendo) return KeyEventResult.ignored;
    final letra = evento.character;
    if (letra != null && RegExp(r'^\d$').hasMatch(letra)) {
      digitar(letra);
    } else if (evento.logicalKey == LogicalKeyboardKey.backspace) {
      voltar();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }
}

// Para as folhas que, além do valor, pedem um nome.
mixin PedeNome<T extends StatefulWidget> on DigitaValor<T> {
  final nome = TextEditingController();
  final focoDoNome = FocusNode();
  bool semNome = false; // tentou salvar sem escrever

  @override
  bool get escrevendo => focoDoNome.hasFocus;

  @override
  void initState() {
    super.initState();
    focoDoNome.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    nome.dispose();
    focoDoNome.dispose();
    super.dispose();
  }

  bool conferirNome() {
    if (nome.text.trim().isNotEmpty) return true;
    HapticFeedback.heavyImpact();
    setState(() => semNome = true);
    focoDoNome.requestFocus();
    return false;
  }

  Widget campoDoNome(String dica, {int maximo = 60, VoidCallback? aoEnviar}) {
    final cores = Cores.de(context);
    return TextField(
      controller: nome,
      focusNode: focoDoNome,
      textCapitalization: TextCapitalization.sentences,
      textInputAction: TextInputAction.done,
      maxLength: maximo,
      onSubmitted: (_) => aoEnviar?.call(),
      onChanged: (_) {
        if (semNome) setState(() => semNome = false);
      },
      style: letra(context, 15),
      decoration: decorarCampo(
        cores,
        dica,
      ).copyWith(errorText: semNome ? 'Escreva um nome' : null),
    );
  }

  // Escrevendo no celular, o teclado do aparelho toma o lugar do nosso.
  Widget painel(Widget filho) => AnimatedSize(
    duration: duracao(context, 240),
    curve: curvaSaida,
    alignment: Alignment.topCenter,
    child: focoDoNome.hasFocus && MediaQuery.viewInsetsOf(context).bottom > 0
        ? const SizedBox(width: double.infinity, height: 12)
        : Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 16,
              vertical: telaBaixa(context) ? 4 : 12,
            ),
            // Nenhuma escolha é mais baixa que o teclado: a folha não pula.
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: 4 * alturaDaTecla(context),
              ),
              child: AnimatedSwitcher(
                duration: duracao(context, 180),
                child: filho,
              ),
            ),
          ),
  );

  Widget get teclado => Teclado(
    aoDigitar: digitar,
    aoVoltar: voltar,
    aoLimpar: () => voltar(tudo: true),
  );
}

class ValorGrande extends StatelessWidget {
  final int centavos, erros;
  final bool ehEntrada;
  final String mensagem;
  const ValorGrande({
    super.key,
    required this.centavos,
    required this.erros,
    this.ehEntrada = false,
    this.mensagem = 'Digite um valor para salvar',
  });

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final cor = centavos == 0
        ? cores.tintaSuave
        : ehEntrada
        ? cores.entrada
        : cores.tinta;
    return Column(
      children: [
        TweenAnimationBuilder<double>(
          key: ValueKey(erros),
          tween: Tween(begin: erros == 0 ? 1 : 0, end: 1),
          duration: duracao(context, 380),
          builder: (context, v, filho) => Transform.translate(
            offset: Offset(sin(v * pi * 5) * 10 * (1 - v), 0),
            child: filho,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: 'R\$ ',
                      style: TextStyle(
                        fontSize: 24,
                        letterSpacing: 0,
                        fontWeight: FontWeight.w700,
                        color: cores.tintaSuave,
                      ),
                    ),
                    TextSpan(text: formatarNumero(centavos)),
                  ],
                ),
                style: TextStyle(
                  fontSize: 54,
                  height: 1.2,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -2,
                  color: cor,
                  fontFeatures: algarismosFixos,
                ),
              ),
            ),
          ),
        ),
        SizedBox(
          height: 20,
          child: Semantics(
            liveRegion: true,
            child: Text(
              erros > 0 ? mensagem : '',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: cores.gasto,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class ChipsDeCategoria extends StatefulWidget {
  final List<String> opcoes;
  final String atual;
  final ValueChanged<String> aoMudar;
  final VoidCallback? aoCriar; // mostra "Nova" no fim da fila
  const ChipsDeCategoria({
    super.key,
    required this.opcoes,
    required this.atual,
    required this.aoMudar,
    this.aoCriar,
  });

  @override
  State<ChipsDeCategoria> createState() => _ChipsDeCategoriaState();
}

class _ChipsDeCategoriaState extends State<ChipsDeCategoria> {
  final _marcado = GlobalKey();

  @override
  void initState() {
    super.initState();
    _mostrarMarcada();
  }

  // Trocada por fora (o app adivinhou pela descrição): mostra qual foi.
  @override
  void didUpdateWidget(ChipsDeCategoria antes) {
    super.didUpdateWidget(antes);
    if (antes.atual != widget.atual) _mostrarMarcada();
  }

  // Ao editar, a categoria escolhida já aparece, mesmo se for a última.
  void _mostrarMarcada() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chip = _marcado.currentContext;
      if (chip == null) return;
      Scrollable.of(
        chip,
      ).position.ensureVisible(chip.findRenderObject()!, alignment: 0.5);
    });
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 44,
    // No computador, arrastar com o mouse também rola a fila.
    child: ScrollConfiguration(
      behavior: ScrollConfiguration.of(
        context,
      ).copyWith(dragDevices: PointerDeviceKind.values.toSet()),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          spacing: 8,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final nome in widget.opcoes) _chip(nome),
            if (widget.aoCriar != null)
              Pilula(
                'Nova',
                rotulo: 'Criar categoria',
                icone: Icons.add_rounded,
                alta: true,
                aoTocar: widget.aoCriar!,
              ),
          ],
        ),
      ),
    ),
  );

  Widget _chip(String nome) {
    final cores = Cores.de(context);
    final marcada = nome == widget.atual;
    return Toque(
      key: marcada ? _marcado : null,
      aoTocar: () => widget.aoMudar(nome),
      rotulo: nome,
      marcado: marcada,
      raio: 22,
      child: AnimatedContainer(
        duration: duracao(context, 160),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: marcada ? corDe(nome).withValues(alpha: 0.2) : cores.relevo,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            width: marcada ? 1.5 : 1,
            color: marcada ? corDe(nome) : cores.contorno,
          ),
        ),
        child: Row(
          children: [
            Icon(iconeDe(nome), size: 18, color: corDe(nome)),
            const SizedBox(width: 8),
            Text(
              nome,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: cores.tinta,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Em celular baixo as teclas cedem um pouco, para tudo caber sem rolar.
bool telaBaixa(BuildContext context) => MediaQuery.sizeOf(context).height < 700;
double alturaDaTecla(BuildContext context) => telaBaixa(context) ? 44 : 54;

class Teclado extends StatelessWidget {
  final ValueChanged<String> aoDigitar;
  final VoidCallback aoVoltar, aoLimpar;
  const Teclado({
    super.key,
    required this.aoDigitar,
    required this.aoVoltar,
    required this.aoLimpar,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    Widget tecla(String nome) => Expanded(
      child: Toque(
        aoTocar: nome == '⌫' ? aoVoltar : () => aoDigitar(nome),
        aoSegurar: nome == '⌫' ? aoLimpar : null,
        rotulo: nome == '⌫' ? 'Apagar algarismo' : nome,
        escala: 0.85,
        child: SizedBox(
          height: alturaDaTecla(context),
          child: Center(
            child: nome == '⌫'
                ? Icon(Icons.backspace_rounded, size: 22, color: cores.tinta)
                : Text(
                    nome,
                    style: TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w700,
                      color: cores.tinta,
                    ),
                  ),
          ),
        ),
      ),
    );
    return Column(
      children: [
        for (final linha in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
          ['00', '0', '⌫'],
        ])
          Row(children: [for (final nome in linha) tecla(nome)]),
      ],
    );
  }
}

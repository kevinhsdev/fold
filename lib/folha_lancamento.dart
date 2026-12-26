// =====================================================================
// folha_lancamento.dart: a folha que sobe para criar ou editar.
// O valor é digitado como no Pix: os centavos entram primeiro, então
// 1 5 0 0 vira 15,00 e o que se vê é sempre o que será salvo.
// =====================================================================

import 'dart:math';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'componentes.dart';
import 'tema.dart';
import 'transacao.dart';

// O que a folha devolve ao fechar (nada, se a pessoa desistiu).
sealed class ResultadoDaFolha {}

class Guardar extends ResultadoDaFolha {
  final Transacao transacao;
  Guardar(this.transacao);
}

class Apagar extends ResultadoDaFolha {}

class FolhaLancamento extends StatefulWidget {
  final Transacao? editar;
  const FolhaLancamento({super.key, this.editar});

  @override
  State<FolhaLancamento> createState() => _FolhaLancamentoState();
}

class _FolhaLancamentoState extends State<FolhaLancamento> {
  static const _maximo = 999999999; // R$ 9.999.999,99

  late int _centavos = widget.editar?.centavos ?? 0;
  late bool _ehEntrada = widget.editar?.ehEntrada ?? false;
  late String _categoria = widget.editar?.categoria ?? categoriasDeGasto.first;
  late DateTime _data = widget.editar?.data ?? DateTime.now();
  late final _descricao = TextEditingController(text: widget.editar?.descricao);
  final _focoDescricao = FocusNode();
  final _chipMarcado = GlobalKey();
  bool _calendario = false; // mostra o calendário no lugar do teclado
  int _erros = 0; // cada tentativa de salvar sem valor sacode o número

  @override
  void initState() {
    super.initState();
    _focoDescricao.addListener(() => setState(() {}));
    // Ao editar, a categoria escolhida já aparece, mesmo se for a última.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chip = _chipMarcado.currentContext;
      if (chip == null) return;
      Scrollable.of(
        chip,
      ).position.ensureVisible(chip.findRenderObject()!, alignment: 0.5);
    });
  }

  @override
  void dispose() {
    _descricao.dispose();
    _focoDescricao.dispose();
    super.dispose();
  }

  void _digitar(String tecla) {
    final novo = int.parse('$_centavos$tecla');
    if (novo > _maximo) return;
    HapticFeedback.selectionClick();
    setState(() {
      _centavos = novo;
      _erros = 0;
    });
  }

  void _voltar({bool tudo = false}) {
    HapticFeedback.selectionClick();
    setState(() => _centavos = tudo ? 0 : _centavos ~/ 10);
  }

  void _mudarTipo(bool entrada) {
    if (entrada == _ehEntrada) return;
    setState(() {
      _ehEntrada = entrada;
      final opcoes = entrada ? categoriasDeEntrada : categoriasDeGasto;
      if (!opcoes.contains(_categoria)) _categoria = opcoes.first;
    });
  }

  void _salvar() {
    if (_centavos == 0) {
      HapticFeedback.heavyImpact();
      setState(() => _erros++);
      return;
    }
    final texto = _descricao.text.trim();
    Navigator.pop(
      context,
      Guardar(
        Transacao(
          id: widget.editar?.id,
          descricao: texto.isEmpty ? _categoria : texto,
          centavos: _centavos,
          ehEntrada: _ehEntrada,
          categoria: _categoria,
          data: _data,
          exemplo: widget.editar?.exemplo ?? false,
        ),
      ),
    );
  }

  // Teclado do computador. Com a descrição em foco, as teclas são do texto.
  KeyEventResult _tecla(FocusNode _, KeyEvent evento) {
    if (evento is KeyUpEvent || _focoDescricao.hasFocus) {
      return KeyEventResult.ignored;
    }
    final letra = evento.character;
    if (letra != null && RegExp(r'^\d$').hasMatch(letra)) {
      _digitar(letra);
    } else if (evento.logicalKey == LogicalKeyboardKey.backspace) {
      _voltar();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final hoje = DateTime.now();
    final opcoes = [...(_ehEntrada ? categoriasDeEntrada : categoriasDeGasto)];
    // Lançamento antigo com categoria que não é deste tipo: não perde.
    if (!opcoes.contains(_categoria)) opcoes.insert(0, _categoria);

    return Focus(
      autofocus: true,
      onKeyEvent: _tecla,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Material(
          color: cores.superficie,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            top: false,
            minimum: const EdgeInsets.only(bottom: 16),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 40,
                    height: 5,
                    decoration: BoxDecoration(
                      color: cores.tintaSuave.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        _BotaoRedondo(
                          Icons.close_rounded,
                          'Fechar',
                          () => Navigator.pop(context),
                        ),
                        Expanded(
                          child: Center(
                            child: SizedBox(
                              width: 208,
                              child: Alternador(
                                opcoes: const ['Gasto', 'Entrada'],
                                atual: _ehEntrada ? 1 : 0,
                                aoMudar: (i) => _mudarTipo(i == 1),
                              ),
                            ),
                          ),
                        ),
                        if (widget.editar == null)
                          const SizedBox(width: 44)
                        else
                          _BotaoRedondo(
                            Icons.delete_rounded,
                            'Apagar lançamento',
                            () => Navigator.pop(context, Apagar()),
                            cor: cores.gasto,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  _valor(cores),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        Expanded(child: _campoDescricao(cores)),
                        const SizedBox(width: 8),
                        _botaoData(cores, hoje),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  _categorias(opcoes, cores),
                  // Digitando a descrição, o teclado do aparelho ocupa o lugar.
                  AnimatedSize(
                    duration: duracao(context, 240),
                    curve: curvaSaida,
                    alignment: Alignment.topCenter,
                    child:
                        _focoDescricao.hasFocus &&
                            MediaQuery.viewInsetsOf(context).bottom > 0
                        ? const SizedBox(width: double.infinity, height: 12)
                        : Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                            child: AnimatedSwitcher(
                              duration: duracao(context, 180),
                              child: _calendario
                                  ? Calendario(
                                      escolhido: _data,
                                      hoje: hoje,
                                      aoEscolher: (dia) => setState(() {
                                        // Mantém a hora, para a ordem do dia.
                                        _data = DateTime(
                                          dia.year,
                                          dia.month,
                                          dia.day,
                                          _data.hour,
                                          _data.minute,
                                          _data.second,
                                        );
                                        _calendario = false;
                                      }),
                                    )
                                  : _Teclado(
                                      aoDigitar: _digitar,
                                      aoVoltar: _voltar,
                                      aoLimpar: () => _voltar(tudo: true),
                                    ),
                            ),
                          ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Toque(
                      aoTocar: _salvar,
                      rotulo: 'Salvar',
                      raio: 28,
                      escala: 0.98,
                      child: Container(
                        height: 56,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: cores.tinta,
                          borderRadius: BorderRadius.circular(28),
                        ),
                        child: Text(
                          widget.editar == null
                              ? 'Salvar ${_ehEntrada ? 'entrada' : 'gasto'}'
                              : 'Salvar alterações',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: cores.fundo,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _valor(Cores cores) {
    final cor = _centavos == 0
        ? cores.tintaSuave
        : _ehEntrada
        ? cores.entrada
        : cores.tinta;
    return Column(
      children: [
        TweenAnimationBuilder<double>(
          key: ValueKey(_erros),
          tween: Tween(begin: _erros == 0 ? 1 : 0, end: 1),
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
                    TextSpan(text: formatarNumero(_centavos)),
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
              _erros > 0 ? 'Digite um valor para salvar' : '',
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

  Widget _campoDescricao(Cores cores) => TextField(
    controller: _descricao,
    focusNode: _focoDescricao,
    textCapitalization: TextCapitalization.sentences,
    textInputAction: TextInputAction.done,
    maxLength: 60,
    style: TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w600,
      color: cores.tinta,
    ),
    decoration: InputDecoration(
      counterText: '',
      hintText: 'Descrição (opcional)',
      hintStyle: TextStyle(color: cores.tintaSuave),
      filled: true,
      fillColor: cores.relevo,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(24),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(24),
        borderSide: BorderSide(color: cores.tinta, width: 1.5),
      ),
    ),
  );

  Widget _botaoData(Cores cores, DateTime hoje) {
    final texto = formatarDia(_data, hoje);
    return Toque(
      aoTocar: () {
        _focoDescricao.unfocus();
        setState(() => _calendario = !_calendario);
      },
      rotulo: 'Data: $texto',
      marcado: _calendario,
      raio: 24,
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: _calendario ? cores.tinta : cores.relevo,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          children: [
            Icon(
              Icons.calendar_today_rounded,
              size: 16,
              color: _calendario ? cores.fundo : cores.tintaSuave,
            ),
            const SizedBox(width: 8),
            Text(
              texto,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: _calendario ? cores.fundo : cores.tinta,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _categorias(List<String> opcoes, Cores cores) => SizedBox(
    height: 44,
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        spacing: 8,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [for (final nome in opcoes) _chip(nome, cores)],
      ),
    ),
  );

  Widget _chip(String nome, Cores cores) {
    final marcada = nome == _categoria;
    return Toque(
      key: marcada ? _chipMarcado : null,
      aoTocar: () => setState(() => _categoria = nome),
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
            width: 1.5,
            color: marcada ? corDe(nome) : corDe(nome).withValues(alpha: 0),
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

class _BotaoRedondo extends StatelessWidget {
  final IconData icone;
  final String rotulo;
  final VoidCallback aoTocar;
  final Color? cor;
  const _BotaoRedondo(this.icone, this.rotulo, this.aoTocar, {this.cor});

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    return Toque(
      aoTocar: aoTocar,
      rotulo: rotulo,
      raio: 22,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(shape: BoxShape.circle, color: cores.relevo),
        child: Icon(icone, size: 20, color: cor ?? cores.tinta),
      ),
    );
  }
}

class _Teclado extends StatelessWidget {
  final ValueChanged<String> aoDigitar;
  final VoidCallback aoVoltar, aoLimpar;
  const _Teclado({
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
          height: 54,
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

class Calendario extends StatefulWidget {
  final DateTime escolhido, hoje;
  final ValueChanged<DateTime> aoEscolher;
  const Calendario({
    super.key,
    required this.escolhido,
    required this.hoje,
    required this.aoEscolher,
  });

  @override
  State<Calendario> createState() => _CalendarioState();
}

class _CalendarioState extends State<Calendario> {
  late DateTime _mes = mesDe(widget.escolhido);

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final vazios = _mes.weekday % 7; // a semana começa no domingo
    final dias = diasNoMes(_mes);
    final podeAvancar = _mes.isBefore(mesDe(widget.hoje));

    Widget seta(int passo, IconData icone, String rotulo, bool ativa) => Toque(
      aoTocar: ativa
          ? () => setState(() => _mes = somarMeses(_mes, passo))
          : null,
      rotulo: rotulo,
      raio: 22,
      child: SizedBox.square(
        dimension: 44,
        child: Icon(
          icone,
          color: cores.tinta.withValues(alpha: ativa ? 1 : 0.25),
        ),
      ),
    );

    Widget celula(int dia) {
      if (dia < 1 || dia > dias) return const SizedBox(height: 40);
      final data = DateTime(_mes.year, _mes.month, dia);
      final marcado = mesmoDia(data, widget.escolhido);
      final futuro = data.isAfter(widget.hoje);
      return Toque(
        aoTocar: futuro ? null : () => widget.aoEscolher(data),
        rotulo: '$dia de ${nomeDoMes(_mes)}',
        marcado: marcado,
        raio: 20,
        escala: 0.88,
        child: Container(
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: marcado ? cores.tinta : null,
          ),
          child: Text(
            '$dia',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: marcado
                  ? cores.fundo
                  : mesmoDia(data, widget.hoje)
                  ? cores.entrada
                  : cores.tinta.withValues(alpha: futuro ? 0.28 : 1),
              fontFeatures: algarismosFixos,
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Row(
          children: [
            seta(-1, Icons.chevron_left_rounded, 'Mês anterior', true),
            Expanded(
              child: Text(
                tituloDoMes(_mes, widget.hoje),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: cores.tinta,
                ),
              ),
            ),
            seta(1, Icons.chevron_right_rounded, 'Próximo mês', podeAvancar),
          ],
        ),
        Row(
          children: [
            for (final letra in const ['D', 'S', 'T', 'Q', 'Q', 'S', 'S'])
              Expanded(
                child: Text(
                  letra,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: cores.tintaSuave,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        for (var s = 0; s < ((vazios + dias) / 7).ceil(); s++)
          Row(
            children: [
              for (var c = 0; c < 7; c++)
                Expanded(child: celula(s * 7 + c - vazios + 1)),
            ],
          ),
      ],
    );
  }
}

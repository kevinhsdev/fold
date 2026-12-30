// =====================================================================
// componentes.dart: peças reutilizadas pelas telas.
// =====================================================================

import 'package:material_ui/material_ui.dart';
import 'extrato.dart' show ContaDoMes, ItemParaImportar;
import 'tema.dart';
import 'transacao.dart' show nomeCurto, nomeDoMes;

// O texto do app, sem repetir dez linhas a cada palavra.
TextStyle letra(
  BuildContext context,
  double tamanho, {
  int peso = 600,
  bool suave = false,
  Color? cor,
}) {
  final cores = Cores.de(context);
  return TextStyle(
    fontSize: tamanho,
    // Letra grande fica com os espaços apertados; pequena, normais.
    letterSpacing: tamanho >= 18 ? -tamanho * 0.02 : 0,
    fontWeight: FontWeight.values[peso ~/ 100 - 1],
    color: cor ?? (suave ? cores.tintaSuave : cores.tinta),
    fontFeatures: algarismosFixos,
  );
}

// Letra do aparelho bem maior que o normal: valor e nome não cabem mais lado
// a lado, então um desce para a linha de baixo.
bool letraGrande(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(10) > 12.5;

// A beira que separa um botão cinza do fundo.
Border contornar(Cores cores, {bool sim = true}) => Border.all(
  color: sim ? cores.contorno : cores.contorno.withValues(alpha: 0),
);

// Tudo que se toca no app passa por aqui: encolhe NO INSTANTE em que o dedo
// encosta, aceita teclado (Tab + Enter) e se anuncia ao leitor de tela.
class Toque extends StatefulWidget {
  final Widget child;
  final VoidCallback? aoTocar;
  final VoidCallback? aoSegurar;
  final String rotulo; // o que o leitor de tela fala
  final bool? marcado;
  final double raio; // cantos do contorno de foco
  final double folga; // espaço em cima e embaixo que também aceita o dedo
  final double escala;

  const Toque({
    super.key,
    required this.child,
    required this.aoTocar,
    required this.rotulo,
    this.aoSegurar,
    this.marcado,
    this.raio = 20,
    this.folga = 0,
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
      // Sem isto o leitor de tela junta o botão com o texto ao lado.
      container: true,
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
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: widget.folga),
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
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: cores.relevo,
        borderRadius: BorderRadius.circular(22),
        border: contornar(cores),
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
                          // Com letra grande o nome encolhe, em vez de quebrar.
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(nome, maxLines: 1),
                            ),
                          ),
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

// O nome da tela, no alto. À direita, o que se pode fazer nela.
class TituloDaTela extends StatelessWidget {
  final String texto;
  final Widget? acao;
  const TituloDaTela(this.texto, {super.key, this.acao});

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 44),
    child: Row(
      children: [
        const SizedBox(width: 4),
        Expanded(child: Text(texto, style: letra(context, 22, peso: 800))),
        ?acao,
      ],
    ),
  );
}

// Título de uma seção com, à direita, o botão que cria algo nela.
class CabecalhoDeSecao extends StatelessWidget {
  final String titulo;
  final String? detalhe;
  final Widget? acao;
  const CabecalhoDeSecao(this.titulo, {super.key, this.detalhe, this.acao});

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 44),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(titulo, style: letra(context, 18, peso: 800)),
              if (detalhe != null)
                Text(detalhe!, style: letra(context, 13, suave: true)),
            ],
          ),
        ),
        ?acao,
      ],
    ),
  );
}

// Ícone, nome e detalhe à esquerda; valor e o que mais houver à direita.
class LinhaDeItem extends StatelessWidget {
  final Widget icone;
  final String titulo, detalhe, valor;
  final Color? corDoDetalhe, corDoValor;
  final Widget? noFim; // fica fora do toque da linha
  final Widget? seta; // depois do valor, dentro do toque
  final int linhasDoDetalhe; // 2 quando cortar esconderia o que importa
  final String? rotulo; // para o leitor de tela, quando não é o de sempre
  final VoidCallback? aoTocar;
  const LinhaDeItem({
    super.key,
    required this.icone,
    required this.titulo,
    required this.detalhe,
    required this.valor,
    this.corDoDetalhe,
    this.corDoValor,
    this.noFim,
    this.seta,
    this.linhasDoDetalhe = 1,
    this.rotulo,
    this.aoTocar,
  });

  @override
  Widget build(BuildContext context) {
    final grande = letraGrande(context);
    final titulo = nomeCurto(this.titulo);
    final quanto = Text(
      valor,
      style: letra(context, 15, peso: 700, cor: corDoValor),
    );
    return Row(
      children: [
        Expanded(
          child: Toque(
            aoTocar: aoTocar,
            rotulo:
                rotulo ??
                [
                  [titulo, if (valor.isNotEmpty) valor].join(', '),
                  if (detalhe.isNotEmpty) detalhe,
                ].join('. '),
            escala: 0.985,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              child: Row(
                children: [
                  icone,
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          titulo,
                          maxLines: grande ? 2 : 1,
                          overflow: TextOverflow.ellipsis,
                          style: letra(context, 15, peso: 700),
                        ),
                        if (detalhe.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            detalhe,
                            maxLines: grande ? 3 : linhasDoDetalhe,
                            overflow: TextOverflow.ellipsis,
                            style: letra(
                              context,
                              13,
                              suave: true,
                              cor: corDoDetalhe,
                            ),
                          ),
                        ],
                        if (grande && valor.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          quanto,
                        ],
                      ],
                    ),
                  ),
                  if (!grande) ...[const SizedBox(width: 8), quanto],
                  if (seta case final seta?) ...[
                    const SizedBox(width: 4),
                    seta,
                  ],
                ],
              ),
            ),
          ),
        ),
        ?noFim,
      ],
    );
  }
}

// Uma linha que resume o assunto e, ao toque, mostra o que há dentro dele.
class LinhaQueAbre extends StatefulWidget {
  final Widget icone;
  final String titulo, detalhe, valor;
  final Color? corDoDetalhe;
  final List<Widget> filhos;
  const LinhaQueAbre({
    super.key,
    required this.icone,
    required this.titulo,
    required this.detalhe,
    this.valor = '',
    this.corDoDetalhe,
    required this.filhos,
  });

  @override
  State<LinhaQueAbre> createState() => _LinhaQueAbreState();
}

class _LinhaQueAbreState extends State<LinhaQueAbre>
    with AutomaticKeepAliveClientMixin {
  bool _aberta = false;

  // Aberta, continua aberta mesmo que a lista role para longe.
  @override
  bool get wantKeepAlive => _aberta;

  void _virar() => setState(() {
    _aberta = !_aberta;
    updateKeepAlive();
  });

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final cores = Cores.de(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LinhaDeItem(
          icone: widget.icone,
          titulo: widget.titulo,
          detalhe: widget.detalhe,
          corDoDetalhe: widget.corDoDetalhe,
          linhasDoDetalhe: 2,
          valor: widget.valor,
          rotulo: [
            widget.titulo,
            if (widget.valor.isNotEmpty) widget.valor,
            widget.detalhe,
            _aberta ? 'Toque para fechar' : 'Toque para abrir',
          ].join('. '),
          seta: AnimatedRotation(
            turns: _aberta ? 0.25 : 0,
            duration: duracao(context, 220),
            curve: curvaSaida,
            child: Icon(Icons.chevron_right_rounded, color: cores.tintaSuave),
          ),
          aoTocar: _virar,
        ),
        AnimatedSize(
          duration: duracao(context, 240),
          curve: curvaSaida,
          alignment: Alignment.topCenter,
          child: _aberta
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Cartao(
                    recuo: const EdgeInsets.all(8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: widget.filhos,
                    ),
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

// Um ícone num círculo, no lugar do ícone da categoria.
class IconeRedondo extends StatelessWidget {
  final IconData icone;
  final Color? cor;
  final double tamanho;
  const IconeRedondo(this.icone, {super.key, this.cor, this.tamanho = 40});

  @override
  Widget build(BuildContext context) {
    final tom = cor ?? Cores.de(context).tinta;
    return Container(
      width: tamanho,
      height: tamanho,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: tom.withValues(alpha: 0.14),
      ),
      child: Icon(icone, size: tamanho / 2, color: tom),
    );
  }
}

// Círculo que marca como feito: vazio, ou verde com o sinal.
class BotaoFeito extends StatelessWidget {
  final bool feito;
  final String rotulo;
  final VoidCallback aoTocar;
  const BotaoFeito({
    super.key,
    required this.feito,
    required this.rotulo,
    required this.aoTocar,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    return Toque(
      aoTocar: aoTocar,
      rotulo: rotulo,
      marcado: feito,
      raio: 22,
      escala: 0.85,
      child: SizedBox.square(
        dimension: 44,
        child: Center(
          child: AnimatedContainer(
            duration: duracao(context, 180),
            curve: curvaSaida,
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: feito ? cores.entrada : cores.entrada.withValues(alpha: 0),
              border: Border.all(
                width: 2,
                color: feito
                    ? cores.entrada
                    : cores.tintaSuave.withValues(alpha: 0.6),
              ),
            ),
            child: feito
                ? Icon(Icons.check_rounded, size: 18, color: cores.superficie)
                : null,
          ),
        ),
      ),
    );
  }
}

// Barra que enche até a fração (de 0 a 1).
class Progresso extends StatelessWidget {
  final double fracao;
  final Color cor;
  const Progresso(this.fracao, this.cor, {super.key});

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(4),
    child: ColoredBox(
      color: Cores.de(context).relevo,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: fracao.clamp(0, 1)),
        duration: duracao(context, 600),
        curve: curvaSaida,
        builder: (context, v, _) => Align(
          alignment: Alignment.centerLeft,
          heightFactor: 1, // sem isto o trilho ocupa a altura que houver
          child: FractionallySizedBox(
            widthFactor: v,
            child: Container(
              height: 8,
              decoration: BoxDecoration(
                color: cor,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

// Botãozinho com a escolha atual ("À vista", "Dia 5"). Ao tocar, abre as
// opções no lugar do teclado; `aberta` inverte as cores enquanto isso.
// O mesmo valor serve para mais de uma conta fixa: qual foi paga?
class QualConta extends StatelessWidget {
  final ItemParaImportar item;
  final Set<String> ocupadas; // códigos das que outra linha já levou
  final ValueChanged<ContaDoMes?> aoEscolher;
  const QualConta(
    this.item, {
    super.key,
    required this.ocupadas,
    required this.aoEscolher,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Column(
      children: [
        Text(
          'Qual conta foi paga?',
          textAlign: TextAlign.center,
          style: letra(context, 14, peso: 700),
        ),
        Wrap(
          spacing: 8,
          alignment: WrapAlignment.center,
          children: [
            for (final c in item.candidatas)
              if (c == item.conta || !ocupadas.contains(c.fixa.codigoEm(c.mes)))
                Pilula(
                  '${c.fixa.descricao} de ${nomeDoMes(c.mes)}',
                  aberta: c == item.conta,
                  aoTocar: () => aoEscolher(c),
                ),
            Pilula(
              'Nenhuma',
              rotulo: 'Nenhuma: é outro gasto',
              aberta: !item.faltaConta && item.fixa == null,
              aoTocar: () => aoEscolher(null),
            ),
          ],
        ),
      ],
    ),
  );
}

class Pilula extends StatelessWidget {
  final String texto;
  final String? rotulo;
  final IconData? icone;
  final bool aberta;
  final bool alta; // enche a altura da fila em que está
  final VoidCallback aoTocar;
  const Pilula(
    this.texto, {
    super.key,
    required this.aoTocar,
    this.rotulo,
    this.icone,
    this.aberta = false,
    this.alta = false,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final cor = aberta ? cores.fundo : cores.tinta;
    return Toque(
      aoTocar: aoTocar,
      rotulo: rotulo ?? texto,
      marcado: aberta,
      raio: 22,
      folga: alta ? 0 : 4, // 36 de desenho, 44 de toque
      child: Container(
        constraints: const BoxConstraints(minHeight: 36),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
        decoration: BoxDecoration(
          color: aberta ? cores.tinta : cores.relevo,
          borderRadius: BorderRadius.circular(18),
          border: contornar(cores, sim: !aberta),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icone != null) ...[
              Icon(icone, size: 16, color: cor),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                texto,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: letra(context, 13, peso: 700, cor: cor),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Como o dinheiro saiu, quando não foi num cartão de crédito.
const pagoNaHora = 'Dinheiro, Pix ou débito';
const semCartaoCurto = 'Dinheiro ou Pix'; // quando cabe pouco

// Uma grade de opções, usada no lugar do teclado.
class Grade<T> extends StatelessWidget {
  final List<(T, String)> opcoes;
  final T atual;
  final int colunas;
  final double altura;
  final ValueChanged<T> aoEscolher;
  const Grade({
    super.key,
    required this.opcoes,
    required this.atual,
    required this.aoEscolher,
    this.colunas = 4,
    this.altura = 48,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    return Column(
      spacing: 8,
      children: [
        for (var i = 0; i < opcoes.length; i += colunas)
          Row(
            spacing: 8,
            children: [
              for (var c = i; c < i + colunas; c++)
                Expanded(
                  child: c >= opcoes.length
                      ? const SizedBox()
                      : Toque(
                          aoTocar: () => aoEscolher(opcoes[c].$1),
                          rotulo: opcoes[c].$2,
                          marcado: opcoes[c].$1 == atual,
                          raio: altura / 2,
                          child: Container(
                            height: altura,
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            decoration: BoxDecoration(
                              color: opcoes[c].$1 == atual
                                  ? cores.tinta
                                  : cores.relevo,
                              borderRadius: BorderRadius.circular(altura / 2),
                              // Os 31 dias do mês já se leem como botões.
                              border: contornar(
                                cores,
                                sim: colunas < 7 && opcoes[c].$1 != atual,
                              ),
                            ),
                            child: Text(
                              opcoes[c].$2,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: letra(
                                context,
                                14,
                                peso: 700,
                                cor: opcoes[c].$1 == atual ? cores.fundo : null,
                              ),
                            ),
                          ),
                        ),
                ),
            ],
          ),
      ],
    );
  }
}

// O convite que aparece numa seção ainda sem nada.
class Convite extends StatelessWidget {
  final String texto;
  const Convite(this.texto, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
    child: Text(
      texto,
      style: letra(context, 14, peso: 500, suave: true).copyWith(height: 1.45),
    ),
  );
}

class BotaoRedondo extends StatelessWidget {
  final IconData icone;
  final String rotulo;
  final VoidCallback aoTocar;
  final Color? cor;
  const BotaoRedondo(
    this.icone,
    this.rotulo,
    this.aoTocar, {
    super.key,
    this.cor,
  });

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
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: cores.relevo,
          border: contornar(cores),
        ),
        child: Icon(icone, size: 20, color: cor ?? cores.tinta),
      ),
    );
  }
}

// O botão que conclui: largo, na cor da tinta. `ocupado` mostra que está indo.
class BotaoPrincipal extends StatelessWidget {
  final String rotulo; // o que o leitor de tela fala
  final String texto;
  final VoidCallback aoTocar;
  final bool ocupado;
  final bool discreto; // quando não é o mais importante da tela
  const BotaoPrincipal(
    this.texto, {
    super.key,
    required this.aoTocar,
    String? rotulo,
    this.ocupado = false,
    this.discreto = false,
  }) : rotulo = rotulo ?? texto;

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final (fundo, letra) = discreto
        ? (cores.relevo, cores.tinta)
        : (cores.tinta, cores.fundo);
    return Toque(
      aoTocar: ocupado ? null : aoTocar,
      rotulo: rotulo,
      raio: 28,
      escala: 0.98,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: fundo,
          borderRadius: BorderRadius.circular(28),
          border: contornar(cores, sim: discreto),
        ),
        child: ocupado
            ? SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: letra,
                ),
              )
            : Text(
                texto,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: letra,
                ),
              ),
      ),
    );
  }
}

// A folha que sobe: fundo, alça e espaço para o teclado do aparelho.
class Folha extends StatelessWidget {
  final Widget child;
  final Widget? rodape; // o botão que conclui: não rola, está sempre à vista
  const Folha({super.key, required this.child, this.rodape});

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Material(
        color: cores.superficie,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.only(bottom: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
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
                      child,
                    ],
                  ),
                ),
              ),
              if (rodape case final rodape?)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: rodape,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class TituloDaFolha extends StatelessWidget {
  final String texto;
  const TituloDaFolha(this.texto, {super.key});

  @override
  Widget build(BuildContext context) => Text(
    texto,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: letra(context, 16, peso: 800),
  );
}

// Uma folha por cima de outra, sem mexer na animação da de baixo.
Future<T?> subirPorCima<T>(BuildContext context, Widget folha) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierLabel: 'Fechar',
      constraints: const BoxConstraints(maxWidth: 480),
      builder: (_) => folha,
    );

// Topo das folhas: fechar à esquerda, título (ou alternador) no centro.
class TopoDaFolha extends StatelessWidget {
  final Widget centro;
  final Widget? acao;
  const TopoDaFolha({super.key, required this.centro, this.acao});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(
      children: [
        BotaoRedondo(
          Icons.close_rounded,
          'Fechar',
          () => Navigator.pop(context),
        ),
        Expanded(child: Center(child: centro)),
        acao ?? const SizedBox(width: 44),
      ],
    ),
  );
}

InputDecoration decorarCampo(Cores cores, String dica, {Widget? noFim}) =>
    InputDecoration(
      counterText: '',
      hintText: dica,
      hintStyle: TextStyle(color: cores.tintaSuave),
      suffixIcon: noFim,
      filled: true,
      fillColor: cores.relevo,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(24),
        borderSide: BorderSide(color: cores.contorno),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(24),
        borderSide: BorderSide(color: cores.contorno),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(24),
        borderSide: BorderSide(color: cores.tinta, width: 1.5),
      ),
    );

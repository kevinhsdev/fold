// =====================================================================
// casca.dart: segura as duas telas (Início e Análise), a barra de baixo,
// a folha de lançamento e os avisos.
// =====================================================================

import 'dart:math';
import 'dart:ui';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'carteira.dart';
import 'componentes.dart';
import 'folha_lancamento.dart';
import 'tela_analise.dart';
import 'tela_inicio.dart';
import 'tema.dart';
import 'transacao.dart';

class Casca extends StatefulWidget {
  const Casca({super.key});

  @override
  State<Casca> createState() => _CascaState();
}

class _CascaState extends State<Casca> with SingleTickerProviderStateMixin {
  final _carteira = Carteira();
  // A mesma animação move a folha e recua o app atrás dela, então os dois
  // andam juntos até quando a folha é arrastada com o dedo.
  late final _folha = BottomSheet.createAnimationController(this)
    ..duration = const Duration(milliseconds: 420)
    ..reverseDuration = const Duration(milliseconds: 280);
  DateTime _mes = mesDe(DateTime.now());
  int _aba = 0;
  int? _recemCriado;
  List<Transacao> _apagados = [];

  @override
  void initState() {
    super.initState();
    _carteira.carregar();
  }

  @override
  void dispose() {
    _folha.dispose();
    _carteira.dispose();
    super.dispose();
  }

  Future<void> _abrirFolha([Transacao? editar]) async {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    if (MediaQuery.disableAnimationsOf(context)) {
      _folha.duration = _folha.reverseDuration = Duration.zero;
    }
    final resultado = await showModalBottomSheet<ResultadoDaFolha>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.55),
      barrierLabel: 'Fechar',
      constraints: const BoxConstraints(maxWidth: 480),
      transitionAnimationController: _folha,
      sheetAnimationStyle: const AnimationStyle(
        curve: curvaFolha,
        reverseCurve: curvaFolha,
      ),
      builder: (_) => FolhaLancamento(editar: editar),
    );
    if (!mounted || resultado == null) return;
    switch (resultado) {
      case Guardar(:final transacao):
        HapticFeedback.mediumImpact();
        setState(() {
          _mes = mesDe(transacao.data); // mostra o mês em que ele caiu
          _recemCriado = editar == null ? transacao.id : null;
        });
        _carteira.guardar(transacao);
      case Apagar():
        _apagar(editar!);
    }
  }

  // Apagar vários em seguida junta tudo num aviso só, e o "Desfazer"
  // devolve todos.
  void _apagar(Transacao t) {
    HapticFeedback.mediumImpact();
    _carteira.apagar(t);
    _apagados = [..._apagados, t];
    final lote = _apagados;
    final avisos = ScaffoldMessenger.of(context)..removeCurrentSnackBar();
    avisos
        .showSnackBar(
          _aviso(
            lote.length == 1
                ? '"${t.descricao}" apagado'
                : '${lote.length} lançamentos apagados',
            'Desfazer',
            () => _carteira.restaurar(lote),
          ),
        )
        .closed
        .then((_) {
          // Sumiu sem outro apagado no meio: o próximo começa um lote novo.
          if (identical(_apagados, lote)) _apagados = [];
        });
  }

  void _verExemplos() {
    _carteira.adicionarExemplos(DateTime.now());
  }

  SnackBar _aviso(String texto, String acao, VoidCallback aoTocar) {
    final cores = Cores.de(context);
    final lado = max(16.0, (MediaQuery.sizeOf(context).width - 480) / 2);
    return SnackBar(
      behavior: SnackBarBehavior.floating,
      persist: false,
      duration: const Duration(seconds: 5),
      // No computador o aviso fica no centro, e não de ponta a ponta.
      margin: EdgeInsets.fromLTRB(lado, 0, lado, 96),
      padding: const EdgeInsets.fromLTRB(20, 4, 8, 4),
      elevation: 0,
      backgroundColor: cores.tinta,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      content: Text(
        texto,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: 'Manrope',
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: cores.fundo,
        ),
      ),
      action: SnackBarAction(
        label: acao,
        textColor: cores.fundo,
        onPressed: aoTocar,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final escuro = cores == Cores.escuro;
    final larga = MediaQuery.sizeOf(context).width >= 960;

    final conteudo = ListenableBuilder(
      listenable: _carteira,
      builder: (context, _) {
        if (!_carteira.pronta) return const SizedBox.expand();
        final hoje = DateTime.now();
        final inicio = TelaInicio(
          carteira: _carteira,
          mes: _mes,
          hoje: hoje,
          recemCriado: _recemCriado,
          aoMudarMes: (m) => setState(() => _mes = m),
          aoEditar: _abrirFolha,
          aoApagar: _apagar,
          aoVerExemplos: _verExemplos,
        );
        final analise = TelaAnalise(
          carteira: _carteira,
          mes: _mes,
          hoje: hoje,
          aoMudarMes: (m) => setState(() => _mes = m),
          comSeletor: !larga, // lado a lado, o do Início já basta
        );
        // No computador as duas telas cabem lado a lado.
        if (larga) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1040),
              child: Row(
                children: [
                  Expanded(child: inicio),
                  Expanded(child: analise),
                ],
              ),
            ),
          );
        }
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: IndexedStack(index: _aba, children: [inicio, analise]),
          ),
        );
      },
    );

    final app = Scaffold(
      body: Stack(
        children: [
          // A luz do topo.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: larga ? 900 : 460,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, -1.3),
                  radius: larga ? 1 : 1.25,
                  colors: [cores.brilho, cores.brilho.withValues(alpha: 0)],
                ),
              ),
            ),
          ),
          Positioned.fill(child: SafeArea(bottom: false, child: conteudo)),
          // O conteúdo some aos poucos embaixo da barra, sem linha dura.
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 120,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [cores.fundo, cores.fundo.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: SafeArea(
              minimum: const EdgeInsets.only(bottom: 16),
              child: _Barra(
                aba: larga ? null : _aba,
                aoMudar: (i) => setState(() => _aba = i),
                aoAdicionar: _abrirFolha,
              ),
            ),
          ),
        ],
      ),
    );

    return AnnotatedRegion(
      value: escuro ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: ColoredBox(
        color: Colors.black,
        child: AnimatedBuilder(
          animation: _folha,
          child: app,
          builder: (context, filho) {
            final t = larga ? 0.0 : curvaFolha.transform(_folha.value);
            return Transform.scale(
              scale: 1 - 0.07 * t,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(32 * t),
                child: filho,
              ),
            );
          },
        ),
      ),
    );
  }
}

// Barra flutuante de vidro: Início, adicionar, Análise.
class _Barra extends StatelessWidget {
  final int? aba; // null no computador, onde só resta o botão de adicionar
  final ValueChanged<int> aoMudar;
  final VoidCallback aoAdicionar;
  const _Barra({
    required this.aba,
    required this.aoMudar,
    required this.aoAdicionar,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final adicionar = Toque(
      aoTocar: aoAdicionar,
      rotulo: 'Novo lançamento',
      raio: 28,
      escala: 0.92,
      child: Container(
        height: 56,
        width: aba == null ? null : 72,
        padding: EdgeInsets.symmetric(horizontal: aba == null ? 24 : 0),
        decoration: BoxDecoration(
          color: cores.tinta,
          borderRadius: BorderRadius.circular(28),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_rounded, color: cores.fundo, size: 28),
            if (aba == null) ...[
              const SizedBox(width: 8),
              Text(
                'Novo lançamento',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: cores.fundo,
                ),
              ),
            ],
          ],
        ),
      ),
    );
    if (aba == null) return adicionar;

    Widget botao(int i, IconData icone, String nome) => Toque(
      aoTocar: () => aoMudar(i),
      rotulo: nome,
      marcado: aba == i,
      raio: 28,
      child: SizedBox(
        width: 88,
        height: 56,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icone,
              size: 24,
              color: aba == i ? cores.tinta : cores.tintaSuave,
            ),
            const SizedBox(height: 2),
            Text(
              nome,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: aba == i ? cores.tinta : cores.tintaSuave,
              ),
            ),
          ],
        ),
      ),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(36),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: cores.superficie.withValues(alpha: 0.82),
            borderRadius: BorderRadius.circular(36),
            border: Border.all(color: cores.tinta.withValues(alpha: 0.07)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              botao(0, Icons.home_rounded, 'Início'),
              adicionar,
              botao(1, Icons.donut_small_rounded, 'Análise'),
            ],
          ),
        ),
      ),
    );
  }
}

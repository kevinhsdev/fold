// =====================================================================
// tela_analise.dart: para onde foi o dinheiro do mês.
// =====================================================================

import 'package:material_ui/material_ui.dart';
import 'carteira.dart';
import 'componentes.dart';
import 'graficos.dart';
import 'tela_inicio.dart' show SeletorDeMes;
import 'tema.dart';
import 'transacao.dart';

class TelaAnalise extends StatefulWidget {
  final Carteira carteira;
  final DateTime mes, hoje;
  final ValueChanged<DateTime> aoMudarMes;
  final bool comSeletor;
  const TelaAnalise({
    super.key,
    required this.carteira,
    required this.mes,
    required this.hoje,
    required this.aoMudarMes,
    required this.comSeletor,
  });

  @override
  State<TelaAnalise> createState() => _TelaAnaliseState();
}

class _TelaAnaliseState extends State<TelaAnalise> {
  String? _marcada; // categoria destacada na rosca

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final lista = widget.carteira.lista;
    final partes = porCategoria(doMes(lista, widget.mes));
    final total = partes.fold(0, (s, p) => s + p.value);
    final marcada = partes.any((p) => p.key == _marcada) ? _marcada : null;
    final valor = marcada == null
        ? total
        : partes.firstWhere((p) => p.key == marcada).value;

    TextStyle titulo() => TextStyle(
      fontSize: 18,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.3,
      color: cores.tinta,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 128),
      children: [
        SizedBox(
          height: 44,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Text(
                'Análise',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.8,
                  color: cores.tinta,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
        if (widget.comSeletor) ...[
          SeletorDeMes(
            mes: widget.mes,
            hoje: widget.hoje,
            lista: lista,
            aoMudar: widget.aoMudarMes,
          ),
          const SizedBox(height: 16),
        ],
        Cartao(
          child: partes.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 48),
                  child: Text(
                    'Sem gastos em ${nomeDoMes(widget.mes)}.\nQuando houver, eles aparecem aqui por categoria.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.45,
                      fontWeight: FontWeight.w500,
                      color: cores.tintaSuave,
                    ),
                  ),
                )
              : Column(
                  children: [
                    const SizedBox(height: 8),
                    Rosca(
                      key: ValueKey(widget.mes),
                      partes: partes,
                      marcada: marcada,
                      centro: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            marcada ?? 'Gastos',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: cores.tintaSuave,
                            ),
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            child: NumeroRolante(
                              formatarDinheiro(valor),
                              estilo: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.6,
                                color: cores.tinta,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    for (final p in partes)
                      _Linha(
                        categoria: p.key,
                        centavos: p.value,
                        fracao: p.value / total,
                        marcada: p.key == marcada,
                        aoTocar: () => setState(
                          () => _marcada = p.key == marcada ? null : p.key,
                        ),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 12),
        Cartao(
          recuo: const EdgeInsets.fromLTRB(12, 20, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text('Últimos seis meses', style: titulo()),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    for (final (nome, cor) in [
                      ('Entrou', cores.entrada),
                      ('Saiu', cores.gasto),
                    ]) ...[
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: cor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        nome,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: cores.tintaSuave,
                        ),
                      ),
                      const SizedBox(width: 16),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              BarrasDosMeses(
                lista: lista,
                mes: widget.mes,
                hoje: widget.hoje,
                aoEscolher: widget.aoMudarMes,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Linha extends StatelessWidget {
  final String categoria;
  final int centavos;
  final double fracao;
  final bool marcada;
  final VoidCallback aoTocar;
  const _Linha({
    required this.categoria,
    required this.centavos,
    required this.fracao,
    required this.marcada,
    required this.aoTocar,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final porcento = fracao < 0.01 ? '<1%' : '${(fracao * 100).round()}%';
    return Toque(
      aoTocar: aoTocar,
      rotulo: '$categoria: ${formatarDinheiro(centavos)}, $porcento',
      marcado: marcada,
      escala: 0.98,
      child: AnimatedContainer(
        duration: duracao(context, 180),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: marcada ? cores.relevo : cores.relevo.withValues(alpha: 0),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          children: [
            IconeCategoria(categoria, tamanho: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                categoria,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: cores.tinta,
                ),
              ),
            ),
            Text(
              formatarDinheiro(centavos),
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: cores.tinta,
                fontFeatures: algarismosFixos,
              ),
            ),
            SizedBox(
              width: 48,
              child: Text(
                porcento,
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: cores.tintaSuave,
                  fontFeatures: algarismosFixos,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

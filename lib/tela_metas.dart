// =====================================================================
// tela_metas.dart: para o que a pessoa está juntando dinheiro.
// =====================================================================

import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'componentes.dart';
import 'planejamento.dart';
import 'tema.dart';
import 'transacao.dart';
import 'tutorial.dart' show Marco;

class TelaMetas extends StatelessWidget {
  final List<Meta> metas;
  final DateTime hoje;
  final bool comTitulo;
  final VoidCallback aoCriar;
  final ValueChanged<Meta> aoAbrir;
  const TelaMetas({
    super.key,
    required this.metas,
    required this.hoje,
    required this.comTitulo,
    required this.aoCriar,
    required this.aoAbrir,
  });

  @override
  Widget build(BuildContext context) {
    final metas = this.metas.where((m) => !m.anual).toList();
    final guardado = metas.fold(0, (s, m) => s + m.guardado);
    final porMes = metas.fold(0, (s, m) => s + (m.porMes(hoje) ?? 0));
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 128),
      children: [
        if (comTitulo) ...[
          const TituloDaTela('Metas'),
          const SizedBox(height: 20),
        ],
        Marco(
          'metas',
          child: Cartao(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Guardado', style: letra(context, 14, suave: true)),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: NumeroRolante(
                    formatarDinheiro(guardado),
                    estilo: letra(context, 32, peso: 800),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  metas.isEmpty
                      ? 'Uma viagem, um curso, uma reserva: diga quanto custa e até quando, e o Fold calcula quanto guardar por mês.'
                      : porMes > 0
                      ? 'Guardando ${formatarDinheiro(porMes)} por mês, você chega em todas no prazo.'
                      : 'O valor guardado aqui não sai do seu saldo.',
                  style: letra(
                    context,
                    14,
                    peso: 500,
                    suave: true,
                  ).copyWith(height: 1.45),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (final m in metas) ...[
          _CartaoMeta(m, hoje: hoje, aoTocar: () => aoAbrir(m)),
          const SizedBox(height: 12),
        ],
        BotaoPrincipal(
          'Criar meta',
          aoTocar: aoCriar,
          discreto: metas.isNotEmpty,
        ),
      ],
    );
  }
}

class _CartaoMeta extends StatelessWidget {
  final Meta meta;
  final DateTime hoje;
  final VoidCallback aoTocar;
  const _CartaoMeta(this.meta, {required this.hoje, required this.aoTocar});

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final fracao = min(1.0, meta.guardado / meta.alvo);
    final porMes = meta.porMes(hoje);
    final prazo = meta.prazo;
    final frase = meta.falta == 0
        ? 'Você conseguiu!'
        : porMes == null
        ? 'Faltam ${formatarDinheiro(meta.falta)}'
        : prazo!.isBefore(mesDe(hoje))
        ? 'O prazo passou. Faltam ${formatarDinheiro(meta.falta)}'
        : '${formatarDinheiro(porMes)} por mês até ${mesCurto(prazo)} ${prazo.year}';
    return Toque(
      aoTocar: aoTocar,
      rotulo:
          'Meta ${meta.nome}: ${formatarDinheiro(meta.guardado)} de ${formatarDinheiro(meta.alvo)}. $frase',
      raio: 28,
      escala: 0.98,
      child: Cartao(
        child: Row(
          children: [
            SizedBox.square(
              dimension: 72,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: fracao),
                duration: duracao(context, 700),
                curve: curvaSaida,
                builder: (context, v, _) => Stack(
                  fit: StackFit.expand,
                  children: [
                    CircularProgressIndicator(
                      value: v,
                      strokeWidth: 8,
                      strokeCap: StrokeCap.round,
                      color: cores.entrada,
                      backgroundColor: cores.relevo,
                    ),
                    Center(
                      child: meta.falta == 0
                          ? Icon(
                              Icons.check_rounded,
                              color: cores.entrada,
                              size: 30,
                            )
                          : Text(
                              '${(v * 100).floor()}%',
                              style: letra(context, 15, peso: 800),
                            ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    meta.nome,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: letra(context, 17, peso: 800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${formatarDinheiro(meta.guardado)} de ${formatarDinheiro(meta.alvo)}',
                    style: letra(context, 14, peso: 700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    frase,
                    style: letra(
                      context,
                      13,
                      suave: true,
                      cor: meta.falta == 0 ? cores.entrada : null,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

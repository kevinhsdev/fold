// =====================================================================
// tela_inicio.dart: quanto sobrou no mês, o ritmo dos gastos e a lista.
// =====================================================================

import 'package:material_ui/material_ui.dart';
import 'carteira.dart';
import 'componentes.dart';
import 'graficos.dart';
import 'tema.dart';
import 'transacao.dart';

class TelaInicio extends StatelessWidget {
  final Carteira carteira;
  final DateTime mes, hoje;
  final int? recemCriado;
  final ValueChanged<DateTime> aoMudarMes;
  final ValueChanged<Transacao> aoEditar, aoApagar;
  final VoidCallback aoVerExemplos;

  const TelaInicio({
    super.key,
    required this.carteira,
    required this.mes,
    required this.hoje,
    required this.recemCriado,
    required this.aoMudarMes,
    required this.aoEditar,
    required this.aoApagar,
    required this.aoVerExemplos,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final lista = carteira.lista;
    final itens = doMes(lista, mes);

    // Agrupa por dia (a lista já vem ordenada).
    final dias = <List<Transacao>>[];
    for (final t in itens) {
      if (dias.isEmpty || !mesmoDia(dias.last.first.data, t.data)) {
        dias.add([]);
      }
      dias.last.add(t);
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 128),
      children: [
        Row(
          children: [
            const SizedBox(width: 4),
            Text(
              'Fold',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.8,
                color: cores.tinta,
              ),
            ),
            const Spacer(),
            Toque(
              aoTocar: () => trocarTema(context),
              rotulo: cores == Cores.escuro
                  ? 'Usar tema claro'
                  : 'Usar tema escuro',
              raio: 22,
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: cores.tinta.withValues(alpha: 0.08),
                ),
                child: Icon(
                  cores == Cores.escuro
                      ? Icons.light_mode_rounded
                      : Icons.dark_mode_rounded,
                  size: 20,
                  color: cores.tinta,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        SeletorDeMes(mes: mes, hoje: hoje, lista: lista, aoMudar: aoMudarMes),
        const SizedBox(height: 16),
        _Destaque(lista: lista, itens: itens),
        const SizedBox(height: 28),
        if (lista.isEmpty)
          _Vazio(aoVerExemplos: aoVerExemplos)
        else ...[
          if (carteira.temExemplos) ...[
            _AvisoDeExemplos(aoLimpar: carteira.limparExemplos),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              Expanded(
                child: _Total(
                  'Entrou',
                  somar(itens, entrada: true),
                  Icons.south_west_rounded,
                  cores.entrada,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _Total(
                  'Saiu',
                  somar(itens, entrada: false),
                  Icons.north_east_rounded,
                  cores.gasto,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          CartaoRitmo(lista: lista, mes: mes, hoje: hoje),
          const SizedBox(height: 32),
          if (dias.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                'Nada lançado em ${nomeDoMes(mes)}.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: cores.tintaSuave,
                ),
              ),
            ),
          for (final dia in dias) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    formatarDia(dia.first.data, hoje),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: cores.tinta,
                    ),
                  ),
                  Text(
                    formatarDinheiro(saldo(dia)),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: cores.tintaSuave,
                      fontFeatures: algarismosFixos,
                    ),
                  ),
                ],
              ),
            ),
            Cartao(
              recuo: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final t in dia)
                    _Item(
                      t,
                      key: ValueKey(t.id),
                      novo: t.id == recemCriado,
                      aoEditar: () => aoEditar(t),
                      aoApagar: () => aoApagar(t),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
        ],
      ],
    );
  }
}

// "‹ Dezembro ›": vai do primeiro mês com lançamento até o mês atual.
class SeletorDeMes extends StatelessWidget {
  final DateTime mes, hoje;
  final List<Transacao> lista;
  final ValueChanged<DateTime> aoMudar;
  const SeletorDeMes({
    super.key,
    required this.mes,
    required this.hoje,
    required this.lista,
    required this.aoMudar,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final primeiro = lista.isEmpty ? mesDe(hoje) : mesDe(lista.last.data);

    Widget seta(int passo, IconData icone, String rotulo, bool ativa) => Toque(
      aoTocar: ativa ? () => aoMudar(somarMeses(mes, passo)) : null,
      rotulo: rotulo,
      raio: 22,
      child: SizedBox.square(
        dimension: 44,
        child: Icon(
          icone,
          size: 24,
          color: cores.tinta.withValues(alpha: ativa ? 1 : 0.25),
        ),
      ),
    );

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        seta(
          -1,
          Icons.chevron_left_rounded,
          'Mês anterior',
          mes.isAfter(primeiro),
        ),
        SizedBox(
          width: 156,
          child: Text(
            tituloDoMes(mes, hoje),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: cores.tinta,
            ),
          ),
        ),
        seta(
          1,
          Icons.chevron_right_rounded,
          'Próximo mês',
          mes.isBefore(mesDe(hoje)),
        ),
      ],
    );
  }
}

class _Destaque extends StatelessWidget {
  final List<Transacao> lista, itens;
  const _Destaque({required this.lista, required this.itens});

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final sobrou = saldo(itens);
    return Column(
      children: [
        Text(
          sobrou < 0 ? 'Gastou a mais' : 'Sobrou no mês',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: cores.tinta.withValues(alpha: 0.75),
          ),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 9, right: 6),
                child: Text(
                  'R\$',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: cores.tinta.withValues(alpha: 0.75),
                  ),
                ),
              ),
              NumeroRolante(
                formatarNumero(sobrou),
                estilo: TextStyle(
                  fontSize: 60,
                  height: 1.15,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -2.4,
                  color: sobrou < 0 ? cores.gasto : cores.tinta,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: cores.tinta.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            'Saldo total  ${formatarDinheiro(saldo(lista))}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: cores.tinta,
              fontFeatures: algarismosFixos,
            ),
          ),
        ),
      ],
    );
  }
}

class _Total extends StatelessWidget {
  final String nome;
  final int centavos;
  final IconData icone;
  final Color cor;
  const _Total(this.nome, this.centavos, this.icone, this.cor);

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    return Cartao(
      recuo: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icone, size: 18, color: cor),
              const SizedBox(width: 6),
              Text(
                nome,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: cores.tintaSuave,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: NumeroRolante(
              formatarDinheiro(centavos),
              estilo: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
                color: cores.tinta,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Item extends StatelessWidget {
  final Transacao t;
  final bool novo;
  final VoidCallback aoEditar, aoApagar;
  const _Item(
    this.t, {
    super.key,
    required this.novo,
    required this.aoEditar,
    required this.aoApagar,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final valor = '${t.ehEntrada ? '+' : '−'} ${formatarDinheiro(t.centavos)}';
    final linha = Dismissible(
      key: ValueKey(t.id),
      direction: DismissDirection.endToStart,
      dismissThresholds: const {DismissDirection.endToStart: 0.35},
      onDismissed: (_) => aoApagar(),
      background: Container(
        color: cores.gasto,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        child: Icon(Icons.delete_rounded, color: cores.superficie),
      ),
      child: Toque(
        aoTocar: aoEditar,
        rotulo:
            '${t.descricao}, ${t.categoria}, ${t.ehEntrada ? 'entrada' : 'gasto'} de ${formatarDinheiro(t.centavos)}. Toque para editar',
        escala: 0.985,
        child: ColoredBox(
          color: cores.superficie,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            child: Row(
              children: [
                IconeCategoria(t.categoria),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.descricao,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: cores.tinta,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        t.categoria,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: cores.tintaSuave,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  valor,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    // Gasto fica neutro: vermelho em todo almoço parece bronca.
                    color: t.ehEntrada ? cores.entrada : cores.tinta,
                    fontFeatures: algarismosFixos,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!novo) return linha;
    // Só o lançamento recém-criado abre espaço para entrar na lista.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duracao(context, 380),
      curve: curvaSaida,
      builder: (context, v, filho) => ClipRect(
        child: Align(
          heightFactor: v,
          child: Opacity(opacity: v, child: filho),
        ),
      ),
      child: linha,
    );
  }
}

class _AvisoDeExemplos extends StatelessWidget {
  final VoidCallback aoLimpar;
  const _AvisoDeExemplos({required this.aoLimpar});

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 4, 4, 4),
      decoration: BoxDecoration(
        color: cores.tinta.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Você está vendo exemplos',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: cores.tinta,
              ),
            ),
          ),
          Toque(
            aoTocar: aoLimpar,
            rotulo: 'Limpar exemplos',
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: cores.superficie,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                'Limpar',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: cores.tinta,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Vazio extends StatelessWidget {
  final VoidCallback aoVerExemplos;
  const _Vazio({required this.aoVerExemplos});

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    return Cartao(
      recuo: const EdgeInsets.fromLTRB(24, 32, 24, 24),
      child: Column(
        children: [
          // Uma amostra das categorias, sobrepostas.
          SizedBox(
            width: 56 + 3 * 46,
            height: 56,
            child: Stack(
              children: [
                for (final (i, c) in const [
                  'Alimentação',
                  'Transporte',
                  'Moradia',
                  'Lazer',
                ].indexed)
                  Positioned(
                    left: i * 46,
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: cores.superficie,
                        border: Border.all(color: cores.superficie, width: 3),
                      ),
                      child: IconeCategoria(c, tamanho: 50),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Para onde vai o seu dinheiro?',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              color: cores.tinta,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Toque no + e lance o primeiro gasto. Tudo fica salvo só neste aparelho.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              height: 1.45,
              fontWeight: FontWeight.w500,
              color: cores.tintaSuave,
            ),
          ),
          const SizedBox(height: 24),
          Toque(
            aoTocar: aoVerExemplos,
            rotulo: 'Ver com exemplos',
            raio: 26,
            child: Container(
              height: 52,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: cores.relevo,
                borderRadius: BorderRadius.circular(26),
              ),
              child: Text(
                'Ver com exemplos',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: cores.tinta,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

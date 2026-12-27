// =====================================================================
// tela_inicio.dart: quanto dá para gastar hoje, o que pede atenção agora,
// os cartões e o mês, com o ritmo dos gastos e a lista.
// =====================================================================

import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'assinaturas.dart';
import 'avisos.dart';
import 'bancos.dart';
import 'carteira.dart';
import 'componentes.dart';
import 'conta.dart';
import 'descobertas.dart';
import 'folha_conta.dart' show descreverConta;
import 'folha_descobertas.dart' show descreverAlarme, descreverPrazo;
import 'folha_trabalho.dart' show SeletorDeLado;
import 'graficos.dart';
import 'planejamento.dart';
import 'simulador.dart';
import 'tema.dart';
import 'transacao.dart';
import 'tutorial.dart' show Marco;

class TelaInicio extends StatelessWidget {
  final Carteira carteira;
  final Conta conta;
  final Avisos avisos;
  final DateTime mes, hoje;
  final int? recemCriado;
  final ValueChanged<DateTime> aoMudarMes;
  final ValueChanged<Transacao> aoEditar, aoApagar;
  final VoidCallback aoVerExemplos,
      aoVerTutorial,
      aoAbrirConta,
      aoImportar,
      aoVerContas,
      aoVerChegadas,
      aoSimular,
      aoExplicar,
      aoInformarSaldo,
      aoVerAnalise;
  final void Function(CartaoDeCredito, DateTime) aoAbrirCartao;
  final ValueChanged<Assinatura> aoAbrirAssinatura;
  final ValueChanged<Estranha> aoAbrirEstranha;
  final ValueChanged<Transacao> aoAbrirGolpe;
  final ValueChanged<Meta> aoAbrirMeta;
  final VoidCallback aoFalar, aoVerSalario, aoRetirar;
  final int adiante; // meses à frente no seletor

  const TelaInicio({
    super.key,
    required this.carteira,
    required this.conta,
    required this.avisos,
    required this.aoVerChegadas,
    required this.aoAbrirConta,
    required this.mes,
    required this.hoje,
    required this.recemCriado,
    required this.aoMudarMes,
    required this.aoEditar,
    required this.aoApagar,
    required this.aoVerExemplos,
    required this.aoVerTutorial,
    required this.aoImportar,
    required this.aoVerContas,
    required this.aoSimular,
    required this.aoExplicar,
    required this.aoInformarSaldo,
    required this.aoVerAnalise,
    required this.aoAbrirCartao,
    required this.aoAbrirAssinatura,
    required this.aoAbrirEstranha,
    required this.aoAbrirGolpe,
    required this.aoAbrirMeta,
    required this.aoFalar,
    required this.aoVerSalario,
    required this.aoRetirar,
    this.adiante = 0,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final panorama = carteira.panorama(hoje);
    final lista = carteira.lista;
    final itens = doMes(lista, mes);
    final (:entrou, :saiu) = panorama.movimento(mes);
    final simulador = carteira.simulador(hoje);
    final noTrabalho = carteira.lado == Lado.trabalho;

    // Agrupa por dia (a lista já vem ordenada).
    final dias = <List<Transacao>>[];
    for (final t in itens) {
      if (dias.isEmpty || !mesmoDia(dias.last.first.data, t.data)) {
        dias.add([]);
      }
      dias.last.add(t);
    }

    final seletor = SeletorDeMes(
      mes: mes,
      hoje: hoje,
      lista: lista,
      adiante: adiante,
      aoMudar: aoMudarMes,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 128),
      children: [
        Row(
          children: [
            const SizedBox(width: 4),
            Image.asset(
              'assets/icone.png',
              width: 32,
              filterQuality: FilterQuality.medium,
              excludeFromSemantics: true, // o nome ao lado já diz
            ),
            const SizedBox(width: 10),
            // Encolhe em tela estreita, para os botões caberem.
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'Fold',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.8,
                    color: cores.tinta,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            _BotaoDoTopo(
              Icons.question_mark_rounded,
              'Como usar o Fold',
              aoVerTutorial,
            ),
            const SizedBox(width: 8),
            if (conta.disponivel) ...[
              _BotaoDoTopo(
                descreverConta(conta.estado).$1,
                conta.conectada
                    ? 'Conta: ${descreverConta(conta.estado).$2}'
                    : descreverConta(conta.estado).$2,
                aoAbrirConta,
              ),
              const SizedBox(width: 8),
            ],
            Marco(
              'importar',
              child: _BotaoDoTopo(
                Icons.upload_file_rounded,
                'Importar extrato ou planilha',
                aoImportar,
              ),
            ),
            const SizedBox(width: 8),
            _BotaoDoTopo(
              cores == Cores.escuro
                  ? Icons.light_mode_rounded
                  : Icons.dark_mode_rounded,
              cores == Cores.escuro ? 'Usar tema claro' : 'Usar tema escuro',
              () => trocarTema(context),
            ),
          ],
        ),
        const SizedBox(height: 20),
        SeletorDeLado(carteira),
        if (lista.isEmpty && !noTrabalho) ...[
          seletor,
          const SizedBox(height: 16),
          _Destaque(entrou - saiu, total: panorama.saldoHoje),
          const SizedBox(height: 28),
          _agora(context, panorama),
          _Vazio(aoVerExemplos: aoVerExemplos, aoImportar: aoImportar),
        ] else ...[
          if (noTrabalho) ...[
            _Negocio(
              nome: carteira.nomeDoTrabalho,
              saldo: panorama.saldoHoje,
              doMes: saldo(
                doMes(lista, mesDe(hoje)).where((t) => !t.ehRetirada),
              ),
              aoInformarSaldo: aoInformarSaldo,
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: _Destacado('Salário próprio', switch (salarioProprio(
                    carteira.todas,
                    hoje,
                  )?.sugerido) {
                    null || 0 => 'Quanto dá para tirar por mês',
                    final s => 'Até ${formatarDinheiro(s)} por mês',
                  }, aoTocar: aoVerSalario),
                ),
                const SizedBox(width: 12),
                _Quadrado(Icons.payments_rounded, 'Retirar', aoRetirar),
              ],
            ),
          ] else ...[
            Marco(
              'livre',
              child: _Livre(
                simulador.livre,
                // Sem saber o saldo, qualquer número aqui seria chute.
                semSaldo:
                    simulador.panorama.saldoHoje <= 0 &&
                    !simulador.panorama.lista.any(
                      (t) => t.descricao == nomeDoAcerto,
                    ),
                total: panorama.saldoHoje,
                aoExplicar: aoExplicar,
                aoInformarSaldo: aoInformarSaldo,
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: Marco(
                    'ese',
                    child: _Destacado(
                      'E se eu comprar?',
                      'Veja se cabe antes de pagar',
                      aoTocar: aoSimular,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                _Quadrado(Icons.mic_rounded, 'Falar', aoFalar),
              ],
            ),
          ],
          const SizedBox(height: 12),
          _agora(context, panorama),
          if (carteira.temExemplos) ...[
            _AvisoDeExemplos(aoLimpar: carteira.limparExemplos),
            const SizedBox(height: 12),
          ],
          // No negócio, só mostra cartão se alguma compra de lá foi nele.
          if (carteira.cartoes.isNotEmpty &&
              (carteira.lado != Lado.trabalho ||
                  lista.any((t) => t.cartao != null))) ...[
            _Cartoes(
              panorama,
              melhor: simulador.melhorCartao(),
              aoAbrir: aoAbrirCartao,
              aoVerTodos: () => aoAbrirCartao(
                panorama.cartoes.first,
                panorama.cartoes.first.faturaDe(hoje),
              ),
            ),
            const SizedBox(height: 12),
          ],
          const SizedBox(height: 12),
          seletor,
          const SizedBox(height: 8),
          _Destaque(entrou - saiu),
          if (panorama.cartoes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Compra no cartão conta no mês em que a fatura vence.',
                textAlign: TextAlign.center,
                style: letra(
                  context,
                  13,
                  cor: cores.tinta.withValues(alpha: 0.75),
                ),
              ),
            ),
          const SizedBox(height: 20),
          Marco(
            'mes',
            child: Row(
              children: [
                Expanded(
                  child: _Total(
                    'Entrou',
                    entrou,
                    Icons.south_west_rounded,
                    cores.entrada,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _Total(
                    'Saiu',
                    saiu,
                    Icons.north_east_rounded,
                    cores.gasto,
                  ),
                ),
              ],
            ),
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
                    Marco(
                      t.id == recemCriado ? 'recem' : 'item-${t.id}',
                      key: ValueKey(t.id),
                      child: _Item(
                        t,
                        novo: t.id == recemCriado,
                        cartao: carteira.cartoes
                            .where((c) => c.codigo == t.cartao)
                            .firstOrNull
                            ?.nome,
                        aoEditar: () => aoEditar(t),
                        aoApagar: () => aoApagar(t),
                      ),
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

  // No máximo três avisos, do mais urgente para o menos. Sem nada a dizer, a
  // parte some.
  Widget _agora(BuildContext context, Panorama panorama) {
    final contas = _vencendo(context, panorama);
    final subiu =
        acharAssinaturas(
              carteira.lista,
              carteira.fixas,
              hoje,
              ignoradas: carteira.naoAssina,
            )
            .where(
              (a) =>
                  a.aumento != null &&
                  !a.aumento!.mes.isBefore(somarMeses(mesDe(hoje), -1)),
            )
            .firstOrNull;
    final cores = Cores.de(context);
    final estranhas = acharEstranhas(
      carteira.lista,
      [
        for (final f in carteira.todasFixas) f.codigo,
        for (final m in carteira.metas) m.codigo,
      ],
      hoje,
      conhecidos: carteira.conhecidos,
    );
    final golpes = carteira.lista.where((t) => t.detalhes?.golpe ?? false);
    // O que está quase acabando: a troca em 3 dias, a garantia em 15.
    final prazo = prazosAbertos(
      carteira.lista,
      hoje,
    ).where((p) => p.dias <= (p.troca ? 3 : 15)).firstOrNull;
    final doAno = carteira.lado == Lado.trabalho
        ? null
        : carteira.metas
              .where((m) => m.anual && !m.prazo!.isAfter(mesDe(hoje)))
              .firstOrNull;
    final linhas = [
      for (final t in golpes.take(1))
        LinhaDeItem(
          icone: IconeRedondo(Icons.gpp_maybe_rounded, cor: cores.gasto),
          titulo: t.descricao,
          detalhe: t.cartao != null
              ? 'Contestando a compra'
              : switch (restaParaContestar(t, hoje)) {
                  > 1 && final dias => 'Faltam $dias dias para contestar',
                  1 => 'Último dia para contestar',
                  _ => 'O prazo de contestação passou',
                },
          corDoDetalhe: cores.gasto,
          valor: formatarDinheiro(t.centavos),
          aoTocar: () => aoAbrirGolpe(t),
        ),
      for (final e in estranhas.take(1))
        LinhaDeItem(
          icone: IconeRedondo(Icons.priority_high_rounded, cor: cores.gasto),
          titulo: e.t.descricao,
          detalhe: descreverAlarme(e),
          corDoDetalhe: cores.gasto,
          valor: formatarDinheiro(e.t.centavos * (e.t.parcela?.total ?? 1)),
          aoTocar: () => aoAbrirEstranha(e),
        ),
      if (contas != null && contas.atrasou) contas.linha,
      ?_chegou(context),
      if (contas != null && !contas.atrasou) contas.linha,
      if (prazo != null)
        LinhaDeItem(
          icone: IconeRedondo(
            prazo.troca
                ? Icons.assignment_return_rounded
                : Icons.verified_rounded,
          ),
          titulo: prazo.t.descricao,
          detalhe: descreverPrazo(prazo),
          valor: formatarDinheiro(prazo.t.centavos),
          aoTocar: () => aoEditar(prazo.t),
        ),
      if (doAno != null)
        LinhaDeItem(
          icone: const IconeRedondo(Icons.event_repeat_rounded),
          titulo: doAno.nome,
          detalhe: 'Conta do ano: vence este mês',
          valor: formatarDinheiro(doAno.alvo),
          aoTocar: () => aoAbrirMeta(doAno),
        ),
      if (subiu != null)
        LinhaDeItem(
          icone: IconeCategoria(subiu.ultima.categoria, tamanho: 40),
          titulo: subiu.ultima.descricao,
          detalhe: 'Subiu ${formatarDinheiro(subiu.aumento!.quanto)}',
          corDoDetalhe: cores.gasto,
          valor: formatarDinheiro(subiu.porMes),
          aoTocar: () => aoAbrirAssinatura(subiu),
        ),
      ?_limite(context),
    ].take(3).toList();
    if (linhas.isEmpty) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Cartao(
        recuo: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Column(children: linhas),
      ),
    );
  }

  // O que o banco avisou e espera conferência, ou o convite para ligar isso.
  Widget? _chegou(BuildContext context) {
    final itens = avisos.chegadas;
    final convidar = avisos.disponivel && !avisos.ativo && !avisos.dispensado;
    if (itens.isEmpty && !convidar) return null;
    final cores = Cores.de(context);
    final bancosDaqui = {for (final c in itens) c.banco};
    final um = bancosDaqui.length == 1
        ? bancos[bancosDaqui.single]?.nome
        : null;
    return LinhaDeItem(
      icone: um != null
          ? marcaDoBanco(bancosDaqui.single!)
          : IconeRedondo(
              Icons.notifications_active_rounded,
              cor: cores.entrada,
            ),
      titulo: itens.isEmpty
          ? 'Anotar gastos sozinho'
          : itens.length == 1
          ? itens.single.linha.descricao
          : '${itens.length} lançamentos chegaram',
      detalhe: itens.isEmpty
          ? 'Pela notificação do banco'
          : um == null
          ? 'Toque para conferir'
          : '$um · toque para conferir',
      // Vários juntos misturam gasto e Pix recebido: somar enganaria.
      valor: itens.length == 1
          ? formatarDinheiro(itens.single.linha.centavos)
          : '',
      aoTocar: aoVerChegadas,
    );
  }

  // O que atrasou ou vence nos próximos três dias.
  ({Widget linha, bool atrasou})? _vencendo(
    BuildContext context,
    Panorama panorama,
  ) {
    final limite = DateTime(hoje.year, hoje.month, hoje.day + 3);
    // Perto do fim do mês, a conta do dia 1º também está chegando.
    final perto = panorama
        .compromissos(mesDe(limite))
        .where((c) => !c.pago && !c.ehEntrada && !c.vencimento.isAfter(limite))
        .toList();
    if (perto.isEmpty) return null;
    final cores = Cores.de(context);
    final atrasou = perto.any((c) => c.atrasado(hoje));
    final total = formatarDinheiro(perto.fold(0, (s, c) => s + c.centavos));
    final titulo = perto.length == 1
        ? perto.single.titulo
        : '${perto.length} contas para pagar';
    final detalhe = perto.length == 1
        ? perto.single.situacao(hoje)
        : atrasou
        ? 'Tem conta atrasada'
        : 'Vencem nos próximos dias';
    return (
      atrasou: atrasou,
      linha: LinhaDeItem(
        icone: IconeRedondo(
          atrasou ? Icons.error_rounded : Icons.event_rounded,
          cor: atrasou ? cores.gasto : null,
        ),
        titulo: titulo,
        detalhe: detalhe,
        corDoDetalhe: atrasou ? cores.gasto : null,
        valor: total,
        aoTocar: aoVerContas,
      ),
    );
  }

  // O limite de categoria mais perto de estourar, ou já estourado.
  Widget? _limite(BuildContext context) {
    if (carteira.lado == Lado.trabalho) return null;
    final atual = mesDe(hoje);
    final perto = [
      for (final MapEntry(key: nome, value: limite) in carteira.limites.entries)
        (
          nome: nome,
          limite: limite,
          gasto: gastoDaCategoria(carteira.listaDaPessoa, atual, nome),
        ),
    ].where((l) => situacaoDoLimite(l.gasto, l.limite) != Situacao.tranquilo);
    if (perto.isEmpty) return null;
    final l = perto.reduce(
      (a, b) => b.gasto / b.limite > a.gasto / a.limite ? b : a,
    );
    final passou = l.gasto > l.limite;
    return LinhaDeItem(
      icone: IconeCategoria(l.nome, tamanho: 40),
      titulo: l.nome,
      detalhe: passou ? 'Passou do limite do mês' : 'Perto do limite do mês',
      corDoDetalhe: passou ? Cores.de(context).gasto : null,
      valor: formatarDinheiro(l.gasto),
      aoTocar: aoVerAnalise,
    );
  }
}

class _BotaoDoTopo extends StatelessWidget {
  final IconData icone;
  final String rotulo;
  final VoidCallback aoTocar;
  const _BotaoDoTopo(this.icone, this.rotulo, this.aoTocar);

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
          color: cores.tinta.withValues(alpha: 0.08),
        ),
        child: AnimatedSwitcher(
          duration: duracao(context, 180),
          child: Icon(
            icone,
            key: ValueKey(icone),
            size: 20,
            color: cores.tinta,
          ),
        ),
      ),
    );
  }
}

// "‹ Dezembro ›": vai do primeiro mês com lançamento até o atual, ou até a
// última parcela a vencer.
class SeletorDeMes extends StatelessWidget {
  final DateTime mes, hoje;
  final List<Transacao> lista;
  final int adiante; // quantos meses à frente dá para ir
  final ValueChanged<DateTime> aoMudar;
  const SeletorDeMes({
    super.key,
    required this.mes,
    required this.hoje,
    required this.lista,
    this.adiante = 0,
    required this.aoMudar,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final atual = mesDe(hoje);
    final datas = [atual, if (lista.isNotEmpty) mesDe(lista.last.data)];
    final primeiro = datas.reduce((a, b) => a.isBefore(b) ? a : b);
    final ultimo = [
      somarMeses(atual, adiante),
      if (lista.isNotEmpty) mesDe(lista.first.data),
    ].reduce((a, b) => a.isAfter(b) ? a : b);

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
          mes.isBefore(ultimo),
        ),
      ],
    );
  }
}

// O número que manda na tela.
class _NumeroGrande extends StatelessWidget {
  final int centavos;
  final double tamanho;
  final Color? cor;
  const _NumeroGrande(this.centavos, {this.tamanho = 60, this.cor});

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(top: tamanho * 0.15, right: tamanho * 0.1),
            child: Text(
              'R\$',
              style: TextStyle(
                fontSize: tamanho * 0.4,
                fontWeight: FontWeight.w700,
                color: cores.tinta.withValues(alpha: 0.75),
              ),
            ),
          ),
          NumeroRolante(
            formatarNumero(centavos),
            estilo: TextStyle(
              fontSize: tamanho,
              height: 1.15,
              fontWeight: FontWeight.w800,
              letterSpacing: -tamanho * 0.04,
              color: cor ?? cores.tinta,
            ),
          ),
        ],
      ),
    );
  }
}

class _Etiqueta extends StatelessWidget {
  final String texto;
  final IconData? icone;
  const _Etiqueta(this.texto, {this.icone});

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: cores.tinta.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: Text(texto, style: letra(context, 13, peso: 700))),
          if (icone != null) ...[
            const SizedBox(width: 4),
            Icon(icone, size: 16, color: cores.tinta),
          ],
        ],
      ),
    );
  }
}

// "Livre para gastar hoje". Tocar mostra a conta inteira.
class _Livre extends StatelessWidget {
  final Livre livre;
  final bool semSaldo;
  final int total;
  final VoidCallback aoExplicar, aoInformarSaldo;
  const _Livre(
    this.livre, {
    required this.semSaldo,
    required this.total,
    required this.aoExplicar,
    required this.aoInformarSaldo,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final apoio = letra(context, 15, cor: cores.tinta.withValues(alpha: 0.75));
    if (semSaldo) {
      return Toque(
        aoTocar: aoInformarSaldo,
        rotulo: 'Informar quanto você tem no banco',
        raio: 28,
        child: Column(
          children: [
            Text(
              'Quanto você tem no banco?',
              textAlign: TextAlign.center,
              style: letra(context, 28, peso: 800).copyWith(height: 1.2),
            ),
            const SizedBox(height: 8),
            Text(
              'Com o saldo de hoje, eu digo quanto dá para gastar por dia.',
              textAlign: TextAlign.center,
              style: apoio.copyWith(height: 1.4),
            ),
            const SizedBox(height: 14),
            const _Etiqueta('Informar', icone: Icons.chevron_right_rounded),
          ],
        ),
      );
    }
    final motivo = livre.total <= 0
        ? 'Falta dinheiro até o fim de ${nomeDoMes(livre.mes)}'
        : 'Você já usou os ${formatarDinheiro(livre.porDia)} de hoje';
    return Column(
      children: [
        Toque(
          aoTocar: aoExplicar,
          rotulo: livre.hoje > 0
              ? 'Livre para gastar hoje: ${formatarDinheiro(livre.hoje)}. Ver a conta'
              : 'Hoje, melhor não gastar. $motivo. Ver a conta',
          raio: 28,
          child: Column(
            children: [
              if (livre.hoje > 0) ...[
                Text('Livre para gastar hoje', style: apoio),
                const SizedBox(height: 4),
                _NumeroGrande(livre.hoje),
              ] else ...[
                Text(
                  'Hoje, melhor não gastar',
                  textAlign: TextAlign.center,
                  style: letra(context, 28, peso: 800).copyWith(height: 1.2),
                ),
                const SizedBox(height: 8),
                Text(motivo, textAlign: TextAlign.center, style: apoio),
              ],
              const SizedBox(height: 10),
              const _Etiqueta('Por quê?', icone: Icons.chevron_right_rounded),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Saldo total  ${formatarDinheiro(total)}',
          style: letra(context, 13, cor: cores.tinta.withValues(alpha: 0.75)),
        ),
      ],
    );
  }
}

// O lado do negócio: quanto há lá e quanto o mês deixou.
class _Negocio extends StatelessWidget {
  final String nome;
  final int saldo, doMes;
  final VoidCallback aoInformarSaldo;
  const _Negocio({
    required this.nome,
    required this.saldo,
    required this.doMes,
    required this.aoInformarSaldo,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final apoio = letra(context, 15, cor: cores.tinta.withValues(alpha: 0.75));
    return Toque(
      aoTocar: aoInformarSaldo,
      rotulo: 'Em $nome: ${formatarDinheiro(saldo)}. Acertar o saldo',
      raio: 28,
      child: Column(
        children: [
          Text('Em $nome', style: apoio),
          const SizedBox(height: 4),
          _NumeroGrande(saldo),
          const SizedBox(height: 10),
          const _Etiqueta('Acertar saldo', icone: Icons.chevron_right_rounded),
          const SizedBox(height: 10),
          Text(
            doMes < 0
                ? 'Prejuízo do mês: ${formatarDinheiro(-doMes)}'
                : 'Lucro do mês: ${formatarDinheiro(doMes)}',
            style: letra(context, 13, cor: apoio.color),
          ),
        ],
      ),
    );
  }
}

// O app aberto na tela de fora do Z Flip.
class ResumoDeFora extends StatelessWidget {
  final Livre livre;
  final VoidCallback aoFalar, aoLancar, aoSimular;
  const ResumoDeFora(
    this.livre, {
    super.key,
    required this.aoFalar,
    required this.aoLancar,
    required this.aoSimular,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      children: [
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              children: [
                Text(
                  livre.hoje > 0
                      ? 'Livre para gastar hoje'
                      : 'Hoje, melhor não gastar',
                  style: letra(context, 15, suave: true),
                ),
                const SizedBox(height: 4),
                _NumeroGrande(max(0, livre.hoje)),
              ],
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 10,
          children: [
            _Quadrado(Icons.mic_rounded, 'Falar', aoFalar),
            _Quadrado(Icons.add_rounded, 'Anotar', aoLancar),
            _Quadrado(Icons.help_rounded, 'Posso?', aoSimular),
          ],
        ),
      ],
    ),
  );
}

// O botão ao lado do destaque.
class _Quadrado extends StatelessWidget {
  final IconData icone;
  final String texto;
  final VoidCallback aoTocar;
  const _Quadrado(this.icone, this.texto, this.aoTocar);

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    return Toque(
      aoTocar: aoTocar,
      rotulo: texto,
      raio: 28,
      child: Container(
        width: 80,
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: BoxDecoration(
          color: cores.superficie,
          borderRadius: BorderRadius.circular(28),
        ),
        child: Column(
          children: [
            Icon(icone, color: cores.tinta),
            const SizedBox(height: 4),
            Text(texto, maxLines: 1, style: letra(context, 13, peso: 700)),
          ],
        ),
      ),
    );
  }
}

class _Destacado extends StatelessWidget {
  final String titulo, detalhe;
  final VoidCallback aoTocar;
  const _Destacado(this.titulo, this.detalhe, {required this.aoTocar});

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final cor = cores.fundo;
    return Toque(
      aoTocar: aoTocar,
      rotulo: '$titulo ${titulo.endsWith('?') ? '' : '. '}$detalhe',
      raio: 28,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          color: cores.entrada,
          borderRadius: BorderRadius.circular(28),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titulo, style: letra(context, 18, peso: 800, cor: cor)),
                  const SizedBox(height: 2),
                  Text(detalhe, style: letra(context, 13, cor: cor)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Icon(Icons.arrow_forward_rounded, color: cor),
          ],
        ),
      ),
    );
  }
}

// A fatura aberta de cada cartão, e qual usar hoje.
class _Cartoes extends StatelessWidget {
  static const _quantos = 3;
  final Panorama panorama;
  final CartaoDeCredito? melhor;
  final void Function(CartaoDeCredito, DateTime) aoAbrir;
  final VoidCallback aoVerTodos;
  const _Cartoes(
    this.panorama, {
    required this.melhor,
    required this.aoAbrir,
    required this.aoVerTodos,
  });

  @override
  Widget build(BuildContext context) {
    final hoje = panorama.hoje;
    final varios = panorama.cartoes.length > 1;
    final faturas =
        [for (final c in panorama.cartoes) panorama.fatura(c, c.faturaDe(hoje))]
          ..sort((a, b) {
            if (a.cartao == melhor) return -1;
            return b.cartao == melhor ? 1 : b.total.compareTo(a.total);
          });
    return Cartao(
      recuo: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Column(
        children: [
          for (final f in faturas.take(_quantos))
            LinhaDeItem(
              icone: MiniCartao(f.cartao),
              titulo: f.cartao.nome,
              detalhe: varios && f.cartao == melhor
                  ? 'Melhor para comprar hoje'
                  : 'Fatura fecha em ${f.fechamento.day}/${f.fechamento.month}',
              corDoDetalhe: varios && f.cartao == melhor
                  ? Cores.de(context).entrada
                  : null,
              valor: formatarDinheiro(f.total),
              aoTocar: () => aoAbrir(f.cartao, f.mes),
            ),
          if (faturas.length > _quantos)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Pilula(
                'Ver os ${faturas.length} cartões',
                aoTocar: aoVerTodos,
              ),
            ),
        ],
      ),
    );
  }
}

// Quanto sobrou no mês escolhido.
class _Destaque extends StatelessWidget {
  final int sobrou;
  final int? total; // só no app vazio, quando ele é o número da tela
  const _Destaque(this.sobrou, {this.total});

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    return Column(
      children: [
        Text(
          sobrou < 0 ? 'Gastou a mais' : 'Sobrou no mês',
          style: letra(context, 15, cor: cores.tinta.withValues(alpha: 0.75)),
        ),
        const SizedBox(height: 4),
        _NumeroGrande(
          sobrou,
          tamanho: total == null ? 36 : 60,
          cor: sobrou < 0 ? cores.gasto : null,
        ),
        if (total case final t?) ...[
          const SizedBox(height: 10),
          _Etiqueta('Saldo total  ${formatarDinheiro(t)}'),
        ],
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
  final String? cartao;
  final VoidCallback aoEditar, aoApagar;
  const _Item(
    this.t, {

    required this.novo,
    this.cartao,
    required this.aoEditar,
    required this.aoApagar,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final parcela = t.parcela;
    final detalhe = [
      t.categoria,
      if (parcela != null) '${parcela.numero} de ${parcela.total}',
      ?cartao,
      if (t.devedor != null) '${t.devedor} me deve',
    ].join(' · ');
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
            '${t.descricao}, $detalhe, ${t.ehEntrada ? 'entrada' : 'gasto'} de ${formatarDinheiro(t.centavos)}. Toque para editar',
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
                        detalhe,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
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
  final VoidCallback aoVerExemplos, aoImportar;
  const _Vazio({required this.aoVerExemplos, required this.aoImportar});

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
            'Toque no + e lance o primeiro gasto, ou traga o extrato do banco ou a sua planilha. Tudo fica salvo neste aparelho, mesmo sem internet.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              height: 1.45,
              fontWeight: FontWeight.w500,
              color: cores.tintaSuave,
            ),
          ),
          const SizedBox(height: 24),
          BotaoPrincipal(
            'Trazer extrato ou planilha',
            aoTocar: aoImportar,
            discreto: true,
          ),
          const SizedBox(height: 8),
          BotaoPrincipal(
            'Ver com exemplos',
            aoTocar: aoVerExemplos,
            discreto: true,
          ),
        ],
      ),
    );
  }
}

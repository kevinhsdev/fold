// =====================================================================
// tela_inicio.dart: quanto dá para gastar hoje, o que pede atenção agora,
// os cartões e o mês, com o ritmo dos gastos e a lista.
// =====================================================================

import 'package:material_ui/material_ui.dart';
import 'assinaturas.dart';
import 'avisos.dart';
import 'bancos.dart';
import 'carteira.dart';
import 'componentes.dart';
import 'conta.dart';
import 'descobertas.dart';
import 'folha_ajustes.dart' show contaPedeAtencao;
import 'folha_conta.dart' show PerguntaDaConta;
import 'folha_descobertas.dart' show descreverAlarme, descreverPrazo;
import 'folha_simulador.dart' show BotaoDoQueFalta, explicarFalta;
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
      aoAjustes,
      aoBuscar,
      aoVerCopia,
      aoImportar,
      aoVerContas,
      aoVerChegadas,
      aoSimular,
      aoExplicar,
      aoVerAnalise;
  final void Function([Lado? lado]) aoInformarSaldo;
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
    required this.aoAjustes,
    required this.aoBuscar,
    required this.aoVerCopia,
    required this.mes,
    required this.hoje,
    required this.recemCriado,
    required this.aoMudarMes,
    required this.aoEditar,
    required this.aoApagar,
    required this.aoVerExemplos,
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
    // A mesma lista que forma "Entrou" e "Saiu".
    final itens = panorama.doMesQuePesa(mes);
    final (:entrou, :saiu) = panorama.movimento(mes);
    final simulador = carteira.simulador(hoje);
    final noTrabalho = carteira.lado == Lado.trabalho;
    final retirou = _retirado(panorama, mes);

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
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Fold',
                    style: TextStyle(
                      fontSize: 22,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.8,
                      color: cores.tinta,
                    ),
                  ),
                  if (carteira.nomeDaPessoa.isNotEmpty)
                    Text(
                      'Oi, ${carteira.nomeDaPessoa.split(' ').first}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: letra(context, 13, cor: _apoio(cores)),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            _BotaoDoTopo(
              Icons.settings_rounded,
              'Ajustes',
              aoAjustes,
              atencao: contaPedeAtencao(conta),
            ),
          ],
        ),
        const SizedBox(height: 20),
        SeletorDeLado(carteira),
        for (final MapEntry(key: lado, value: valores)
            in carteira.saldosEmDuvida(hoje).entries) ...[
          _QuantoTem(
            carteira,
            lado,
            valores,
            hoje,
            aoCorrigir: () => aoInformarSaldo(lado),
          ),
          const SizedBox(height: 12),
        ],
        if (lista.isEmpty && !noTrabalho) ...[
          seletor,
          const SizedBox(height: 16),
          _Destaque(entrou - saiu, total: panorama.saldoHoje),
          const SizedBox(height: 28),
          _agora(context, panorama),
          ..._restos(),
          _Vazio(
            aoVerExemplos: aoVerExemplos,
            aoImportar: aoImportar,
            naConta: conta.conectada,
          ),
        ] else ...[
          if (noTrabalho) ...[
            _Negocio(
              nome: carteira.nomeDoTrabalho,
              saldo: panorama.saldoHoje,
              doMes: _lucro(panorama),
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
                carteira,
                simulador,
                total: panorama.saldoHoje,
                aoExplicar: aoExplicar,
                aoInformarSaldo: aoInformarSaldo,
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: _Destacado(
                    'E se eu comprar?',
                    'Veja se cabe antes de pagar',
                    aoTocar: aoSimular,
                  ),
                ),
                const SizedBox(width: 12),
                _Quadrado(Icons.mic_rounded, 'Falar', aoFalar),
              ],
            ),
          ],
          const SizedBox(height: 12),
          _agora(context, panorama),
          if (carteira.conferenciaDeHoje(hoje) case final lado?) ...[
            _Conferir(carteira, lado, hoje, aoCorrigir: aoInformarSaldo),
            const SizedBox(height: 12),
          ],
          if (carteira.temExemplos) ...[
            _AvisoDeExemplos(aoLimpar: carteira.limparExemplos),
            const SizedBox(height: 12),
          ],
          ..._restos(),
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
          ..._ultimos(context, panorama),
          const SizedBox(height: 12),
          seletor,
          const SizedBox(height: 8),
          _Destaque(entrou - saiu, comRetirada: noTrabalho && retirou > 0),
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
          Row(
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
          const SizedBox(height: 24),
          CartaoRitmo(panorama, mes: mes),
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
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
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
            for (final t in dia)
              _Item(
                t,
                key: ValueKey(t.id),
                novo: t.id == recemCriado,
                cartao: carteira.cartoes
                    .where((c) => c.codigo == t.cartao)
                    .firstOrNull
                    ?.nome,
                aoEditar: () => aoEditar(t),
                aoApagar: () => aoApagar(t),
              ),
            const SizedBox(height: 20),
          ],
        ],
      ],
    );
  }

  // O que ela acabou de lançar fica à vista, mesmo que só pese no mês que vem.
  // Some quando a lista do mês, logo abaixo, já mostra tudo.
  List<Widget> _ultimos(BuildContext context, Panorama panorama) {
    final feitos = [
      for (final t in carteira.lista)
        if (t.descricao != nomeDoAcerto && diasAte(hoje, t.data) <= 0) t,
    ];
    final ultimos = [
      ...feitos.where((t) => t.id == recemCriado),
      ...feitos.where((t) => t.id != recemCriado),
    ].take(3);
    final escondido = ultimos.any((t) => panorama.mesQuePesa(t) != mes);
    if (feitos.length <= 3 && !escondido) return const [];
    return [
      const SizedBox(height: 12),
      Padding(
        padding: const EdgeInsets.only(left: 8),
        child: CabecalhoDeSecao(
          'Últimos lançamentos',
          acao: BotaoRedondo(
            Icons.search_rounded,
            'Buscar lançamento',
            aoBuscar,
          ),
        ),
      ),
      const SizedBox(height: 4),
      Marco(
        'recem',
        child: Column(
          children: [
            for (final t in ultimos)
              LinhaDeItem(
                key: ValueKey('ultimo-${t.id}'),
                icone: IconeCategoria(t.categoria, tamanho: 40),
                titulo: t.descricao,
                detalhe: _onde(t, panorama),
                valor:
                    '${t.ehEntrada ? '+' : '−'} ${formatarDinheiro(t.centavos)}',
                corDoValor: t.ehEntrada ? Cores.de(context).entrada : null,
                rotulo:
                    'Lançado há pouco: ${t.descricao}, ${formatarDinheiro(t.centavos)}. ${_onde(t, panorama)}',
                aoTocar: () => aoEditar(t),
              ),
          ],
        ),
      ),
    ];
  }

  String _onde(Transacao t, Panorama panorama) {
    final cartao = carteira.cartoes
        .where((c) => c.codigo == t.cartao)
        .firstOrNull;
    return [
      formatarDia(t.data, hoje),
      if (cartao != null)
        'fatura de ${mesCurto(panorama.mesQuePesa(t))}'
      else
        t.categoria,
    ].join(' · ');
  }

  // Retirar não é gasto do negócio: é o dono recebendo.
  int _lucro(Panorama panorama) {
    final (:entrou, :saiu) = panorama.movimento(mesDe(hoje));
    return entrou - saiu + _retirado(panorama, mesDe(hoje));
  }

  static int _retirado(Panorama panorama, DateTime mes) => somar(
    panorama.gastosDoMes(mes).where((t) => t.ehRetirada),
    entrada: false,
  );

  List<Widget> _restos() => [
    if (conta.estado == EstadoDaConta.perguntar) ...[
      _Atencao(
        'Sua conta voltou sem parte dos dados',
        filhos: [PerguntaDaConta(conta)],
      ),
      const SizedBox(height: 12),
    ],
    if (carteira.avisarDefeito) ...[
      _Atencao(
        'Parte dos seus dados não abriu',
        texto:
            'Estava com defeito. O resto está aqui, e o app guardou uma cópia do que faltou.',
        filhos: [
          BotaoPrincipal('Ver a cópia', aoTocar: aoVerCopia),
          const SizedBox(height: 8),
          BotaoPrincipal(
            'Entendi',
            discreto: true,
            aoTocar: carteira.viuDefeito,
          ),
        ],
      ),
      const SizedBox(height: 12),
    ],
    if (carteira.restosDeExemplo case final restos when restos.isNotEmpty) ...[
      _RestosDeExemplo(
        restos,
        aoTirar: carteira.tirarRestos,
        aoFicar: carteira.ficarComRestos,
      ),
      const SizedBox(height: 12),
    ],
  ];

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
    final perto = panorama.aPagar();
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
    final panorama = carteira.simulador(hoje).panorama;
    final perto = [
      for (final MapEntry(key: nome, value: limite) in carteira.limites.entries)
        (nome: nome, limite: limite, gasto: panorama.gastoDe(nome, atual)),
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

// Uma vez por semana: o saldo do app ainda é o do banco?
class _Conferir extends StatelessWidget {
  final Carteira carteira;
  final Lado lado;
  final DateTime hoje;
  final VoidCallback aoCorrigir;
  const _Conferir(
    this.carteira,
    this.lado,
    this.hoje, {
    required this.aoCorrigir,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final saldo = formatarDinheiro(carteira.panorama(hoje, lado).saldoHoje);
    final feita = carteira.conferidoEm(lado);
    final deQuem = lado == Lado.trabalho
        ? 'Só ${carteira.nomeDoTrabalho}. '
        : carteira.temTrabalho
        ? 'Só suas contas pessoais. '
        : '';
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 6, 6, 8),
      decoration: BoxDecoration(
        color: cores.tinta.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'O banco diz $saldo hoje?',
                  style: letra(context, 15, peso: 700),
                ),
              ),
              Toque(
                aoTocar: () => carteira.adiarConferencia(hoje, lado),
                rotulo: 'Agora não: conferir o saldo na semana que vem',
                raio: 22,
                child: SizedBox.square(
                  dimension: 44,
                  child: Icon(
                    Icons.close_rounded,
                    size: 20,
                    color: cores.tinta.withValues(alpha: 0.75),
                  ),
                ),
              ),
            ],
          ),
          Text(
            '$deQuem${feita == null ? 'Você ainda não conferiu por aqui.' : 'Conferido em ${feita.day} de ${nomeDoMes(feita)}.'}',
            style: letra(context, 13, cor: _apoio(cores)),
          ),
          Wrap(
            spacing: 8,
            children: [
              Pilula(
                'Sim',
                rotulo: 'Sim, o saldo é $saldo',
                aoTocar: () => carteira.conferirSaldo(hoje, lado),
              ),
              Pilula(
                'É outro',
                rotulo: 'É outro: acertar o saldo',
                aoTocar: aoCorrigir,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// Dois saldos se encontraram (cópia, conta, outro aparelho): somar inventaria
// dinheiro, e escolher por ela também.
class _QuantoTem extends StatelessWidget {
  final Carteira carteira;
  final Lado lado;
  final List<int> valores; // do maior para o menor
  final DateTime hoje;
  final VoidCallback aoCorrigir;
  const _QuantoTem(
    this.carteira,
    this.lado,
    this.valores,
    this.hoje, {
    required this.aoCorrigir,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final onde = lado == Lado.trabalho
        ? ' em ${carteira.nomeDoTrabalho}'
        : carteira.temTrabalho
        ? ' nas contas pessoais'
        : '';
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 14, 10),
      decoration: BoxDecoration(
        color: cores.tinta.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Quanto você tem hoje$onde?',
            style: letra(context, 15, peso: 700),
          ),
          const SizedBox(height: 4),
          Text(
            valores.length == 1
                ? 'O saldo inicial estava anotado mais de uma vez, e somava em dobro. Confira o valor de agora.'
                : 'O Fold encontrou saldos diferentes. Até você responder, ele usa o menor.',
            style: letra(context, 13, cor: _apoio(cores)),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            children: [
              for (final valor in valores)
                Pilula(
                  formatarDinheiro(valor),
                  rotulo: 'Tenho ${formatarDinheiro(valor)}',
                  aoTocar: () => carteira.comDesfazer(
                    'Saldo acertado',
                    () => carteira
                      ..acertarSaldo(valor, hoje, lado)
                      ..conferirSaldo(hoje, lado),
                  ),
                ),
              Pilula(
                'Outro valor',
                rotulo: 'Outro valor: acertar o saldo',
                aoTocar: aoCorrigir,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// Texto de apoio por cima da luz do topo, onde o cinza some.
Color _apoio(Cores cores) => cores.tinta.withValues(alpha: 0.75);

class _BotaoDoTopo extends StatelessWidget {
  final IconData icone;
  final String rotulo;
  final VoidCallback aoTocar;
  final bool atencao;
  const _BotaoDoTopo(
    this.icone,
    this.rotulo,
    this.aoTocar, {
    this.atencao = false,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    return Toque(
      aoTocar: aoTocar,
      rotulo: atencao ? '$rotulo. Sua conta precisa de você' : rotulo,
      raio: 22,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: cores.tinta.withValues(alpha: 0.08),
        ),
        child: Badge(
          isLabelVisible: atencao,
          backgroundColor: cores.gasto,
          smallSize: 10,
          alignment: const Alignment(0.7, -0.7),
          child: Center(child: Icon(icone, size: 22, color: cores.tinta)),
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
              '${centavos < 0 ? '− ' : ''}R\$',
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
  final Carteira carteira;
  final Simulador simulador;
  final int total;
  final VoidCallback aoExplicar, aoInformarSaldo;
  const _Livre(
    this.carteira,
    this.simulador, {
    required this.total,
    required this.aoExplicar,
    required this.aoInformarSaldo,
  });

  // Em "Tudo", o saldo soma o negócio e o "livre" não: diz isso.
  String get _saldo => carteira.temTrabalho && carteira.lado == Lado.tudo
      ? 'Saldo com ${carteira.nomeDoTrabalho}'
      : 'Saldo total';

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final apoio = letra(context, 15, cor: cores.tinta.withValues(alpha: 0.75));
    final livre = simulador.livre;
    if (simulador.falta == Falta.saldo) {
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
    // Falta dinheiro até sem contar o dia a dia: isso já dá para dizer.
    if (simulador.falta case final falta? when livre.total > 0) {
      return Column(
        children: [
          Text(
            'Ainda não sei quanto está livre',
            textAlign: TextAlign.center,
            style: letra(context, 28, peso: 800).copyWith(height: 1.2),
          ),
          const SizedBox(height: 8),
          Text(
            explicarFalta(falta),
            textAlign: TextAlign.center,
            style: apoio.copyWith(height: 1.4),
          ),
          const SizedBox(height: 14),
          BotaoDoQueFalta(carteira, falta),
          const SizedBox(height: 12),
          Text(
            '$_saldo  ${formatarDinheiro(total)}',
            style: letra(context, 13, cor: cores.tinta.withValues(alpha: 0.75)),
          ),
        ],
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
          '$_saldo  ${formatarDinheiro(total)}',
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
      rotulo:
          'Saldo do negócio $nome: ${formatarDinheiro(saldo)}. Acertar o saldo',
      raio: 28,
      child: Column(
        children: [
          Text('Saldo de $nome', textAlign: TextAlign.center, style: apoio),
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
  final Simulador simulador;
  final String? atrasada; // "Atrasou: Luz"
  final VoidCallback aoFalar, aoLancar, aoSimular;
  const ResumoDeFora(
    this.simulador, {
    super.key,
    this.atrasada,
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
                Text(switch (simulador.livre) {
                  final l when !simulador.sabe && l.total > 0 =>
                    'Seu saldo. Abra o app para saber quanto está livre',
                  Livre(hoje: > 0) => 'Livre para gastar hoje',
                  _ => 'Hoje, melhor não gastar',
                }, style: letra(context, 15, suave: true)),
                const SizedBox(height: 4),
                _NumeroGrande(
                  !simulador.sabe && simulador.livre.total > 0
                      ? simulador.panorama.saldoHoje
                      : simulador.livre.hoje,
                ),
                if (atrasada case final texto?)
                  Text(
                    texto,
                    style: letra(
                      context,
                      15,
                      peso: 700,
                      cor: Cores.de(context).gasto,
                    ),
                  ),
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
    // Fatura que venceu sem ser paga toma o lugar da que está aberta.
    final faturas =
        [
          for (final c in panorama.cartoes)
            switch (panorama.fatura(c, somarMeses(c.faturaDe(hoje), -1))) {
              final f when f.vencida(hoje) => f,
              _ => panorama.fatura(c, c.faturaDe(hoje)),
            },
        ]..sort((a, b) {
          if (a.vencida(hoje) != b.vencida(hoje)) {
            return a.vencida(hoje) ? -1 : 1;
          }
          if (a.cartao == melhor) return -1;
          return b.cartao == melhor ? 1 : b.total.compareTo(a.total);
        });
    final cores = Cores.de(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final f in faturas.take(_quantos))
          LinhaDeItem(
            icone: MiniCartao(f.cartao),
            titulo: f.cartao.nome,
            detalhe: f.vencida(hoje)
                ? 'Fatura venceu em ${f.vencimento.day}/${f.vencimento.month}'
                : varios && f.cartao == melhor
                ? 'Melhor para comprar hoje'
                : 'Fatura fecha em ${f.fechamento.day}/${f.fechamento.month}',
            corDoDetalhe: f.vencida(hoje)
                ? cores.gasto
                : varios && f.cartao == melhor
                ? cores.entrada
                : null,
            valor: formatarDinheiro(f.total),
            aoTocar: () => aoAbrir(f.cartao, f.mes),
          ),
        if (faturas.length > _quantos)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Center(
              child: Pilula(
                'Ver os ${faturas.length} cartões',
                aoTocar: aoVerTodos,
              ),
            ),
          ),
      ],
    );
  }
}

// Quanto sobrou no mês escolhido.
class _Destaque extends StatelessWidget {
  final int sobrou;
  final int? total; // só no app vazio, quando ele é o número da tela
  final bool comRetirada; // no negócio: tirar para si não é prejuízo
  const _Destaque(this.sobrou, {this.total, this.comRetirada = false});

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    return Column(
      children: [
        Text(
          switch ((sobrou < 0, comRetirada)) {
            (true, true) => 'Saiu a mais, contando a sua retirada',
            (true, false) => 'Gastou a mais',
            (false, true) => 'Sobrou depois da sua retirada',
            (false, false) => 'Sobrou no mês',
          },
          textAlign: TextAlign.center,
          style: letra(context, 15, cor: cores.tinta.withValues(alpha: 0.75)),
        ),
        const SizedBox(height: 4),
        _NumeroGrande(
          sobrou.abs(), // "Gastou a mais" já diz que falta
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
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icone, size: 18, color: cor),
            const SizedBox(width: 6),
            Text(nome, style: letra(context, 14, suave: true)),
          ],
        ),
        const SizedBox(height: 4),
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
    super.key,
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
      // Sem nome próprio, o título já é a categoria.
      if (t.descricao != t.categoria) t.categoria,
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
        decoration: BoxDecoration(
          color: cores.gasto,
          borderRadius: BorderRadius.circular(16),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        child: Icon(Icons.delete_rounded, color: cores.superficie),
      ),
      child: LinhaDeItem(
        icone: IconeCategoria(t.categoria, tamanho: 40),
        titulo: t.descricao,
        detalhe: detalhe,
        valor: valor,
        // Gasto fica neutro: vermelho em todo almoço parece bronca.
        corDoValor: t.ehEntrada ? cores.entrada : null,
        rotulo:
            '${t.descricao}, ${detalhe.isEmpty ? '' : '$detalhe, '}${t.ehEntrada ? 'entrada' : 'gasto'} de ${formatarDinheiro(t.centavos)}. Toque para editar',
        aoTocar: aoEditar,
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
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: cores.superficie,
                borderRadius: BorderRadius.circular(22),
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

// Nasceu dos exemplos, mas foi mudado: pode ser coisa da pessoa. Ela decide.
class _RestosDeExemplo extends StatelessWidget {
  final List<String> restos;
  final VoidCallback aoTirar, aoFicar;
  const _RestosDeExemplo(
    this.restos, {
    required this.aoTirar,
    required this.aoFicar,
  });

  @override
  Widget build(BuildContext context) {
    final um = restos.length == 1;
    final nomes = restos.take(4).join(', ');
    final mais = restos.length > 4 ? ' e mais ${restos.length - 4}' : '';
    return _Atencao(
      um ? 'Isto é seu?' : 'Isto tudo é seu?',
      texto:
          '$nomes$mais: ${um ? 'veio dos exemplos do app e foi mudado' : 'vieram dos exemplos do app e foram mudados'}.',
      filhos: [
        Wrap(
          spacing: 8,
          children: [
            Pilula('Tirar', rotulo: 'Tirar exemplos', aoTocar: aoTirar),
            Pilula(um ? 'É meu, manter' : 'São meus, manter', aoTocar: aoFicar),
          ],
        ),
      ],
    );
  }
}

// Uma pergunta sobre os dados que só a pessoa sabe responder.
class _Atencao extends StatelessWidget {
  final String titulo;
  final String? texto;
  final List<Widget> filhos;
  const _Atencao(this.titulo, {this.texto, required this.filhos});

  @override
  Widget build(BuildContext context) => Cartao(
    recuo: const EdgeInsets.all(20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(titulo, style: letra(context, 18, peso: 800)),
        const SizedBox(height: 6),
        if (texto case final texto?) ...[
          Text(
            texto,
            style: letra(context, 14, suave: true).copyWith(height: 1.45),
          ),
          const SizedBox(height: 10),
        ],
        ...filhos,
      ],
    ),
  );
}

class _Vazio extends StatelessWidget {
  final VoidCallback aoVerExemplos, aoImportar;
  final bool naConta;
  const _Vazio({
    required this.aoVerExemplos,
    required this.aoImportar,
    required this.naConta,
  });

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
            'Toque no + e anote o primeiro gasto. Se preferir, traga o extrato do banco ou a sua planilha.\n\n${naConta ? 'Tudo fica guardado aqui e na sua conta.' : 'Tudo fica guardado neste aparelho, mesmo sem internet.'}',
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

// =====================================================================
// tela_contas.dart: o que tem para pagar e receber no mês,
// quem me deve e as contas fixas. É a planilha da casa, só que ela mesma
// diz o que vence e o que atrasou.
// =====================================================================

import 'package:material_ui/material_ui.dart';
import 'assinaturas.dart';
import 'bancos.dart';
import 'aparelho.dart';
import 'carteira.dart';
import 'componentes.dart';
import 'descobertas.dart';
import 'folha_descobertas.dart' show descreverPrazo, resumirConsumo;
import 'folha_trabalho.dart' show SeletorDeLado;
import 'planejamento.dart';
import 'tela_inicio.dart' show SeletorDeMes;
import 'tema.dart';
import 'transacao.dart';
import 'tutorial.dart' show DicaDaAba;

class TelaContas extends StatelessWidget {
  final Carteira carteira;
  final DateTime mes, hoje;
  final bool comTitulo;
  final ValueChanged<DateTime> aoMudarMes;
  final ValueChanged<Compromisso> aoMarcar, aoAbrirCompromisso;
  final void Function([Fixa? fixa]) aoAbrirFixa;
  final ValueChanged<String> aoAbrirDivida;
  final ValueChanged<Assinatura> aoAbrirAssinatura;
  final ValueChanged<Meta> aoAbrirMeta;
  final void Function(String nome, DateTime prazo) aoCriarAnual;
  final ValueChanged<Transacao> aoEditar;
  final ValueChanged<List<Transacao>> aoAbrirConsumo;
  final VoidCallback aoSepararTrabalho;
  const TelaContas({
    super.key,
    required this.carteira,
    required this.mes,
    required this.hoje,
    required this.comTitulo,
    required this.aoMudarMes,
    required this.aoMarcar,
    required this.aoAbrirCompromisso,
    required this.aoAbrirFixa,
    required this.aoAbrirDivida,
    required this.aoAbrirAssinatura,
    required this.aoAbrirMeta,
    required this.aoCriarAnual,
    required this.aoEditar,
    required this.aoAbrirConsumo,
    required this.aoSepararTrabalho,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final panorama = carteira.panorama(hoje);
    final compromissos = panorama.compromissos(mes);
    final devem = dividas(carteira.lista, mes);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 128),
      children: [
        if (comTitulo) ...[
          const TituloDaTela('Contas'),
          const SizedBox(height: 20),
          SeletorDeLado(carteira),
          SeletorDeMes(
            mes: mes,
            hoje: hoje,
            lista: carteira.lista,
            adiante: 12,
            aoMudar: aoMudarMes,
          ),
          const SizedBox(height: 16),
        ],
        DicaDaAba(carteira, 2),
        _Resumo(
          compromissos: compromissos,
          mes: mes,
          entrou: panorama.movimento(mes).entrou,
        ),
        const SizedBox(height: 24),
        Cartao(
          recuo: const EdgeInsets.fromLTRB(12, 12, 8, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(left: 8),
                child: CabecalhoDeSecao('Para pagar e receber'),
              ),
              if (compromissos.isEmpty)
                Convite(
                  'Nada marcado para este mês. Cadastre uma conta fixa ou um cartão e o que vence aparece aqui.${Aparelho.disponivel ? ' Para o celular lembrar você, ligue os lembretes em Ajustes.' : ''}',
                ),
              for (final c in compromissos)
                LinhaDeItem(
                  // Duas contas podem ter o mesmo nome.
                  key: ValueKey(
                    '${c.fixa?.codigo ?? c.fatura!.cartao.codigo}${c.mes}',
                  ),
                  icone: c.fatura == null
                      ? IconeCategoria(c.fixa!.categoria, tamanho: 40)
                      : MiniCartao(c.fatura!.cartao),
                  titulo: c.titulo,
                  detalhe: c.situacao(hoje),
                  corDoDetalhe: c.atrasado(hoje) ? cores.gasto : null,
                  valor:
                      '${c.ehEntrada ? '+ ' : ''}${formatarDinheiro(c.centavos)}',
                  corDoValor: c.ehEntrada
                      ? cores.entrada
                      : c.pago
                      ? cores.tintaSuave
                      : null,
                  aoTocar: () => aoAbrirCompromisso(c),
                  // Fatura aberta ainda pode crescer: não dá para dar baixa.
                  noFim: c.fatura != null && !c.pago && !c.fatura!.fechada(hoje)
                      ? const SizedBox(width: 44)
                      : BotaoFeito(
                          feito: c.pago,
                          rotulo: c.pago
                              ? 'Desfazer ${c.titulo}'
                              : 'Marcar ${c.titulo} como ${c.ehEntrada ? 'recebido' : 'pago'}',
                          aoTocar: () => aoMarcar(c),
                        ),
                ),
            ],
          ),
        ),
        if (devem.isNotEmpty) ...[
          const SizedBox(height: 24),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: CabecalhoDeSecao(
              'Quem me deve',
              detalhe:
                  '${formatarDinheiro(devem.fold(0, (s, d) => s + d.total))} até ${nomeDoMes(mes)}',
            ),
          ),
          for (final d in devem)
            LinhaDeItem(
              icone: _Inicial(d.nome),
              titulo: d.nome,
              detalhe: [
                d.itens.length == 1
                    ? d.itens.single.descricao
                    : '${d.itens.length} compras',
                if (historicoDe(d.nome, carteira.todas, hoje).dias
                    case final dias? when dias > 0)
                  'costuma levar $dias ${dias == 1 ? 'dia' : 'dias'}',
              ].join(' · '),
              valor: formatarDinheiro(d.total),
              aoTocar: () => aoAbrirDivida(d.nome),
            ),
        ],
        const SizedBox(height: 24),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 8),
          child: CabecalhoDeSecao('Organizar'),
        ),
        _fixas(cores),
        ?_marcadas(cores, panorama),
        if (carteira.lado != Lado.trabalho)
          _Anuais(
            carteira.metas.where((m) => m.anual).toList(),
            hoje: hoje,
            aoAbrir: aoAbrirMeta,
            aoCriar: aoCriarAnual,
          ),
        // Estes só aparecem quando há o que mostrar.
        ?_assinaturas(cores),
        ?_consumos(),
        ?_prazos(cores),
        LinhaDeItem(
          icone: const IconeRedondo(Icons.storefront_rounded),
          titulo: 'Casa e negócio',
          detalhe: carteira.temTrabalho
              ? 'Separando ${carteira.nomeDoTrabalho}'
              : 'Trabalha por conta? Separe os gastos',
          linhasDoDetalhe: 2,
          valor: '',
          seta: Icon(Icons.chevron_right_rounded, color: cores.tintaSuave),
          aoTocar: aoSepararTrabalho,
        ),
      ],
    );
  }

  Widget _fixas(Cores cores) {
    // Quando o valor muda com os meses, a conta aparece uma vez, com o valor
    // que vale agora. A que começa no mês que vem já conta: "R$ 0,00 por mês"
    // não diz nada.
    final fixas = [
      for (final f in _porConta.values)
        if (!_soUmaVez(f)) _deAgora(f),
    ]..sort((a, b) => a.dia.compareTo(b.dia));
    final gastos = fixas.where(
      (f) => !f.ehEntrada && (f.fim == null || !f.fim!.isBefore(mes)),
    );
    final porMes = gastos.fold(0, (s, f) => s + f.centavos);
    return LinhaQueAbre(
      icone: const IconeRedondo(Icons.event_repeat_rounded),
      titulo: 'Contas fixas',
      detalhe: switch (fixas.length) {
        0 => 'Aluguel, internet, salário',
        1 => '1 cadastrada · por mês',
        final n => '$n cadastradas · por mês',
      },
      valor: porMes == 0 ? '' : formatarDinheiro(porMes),
      filhos: [
        if (fixas.isEmpty)
          const Convite('Cadastre uma vez e elas aparecem todo mês.'),
        for (final f in fixas)
          LinhaDeItem(
            icone: IconeCategoria(f.categoria, tamanho: 40),
            titulo: f.descricao,
            detalhe: _repeticao(f),
            valor: '${f.ehEntrada ? '+ ' : ''}${formatarDinheiro(f.centavos)}',
            corDoValor: f.ehEntrada ? cores.entrada : null,
            aoTocar: () => aoAbrirFixa(f),
          ),
        const SizedBox(height: 4),
        BotaoPrincipal('Nova conta fixa', discreto: true, aoTocar: aoAbrirFixa),
      ],
    );
  }

  // As regras de cada conta, da mais antiga para a mais nova.
  Map<String, List<Fixa>> get _porConta {
    final contas = <String, List<Fixa>>{};
    for (final f
        in carteira.fixas..sort((a, b) => a.inicio.compareTo(b.inicio))) {
      (contas[raizDe(f.codigo)] ??= []).add(f);
    }
    return contas;
  }

  bool _soUmaVez(List<Fixa> conta) => conta.length == 1 && conta.single.umaVez;
  Fixa _deAgora(List<Fixa> conta) =>
      conta.where((f) => f.valeEm(mes)).firstOrNull ??
      conta.where((f) => f.inicio.isAfter(mes)).firstOrNull ??
      conta.last;

  // O dentista de janeiro, o dinheiro que alguém vai mandar: uma vez só. A que
  // já foi paga está nos lançamentos.
  Widget? _marcadas(Cores cores, Panorama panorama) {
    final pagas = {for (final t in panorama.lista) t.codigo};
    final lista = [
      for (final c in _porConta.values)
        if (_soUmaVez(c) && !pagas.contains(c.single.codigoEm(c.single.inicio)))
          c.single,
    ]..sort((a, b) => a.vencimento(a.inicio).compareTo(b.vencimento(b.inicio)));
    if (lista.isEmpty) return null;
    return LinhaQueAbre(
      icone: const IconeRedondo(Icons.event_rounded),
      titulo: 'Marcadas para uma vez',
      detalhe: 'Toque para mudar a data ou o valor',
      valor: '${lista.length}',
      filhos: [
        for (final f in lista)
          LinhaDeItem(
            icone: IconeCategoria(f.categoria, tamanho: 40),
            titulo: f.descricao,
            detalhe:
                '${f.ehEntrada ? 'A receber' : 'A pagar'} em ${f.vencimento(f.inicio).day} de ${mesCurto(f.inicio)}${f.inicio.year == hoje.year ? '' : ' de ${f.inicio.year}'}',
            valor: '${f.ehEntrada ? '+ ' : ''}${formatarDinheiro(f.centavos)}',
            corDoValor: f.ehEntrada ? cores.entrada : null,
            aoTocar: () => aoAbrirFixa(f),
          ),
      ],
    );
  }

  // A que já virou conta fixa está na lista de cima: aqui seria repetida, a
  // não ser que tenha subido de preço.
  Widget? _assinaturas(Cores cores) {
    final lista = [
      for (final a in acharAssinaturas(
        carteira.lista,
        carteira.fixas,
        hoje,
        ignoradas: carteira.naoAssina,
      ))
        if (!a.cadastrada || a.aumento != null) a,
    ];
    if (lista.isEmpty) return null;
    return LinhaQueAbre(
      icone: const IconeRedondo(Icons.subscriptions_rounded),
      titulo: 'Assinaturas',
      detalhe: switch (lista.length) {
        1 => 'Achei 1 · por ano',
        final n => 'Achei $n · por ano',
      },
      valor: formatarDinheiro(lista.fold(0, (s, a) => s + a.porAno)),
      filhos: [
        for (final a in lista)
          LinhaDeItem(
            icone: IconeCategoria(a.ultima.categoria, tamanho: 40),
            titulo: a.ultima.descricao,
            detalhe: a.aumento == null
                ? 'Há ${a.cobrancas.length} meses'
                : 'Subiu ${formatarDinheiro(a.aumento!.quanto)} em ${nomeDoMes(a.aumento!.mes)}',
            corDoDetalhe: a.aumento == null ? null : cores.gasto,
            valor: formatarDinheiro(a.porMes),
            aoTocar: () => aoAbrirAssinatura(a),
          ),
      ],
    );
  }

  Widget? _consumos() {
    final contas = contasComConsumo(carteira.lista);
    if (contas.isEmpty) return null;
    return LinhaQueAbre(
      icone: const IconeRedondo(Icons.speed_rounded),
      titulo: 'Luz e água',
      detalhe: 'Quanto você usou em cada conta',
      filhos: [
        for (final c in contas)
          LinhaDeItem(
            icone: IconeCategoria(c.first.categoria, tamanho: 40),
            titulo: c.first.descricao,
            detalhe: c.length == 1
                ? 'Falta a próxima para comparar'
                : resumirConsumo(Consumo(c[1], c[0]), curto: true),
            valor:
                '${formatarMedida(c.first.detalhes!.consumo!)} ${unidadeDe(c.first.descricao) ?? 'kWh'}',
            aoTocar: () => aoAbrirConsumo(c),
          ),
      ],
    );
  }

  Widget? _prazos(Cores cores) {
    final prazos = prazosAbertos(carteira.lista, hoje);
    if (prazos.isEmpty) return null;
    final urgente = prazos.first.troca && prazos.first.dias <= 2;
    return LinhaQueAbre(
      icone: const IconeRedondo(Icons.verified_rounded),
      titulo: 'Trocas e garantias',
      detalhe: '${prazos.first.t.descricao}: ${descreverPrazo(prazos.first)}',
      corDoDetalhe: urgente ? cores.gasto : null,
      valor: '${prazos.length}',
      filhos: [
        for (final p in prazos)
          LinhaDeItem(
            icone: IconeRedondo(
              p.troca
                  ? Icons.assignment_return_rounded
                  : Icons.verified_rounded,
            ),
            titulo: p.t.descricao,
            detalhe: descreverPrazo(p),
            linhasDoDetalhe: 2, // a data não pode ser cortada
            corDoDetalhe: p.troca && p.dias <= 2 ? cores.gasto : null,
            valor: formatarDinheiro(p.t.centavos * (p.t.parcela?.total ?? 1)),
            aoTocar: () => aoEditar(p.t),
          ),
      ],
    );
  }

  String _repeticao(Fixa f) {
    final cartao = carteira.cartoes
        .where((c) => c.codigo == f.cartao)
        .firstOrNull;
    return [
      'Todo dia ${f.dia}',
      if (cartao != null) cartao.nome else if (f.automatica) 'automática',
      if (_porConta[raizDe(f.codigo)]!.length > 1)
        'o valor muda'
      else if (f.fim != null)
        'até ${mesCurto(f.fim!)} ${f.fim!.year}',
    ].join(' · ');
  }
}

// IPVA, matrícula, Natal: um pouco por mês, para não assustar em janeiro.
class _Anuais extends StatelessWidget {
  final List<Meta> contas;
  final DateTime hoje;
  final ValueChanged<Meta> aoAbrir;
  final void Function(String nome, DateTime prazo) aoCriar;
  const _Anuais(
    this.contas, {
    required this.hoje,
    required this.aoAbrir,
    required this.aoCriar,
  });

  // O mês é só um palpite: a pessoa acerta na hora de cadastrar.
  static const _sugestoes = [
    ('IPVA', 1),
    ('IPTU', 2),
    ('Matrícula', 1),
    ('Natal', 12),
  ];

  DateTime _proximo(int mes) {
    final m = DateTime(hoje.year, mes);
    return m.isBefore(mesDe(hoje)) ? DateTime(hoje.year + 1, mes) : m;
  }

  String _detalhe(Meta m) {
    if (!m.prazo!.isAfter(mesDe(hoje))) return 'Vence este mês';
    final porMes = m.porMes(hoje);
    return [
      '${nomeDoMes(m.prazo!)} de ${m.prazo!.year}',
      porMes == null
          ? 'já guardado'
          : 'guarde ${formatarDinheiro(porMes)} por mês',
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final porMes = contas.fold(0, (s, m) => s + (m.porMes(hoje) ?? 0));
    final ordem = contas..sort((a, b) => a.prazo!.compareTo(b.prazo!));
    return LinhaQueAbre(
      icone: const IconeRedondo(Icons.calendar_month_rounded),
      titulo: 'Uma vez por ano',
      detalhe: contas.isEmpty
          ? 'IPVA, matrícula, Natal'
          : '${ordem.first.nome} em ${nomeDoMes(ordem.first.prazo!)} · guardar por mês',
      valor: porMes == 0 ? '' : formatarDinheiro(porMes),
      filhos: [
        if (contas.isEmpty) ...[
          const Convite(
            'Diga o valor e o mês, e o Fold já separa um pouco por mês.',
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Wrap(
              spacing: 8,
              children: [
                for (final (nome, mes) in _sugestoes)
                  Pilula(nome, aoTocar: () => aoCriar(nome, _proximo(mes))),
              ],
            ),
          ),
        ],
        for (final m in ordem)
          LinhaDeItem(
            icone: const IconeRedondo(Icons.event_repeat_rounded),
            titulo: m.nome,
            detalhe: _detalhe(m),
            linhasDoDetalhe: 2,
            valor: formatarDinheiro(m.alvo),
            aoTocar: () => aoAbrir(m),
          ),
        const SizedBox(height: 4),
        BotaoPrincipal(
          'Nova conta do ano',
          discreto: true,
          aoTocar: () => aoCriar('', somarMeses(mesDe(hoje), 1)),
        ),
      ],
    );
  }
}

// O número da tela, sem cartão em volta.
class _Resumo extends StatelessWidget {
  final List<Compromisso> compromissos;
  final int entrou;
  final DateTime mes;
  const _Resumo({
    required this.compromissos,
    required this.mes,
    required this.entrou,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    int soma(Iterable<Compromisso> c) => c.fold(0, (s, x) => s + x.centavos);
    final pagar = compromissos.where((c) => !c.ehEntrada);
    final total = soma(pagar);
    final pago = soma(pagar.where((c) => c.pago));
    final falta = total - pago;
    // Renda: o que já entrou no mês mais o que ainda vai cair.
    final renda =
        entrou +
        soma(compromissos.where((c) => c.ehEntrada && !c.pago && c.mes == mes));
    final parte = renda == 0 ? null : (total / renda * 100).round();

    return Column(
      children: [
        Text(
          total == 0
              ? 'Sem contas neste mês'
              : falta == 0
              ? 'Tudo pago'
              : 'Falta pagar',
          style: letra(context, 15, cor: cores.tinta.withValues(alpha: 0.75)),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: NumeroRolante(
            formatarDinheiro(falta),
            estilo: letra(context, 44, peso: 800),
          ),
        ),
        if (total > 0) ...[
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Progresso(pago / total, cores.entrada),
          ),
          const SizedBox(height: 10),
          Text(
            [
              '${formatarDinheiro(pago)} pagos de ${formatarDinheiro(total)}',
              if (parte != null) 'As contas são $parte% da sua renda do mês',
            ].join('\n'),
            textAlign: TextAlign.center,
            style: letra(context, 13, suave: true).copyWith(height: 1.5),
          ),
        ],
      ],
    );
  }
}

class _Inicial extends StatelessWidget {
  final String nome;
  const _Inicial(this.nome);

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle, color: cores.relevo),
      child: Text(
        nome.characters.first.toUpperCase(),
        style: letra(context, 16, peso: 800),
      ),
    );
  }
}

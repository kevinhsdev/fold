// =====================================================================
// tela_contas.dart: o que tem para pagar e receber no mês, os cartões,
// quem me deve e as contas fixas. É a planilha da casa, só que ela mesma
// diz o que vence e o que atrasou.
// =====================================================================

import 'package:material_ui/material_ui.dart';
import 'assinaturas.dart';
import 'bancos.dart';
import 'carteira.dart';
import 'componentes.dart';
import 'descobertas.dart';
import 'folha_descobertas.dart' show CartaoConsumo, CartaoPrazos;
import 'folha_trabalho.dart' show SeletorDeLado;
import 'planejamento.dart';
import 'tela_inicio.dart' show SeletorDeMes;
import 'tema.dart';
import 'transacao.dart';

class TelaContas extends StatelessWidget {
  final Carteira carteira;
  final DateTime mes, hoje;
  final bool comTitulo;
  final ValueChanged<DateTime> aoMudarMes;
  final ValueChanged<Compromisso> aoMarcar, aoAbrirCompromisso;
  final void Function([Fixa? fixa]) aoAbrirFixa;
  final VoidCallback aoCriarCartao, aoImportar;
  final void Function(CartaoDeCredito cartao, DateTime mes) aoAbrirCartao;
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
    required this.aoCriarCartao,
    required this.aoAbrirCartao,
    required this.aoAbrirDivida,
    required this.aoAbrirAssinatura,
    required this.aoImportar,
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
    final assinaturas = acharAssinaturas(
      carteira.lista,
      carteira.fixas,
      hoje,
      ignoradas: carteira.naoAssina,
    );
    final fixas = carteira.fixas..sort((a, b) => a.dia.compareTo(b.dia));
    final prazos = prazosAbertos(carteira.lista, hoje);
    final consumos = contasComConsumo(carteira.lista);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 128),
      children: [
        if (comTitulo) ...[
          TituloDaTela(
            'Contas',
            acao: BotaoRedondo(
              Icons.upload_file_rounded,
              'Importar extrato ou planilha',
              aoImportar,
            ),
          ),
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
        _Resumo(compromissos: compromissos, mes: mes, lista: carteira.lista),
        const SizedBox(height: 12),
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
                const Convite(
                  'Nada marcado para este mês. Cadastre uma conta fixa ou um cartão e o Fold lembra do que vence.',
                ),
              for (final c in compromissos)
                LinhaDeItem(
                  key: ValueKey('${c.titulo}${c.mes}'),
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
        const SizedBox(height: 28),
        Padding(
          padding: const EdgeInsets.only(left: 8),
          child: CabecalhoDeSecao(
            'Cartões',
            acao: BotaoRedondo(Icons.add_rounded, 'Novo cartão', aoCriarCartao),
          ),
        ),
        const SizedBox(height: 8),
        if (carteira.cartoes.isEmpty)
          const Cartao(
            recuo: EdgeInsets.all(12),
            child: Convite(
              'Diga o dia em que o cartão fecha e o dia em que vence. Cada compra cai sozinha na fatura certa.',
            ),
          )
        else
          SizedBox(
            height: CartaoVisual.altura(context),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              itemCount: carteira.cartoes.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, i) {
                final cartao = carteira.cartoes[i];
                return Toque(
                  aoTocar: () => aoAbrirCartao(cartao, mes),
                  rotulo: 'Cartão ${cartao.nome}',
                  raio: 24,
                  child: CartaoVisual(
                    cartao,
                    fatura: panorama.fatura(cartao, mes),
                    usado: panorama.usado(cartao),
                    hoje: hoje,
                  ),
                );
              },
            ),
          ),
        const SizedBox(height: 28),
        Cartao(
          recuo: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: CabecalhoDeSecao(
                  'Quem me deve',
                  detalhe: devem.isEmpty
                      ? null
                      : '${formatarDinheiro(devem.fold(0, (s, d) => s + d.total))} até ${nomeDoMes(mes)}',
                ),
              ),
              if (devem.isEmpty)
                const Convite(
                  'Comprou para alguém? No lançamento, toque em "É meu" e escreva o nome. O Fold guarda quanto falta devolver.',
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
          ),
        ),
        const SizedBox(height: 12),
        Cartao(
          recuo: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: CabecalhoDeSecao(
                  'Contas fixas',
                  detalhe: fixas.isEmpty
                      ? null
                      : '${formatarDinheiro(fixas.where((f) => !f.ehEntrada && f.valeEm(mes)).fold(0, (s, f) => s + f.centavos))} por mês',
                  acao: BotaoRedondo(
                    Icons.add_rounded,
                    'Nova conta fixa',
                    aoAbrirFixa,
                  ),
                ),
              ),
              if (fixas.isEmpty)
                const Convite(
                  'Aluguel, internet, salário, streaming: cadastre uma vez e eles aparecem todo mês.',
                ),
              for (final f in fixas)
                LinhaDeItem(
                  icone: IconeCategoria(f.categoria, tamanho: 40),
                  titulo: f.descricao,
                  detalhe: _repeticao(f),
                  valor:
                      '${f.ehEntrada ? '+ ' : ''}${formatarDinheiro(f.centavos)}',
                  corDoValor: f.ehEntrada ? cores.entrada : null,
                  aoTocar: () => aoAbrirFixa(f),
                ),
            ],
          ),
        ),
        if (carteira.lado != Lado.trabalho) ...[
          const SizedBox(height: 12),
          _Anuais(
            carteira.metas.where((m) => m.anual).toList(),
            hoje: hoje,
            aoAbrir: aoAbrirMeta,
            aoCriar: aoCriarAnual,
          ),
        ],
        const SizedBox(height: 12),
        Cartao(
          recuo: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: CabecalhoDeSecao(
                  'Caça-assinaturas',
                  detalhe: assinaturas.isEmpty
                      ? null
                      : '${formatarDinheiro(assinaturas.fold(0, (s, a) => s + a.porAno))} por ano',
                ),
              ),
              if (assinaturas.isEmpty)
                const Convite(
                  'O Fold procura o que é cobrado todo mês e avisa quando o preço sobe. Traga o extrato de três meses para ele começar.',
                ),
              for (final a in assinaturas)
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
          ),
        ),
        // Estes só aparecem quando há o que mostrar.
        if (consumos.isNotEmpty) ...[
          const SizedBox(height: 12),
          CartaoConsumo(consumos, aoAbrir: aoAbrirConsumo),
        ],
        if (prazos.isNotEmpty) ...[
          const SizedBox(height: 12),
          CartaoPrazos(prazos, aoAbrir: aoEditar),
        ],
        const SizedBox(height: 12),
        Cartao(
          recuo: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: LinhaDeItem(
            icone: const IconeRedondo(Icons.storefront_rounded),
            titulo: 'Casa e negócio',
            detalhe: carteira.temTrabalho
                ? 'Separando ${carteira.nomeDoTrabalho}'
                : 'Trabalha por conta? Separe os gastos',
            valor: '',
            aoTocar: aoSepararTrabalho,
          ),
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
      if (f.fim != null) 'até ${mesCurto(f.fim!)} ${f.fim!.year}',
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
    return Cartao(
      recuo: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: CabecalhoDeSecao(
              'Uma vez por ano',
              detalhe: porMes == 0
                  ? null
                  : '${formatarDinheiro(porMes)} por mês',
              acao: BotaoRedondo(
                Icons.add_rounded,
                'Nova conta do ano',
                () => aoCriar('', somarMeses(mesDe(hoje), 1)),
              ),
            ),
          ),
          if (contas.isEmpty) ...[
            const Convite(
              'IPVA, matrícula, Natal: diga o valor e o mês, e o Fold já separa um pouco por mês.',
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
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
              valor: formatarDinheiro(m.alvo),
              aoTocar: () => aoAbrir(m),
            ),
        ],
      ),
    );
  }
}

class _Resumo extends StatelessWidget {
  final List<Compromisso> compromissos;
  final List<Transacao> lista;
  final DateTime mes;
  const _Resumo({
    required this.compromissos,
    required this.mes,
    required this.lista,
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
        somar(doMes(lista, mes), entrada: true) +
        soma(compromissos.where((c) => c.ehEntrada && !c.pago && c.mes == mes));
    final parte = renda == 0 ? null : (total / renda * 100).round();

    return Cartao(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            total == 0
                ? 'Sem contas neste mês'
                : falta == 0
                ? 'Tudo pago'
                : 'Falta pagar',
            style: letra(context, 14, suave: true),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: NumeroRolante(
              formatarDinheiro(falta),
              estilo: letra(context, 32, peso: 800),
            ),
          ),
          if (total > 0) ...[
            const SizedBox(height: 14),
            Progresso(pago / total, cores.entrada),
            const SizedBox(height: 10),
            Text(
              [
                '${formatarDinheiro(pago)} pagos de ${formatarDinheiro(total)}',
                if (parte != null) 'As contas são $parte% da sua renda do mês',
              ].join('\n'),
              style: letra(context, 13, suave: true).copyWith(height: 1.5),
            ),
          ],
        ],
      ),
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

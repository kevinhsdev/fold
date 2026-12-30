// =====================================================================
// tela_cartoes.dart: todos os cartões empilhados e, embaixo, a fatura do que
// está na frente.
// =====================================================================

import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'carteira.dart';
import 'componentes.dart';
import 'pilha_de_cartoes.dart';
import 'planejamento.dart';
import 'transacao.dart';
import 'tema.dart';
import 'tutorial.dart' show DicaDaAba;

class TelaCartoes extends StatelessWidget {
  final Carteira carteira;
  final String? aberto; // código do cartão da frente
  final DateTime? mes; // vazio: a fatura que está recebendo compras hoje
  final DateTime hoje;
  final bool comTitulo;
  final void Function(CartaoDeCredito cartao, DateTime mes) aoVer;
  final VoidCallback aoCriar;
  final ValueChanged<CartaoDeCredito> aoEditarCartao;
  final ValueChanged<Transacao> aoEditar;
  const TelaCartoes({
    super.key,
    required this.carteira,
    required this.aberto,
    required this.mes,
    required this.hoje,
    required this.comTitulo,
    required this.aoVer,
    required this.aoCriar,
    required this.aoEditarCartao,
    required this.aoEditar,
  });

  static Widget _margem(Widget filho) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: filho,
  );

  @override
  Widget build(BuildContext context) {
    final cartoes = carteira.cartoes;
    final criar = BotaoRedondo(Icons.add_rounded, 'Novo cartão', aoCriar);
    return ListView(
      // Sem margem dos lados: a fila de marcas rola até a beira da tela.
      padding: const EdgeInsets.fromLTRB(0, 12, 0, 128),
      children: [
        _margem(
          comTitulo
              ? TituloDaTela('Cartões', acao: criar)
              : CabecalhoDeSecao('Meus cartões', acao: criar),
        ),
        const SizedBox(height: 16),
        if (carteira.temDica(1)) _margem(DicaDaAba(carteira, 1)),
        if (cartoes.isEmpty)
          _margem(
            Cartao(
              recuo: const EdgeInsets.all(12),
              child: Column(
                children: [
                  const Convite(
                    'Junte aqui os cartões de todos os bancos. Diga o dia em que cada um fecha e o dia em que vence, e cada compra cai sozinha na fatura certa.',
                  ),
                  const SizedBox(height: 4),
                  BotaoPrincipal('Adicionar cartão', aoTocar: aoCriar),
                ],
              ),
            ),
          )
        else
          ..._faturas(context, cartoes),
      ],
    );
  }

  List<Widget> _faturas(BuildContext context, List<CartaoDeCredito> cartoes) {
    final atual = max(0, cartoes.indexWhere((c) => c.codigo == aberto));
    final cartao = cartoes[atual];
    final mes = this.mes ?? cartao.faturaDe(hoje);
    // A fatura inteira, dos dois lados: é ela que o banco cobra.
    final panorama = carteira.tudo(hoje);
    final faturas = [for (final c in cartoes) panorama.fatura(c, mes)];
    final fatura = faturas[atual];
    final itens = fatura.itens..sort((a, b) => b.data.compareTo(a.data));
    final lancados = {for (final t in carteira.todas) t.codigo};
    final doTrabalho = somar(itens.where((t) => t.trabalho), entrada: false);
    final fechamento =
        '${fatura.fechamento.day} de ${mesCurto(fatura.fechamento)}';

    Widget seta(int passo, IconData icone, String rotulo) => BotaoRedondo(
      icone,
      rotulo,
      () => aoVer(cartao, somarMeses(mes, passo)),
    );

    return [
      PilhaDeCartoes(
        faturas: faturas,
        atual: atual,
        usado: panorama.usado,
        hoje: hoje,
        aoEscolher: (i) => aoVer(cartoes[i], mes),
      ),
      const SizedBox(height: 16),
      _margem(
        Row(
          children: [
            seta(-1, Icons.chevron_left_rounded, 'Fatura anterior'),
            Expanded(
              child: Column(
                children: [
                  Text(
                    'Fatura de ${nomeDoMes(mes)}',
                    textAlign: TextAlign.center,
                    style: letra(context, 16, peso: 800),
                  ),
                  if (cartoes.length > 1)
                    Text(
                      'Todos os cartões: ${formatarDinheiro(faturas.fold(0, (s, f) => s + f.total))}',
                      textAlign: TextAlign.center,
                      style: letra(context, 13, suave: true),
                    ),
                ],
              ),
            ),
            seta(1, Icons.chevron_right_rounded, 'Próxima fatura'),
          ],
        ),
      ),
      const SizedBox(height: 16),
      _margem(
        Cartao(
          recuo: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: CabecalhoDeSecao(
                  cartao.nome,
                  detalhe: [
                    '${fatura.fechada(hoje) ? 'Fechou' : 'Fecha'} em $fechamento',
                    if (doTrabalho > 0)
                      '${formatarDinheiro(doTrabalho)} de ${carteira.nomeDoTrabalho}',
                  ].join(' · '),
                  acao: BotaoRedondo(
                    Icons.tune_rounded,
                    'Editar cartão',
                    () => aoEditarCartao(cartao),
                  ),
                ),
              ),
              if (fatura.vencida(hoje))
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                  child: Text(
                    'Venceu em ${fatura.vencimento.day} de ${mesCurto(fatura.vencimento)} e não foi marcada como paga.',
                    style: letra(
                      context,
                      14,
                      peso: 700,
                      cor: Cores.de(context).gasto,
                    ).copyWith(height: 1.4),
                  ),
                ),
              // Antes das compras: a lista pode ser longa.
              if (fatura.total > 0 && fatura.fechada(hoje))
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                  child: BotaoPrincipal(
                    fatura.paga
                        ? 'Desfazer pagamento'
                        : 'Paguei ${formatarDinheiro(fatura.total)}',
                    discreto: fatura.paga,
                    aoTocar: () =>
                        carteira.marcarFatura(fatura, paga: !fatura.paga),
                  ),
                ),
              if (itens.isEmpty) const Convite('Nenhuma compra nesta fatura.'),
              for (final t in itens)
                LinhaDeItem(
                  icone: IconeCategoria(t.categoria, tamanho: 40),
                  titulo: t.descricao,
                  detalhe: [
                    if (lancados.contains(t.codigo))
                      formatarDia(t.data, hoje)
                    else
                      'previsto para ${t.data.day}/${t.data.month}',
                    if (t.parcela case final p?) '${p.numero} de ${p.total}',
                    ?t.devedor,
                  ].join(' · '),
                  valor:
                      '${t.ehEntrada ? '+ ' : ''}${formatarDinheiro(t.centavos)}',
                  aoTocar: lancados.contains(t.codigo)
                      ? () => aoEditar(t)
                      : null,
                ),
            ],
          ),
        ),
      ),
    ];
  }
}

// =====================================================================
// tela_analise.dart: para onde foi o dinheiro do mês.
// =====================================================================

import 'package:material_ui/material_ui.dart';
import 'carteira.dart';
import 'componentes.dart';
import 'descobertas.dart' show calendarioDaLiberdade;
import 'folha_descobertas.dart' show CartaoAguenta, CartaoLiberdade;
import 'folha_simulador.dart' show BotaoDoQueFalta, explicarFalta;
import 'folha_trabalho.dart' show SeletorDeLado;
import 'graficos.dart';
import 'planejamento.dart';
import 'simulador.dart';
import 'tela_inicio.dart' show SeletorDeMes;
import 'tema.dart';
import 'transacao.dart';
import 'tutorial.dart' show DicaDaAba;

class TelaAnalise extends StatelessWidget {
  final Carteira carteira;
  final DateTime mes, hoje;
  final ValueChanged<DateTime> aoMudarMes;
  final void Function([String? categoria]) aoAbrirLimite;
  final ValueChanged<String> aoVerCompras;
  final bool comSeletor;
  final int adiante; // meses à frente no seletor
  const TelaAnalise({
    super.key,
    required this.carteira,
    required this.mes,
    required this.hoje,
    required this.aoMudarMes,
    required this.aoAbrirLimite,
    required this.aoVerCompras,
    required this.comSeletor,
    this.adiante = 0,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final lista = carteira.lista;
    final panorama = carteira.panorama(hoje);
    final partes = panorama.porCategoria(mes);
    final devolvido = panorama.devolvido(mes);
    final gastos = partes.fold(0, (s, p) => s + p.value);
    final total = gastos - devolvido; // o mesmo "Saiu" do Início

    TextStyle titulo() => TextStyle(
      fontSize: 18,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.3,
      color: cores.tinta,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 128),
      children: [
        if (comSeletor) ...[
          const TituloDaTela('Análise'),
          const SizedBox(height: 20),
          SeletorDeLado(carteira),
          SeletorDeMes(
            mes: mes,
            hoje: hoje,
            lista: lista,
            adiante: adiante,
            aoMudar: aoMudarMes,
          ),
          const SizedBox(height: 16),
        ],
        DicaDaAba(carteira, 3),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: partes.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 48),
                  child: Text(
                    'Sem gastos em ${nomeDoMes(mes)}.\nQuando houver, eles aparecem aqui por categoria.',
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
                      key: ValueKey(mes),
                      partes: partes,
                      centro: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Gastos',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: cores.tintaSuave,
                            ),
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            child: NumeroRolante(
                              formatarDinheiro(total),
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
                        fracao: p.value / gastos,
                        aoTocar: () => aoVerCompras(p.key),
                      ),
                    if (devolvido > 0)
                      LinhaDeItem(
                        icone: IconeCategoria('Reembolso', tamanho: 40),
                        titulo: 'Devolvido no cartão',
                        detalhe: 'Já descontado do total',
                        valor: '− ${formatarDinheiro(devolvido)}',
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 24),
        // Limite é da pessoa: no lado do negócio ele não aparece.
        if (carteira.lado != Lado.trabalho) ...[
          _CartaoLimites(
            limites: carteira.limites,
            categorias: carteira.categorias(entrada: false),
            panorama: carteira.simulador(hoje).panorama,
            mes: mes,
            aoAbrir: aoAbrirLimite,
          ),
          const SizedBox(height: 12),
        ],
        CartaoLiberdade(calendarioDaLiberdade(panorama), hoje: hoje),
        const SizedBox(height: 12),
        _CartaoPrevisao(carteira, carteira.futuro(hoje)),
        if (carteira.lado != Lado.trabalho && lista.isNotEmpty) ...[
          const SizedBox(height: 12),
          CartaoAguenta(carteira, carteira.simulador(hoje)),
        ],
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
              BarrasDosMeses(panorama, mes: mes, aoEscolher: aoMudarMes),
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
  final VoidCallback aoTocar;
  const _Linha({
    required this.categoria,
    required this.centavos,
    required this.fracao,
    required this.aoTocar,
  });

  @override
  Widget build(BuildContext context) {
    final porcento = fracao < 0.01 ? '<1%' : '${(fracao * 100).round()}%';
    return LinhaDeItem(
      icone: IconeCategoria(categoria, tamanho: 40),
      titulo: categoria,
      detalhe: '$porcento dos gastos',
      valor: formatarDinheiro(centavos),
      rotulo:
          '$categoria: ${formatarDinheiro(centavos)}, $porcento. Ver as compras',
      seta: Icon(
        Icons.chevron_right_rounded,
        color: Cores.de(context).tintaSuave,
      ),
      aoTocar: aoTocar,
    );
  }
}

// Com quanto ela termina cada um dos próximos doze meses, pela mesma conta do
// "E se eu comprar?".
class _CartaoPrevisao extends StatelessWidget {
  final Carteira carteira;
  final Simulador simulador;
  const _CartaoPrevisao(this.carteira, this.simulador);

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final panorama = simulador.panorama;
    final planejou = panorama.fixas.isNotEmpty || panorama.cartoes.isNotEmpty;
    final temRenda = panorama.fixas.any((f) => f.ehEntrada);
    final meses = simulador.proximos;
    final vermelho = meses.where((m) => m.sobra < 0).firstOrNull;
    final falta = simulador.falta;
    final negocio = carteira.lado == Lado.trabalho;

    Widget frase(String texto, {Color? cor}) => Text(
      texto,
      style: letra(
        context,
        14,
        peso: cor == null ? 500 : 600,
        suave: cor == null,
        cor: cor,
      ).copyWith(height: 1.45),
    );

    return Cartao(
      recuo: const EdgeInsets.all(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const CabecalhoDeSecao('Próximos meses'),
            if (falta != null) ...[
              frase(
                'Ainda não sei dizer. ${negocio ? 'Com um mês completo de gastos do negócio, eu mostro.' : explicarFalta(falta)}',
              ),
              if (!negocio) ...[
                const SizedBox(height: 12),
                BotaoDoQueFalta(carteira, falta),
              ],
              const SizedBox(height: 8),
            ] else if (!planejou)
              frase(
                'Cadastre o salário e as contas fixas, na aba Contas, para ver com quanto você termina cada mês.',
              )
            else ...[
              frase(
                vermelho != null
                    ? 'Do jeito que está, falta dinheiro em ${nomeDoMes(vermelho.mes)}.'
                    : 'Do jeito que está, não falta dinheiro em nenhum mês.',
                cor: vermelho != null ? cores.gasto : null,
              ),
              const SizedBox(height: 16),
              LinhaDosMeses(meses),
              const SizedBox(height: 12),
              Text(
                [
                  'Já tirei as contas, as faturas, as metas e ${formatarDinheiro(simulador.diaADia!)} por mês do dia a dia.',
                  if (!temRenda)
                    'Não há salário nas contas fixas, então não conto renda nenhuma.',
                ].join(' '),
                style: letra(
                  context,
                  13,
                  peso: 500,
                  suave: true,
                ).copyWith(height: 1.45),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// Quanto já foi de cada limite. A frase diz a situação, não só a cor.
class _CartaoLimites extends StatelessWidget {
  final Map<String, int> limites;
  final List<String> categorias;
  final Panorama panorama;
  final DateTime mes;
  final void Function([String? categoria]) aoAbrir;
  const _CartaoLimites({
    required this.limites,
    required this.categorias,
    required this.panorama,
    required this.mes,
    required this.aoAbrir,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    // Quem está mais perto de estourar aparece primeiro.
    final linhas = [
      for (final MapEntry(key: nome, value: limite) in limites.entries)
        (nome: nome, limite: limite, gasto: panorama.gastoDe(nome, mes)),
    ]..sort((a, b) => (b.gasto / b.limite).compareTo(a.gasto / a.limite));
    final temLivre = categorias.any((c) => !limites.containsKey(c));

    return Cartao(
      recuo: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Limites',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                      color: cores.tinta,
                    ),
                  ),
                ),
                if (temLivre)
                  BotaoRedondo(Icons.add_rounded, 'Novo limite', aoAbrir)
                else
                  const SizedBox(height: 44),
              ],
            ),
          ),
          if (linhas.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Text(
                'Escolha quanto quer gastar por mês numa categoria. Quando chegar perto, o aviso aparece aqui no app.',
                style: TextStyle(
                  fontSize: 14,
                  height: 1.45,
                  fontWeight: FontWeight.w500,
                  color: cores.tintaSuave,
                ),
              ),
            ),
          for (final l in linhas) _linha(context, l.nome, l.gasto, l.limite),
          if (linhas.isNotEmpty && panorama.cartoes.isNotEmpty)
            const Convite(
              'Compra no cartão conta no mês em que a fatura vence.',
            ),
        ],
      ),
    );
  }

  Widget _linha(BuildContext context, String nome, int gasto, int limite) {
    final cores = Cores.de(context);
    final (cor, frase) = switch (situacaoDoLimite(gasto, limite)) {
      Situacao.estourado => (
        cores.gasto,
        'Passou ${formatarDinheiro(gasto - limite)}',
      ),
      Situacao.perto => (
        corDe('Alimentação'),
        gasto == limite
            ? 'No limite'
            : 'Quase lá, restam ${formatarDinheiro(limite - gasto)}',
      ),
      Situacao.tranquilo => (
        cores.entrada,
        'Restam ${formatarDinheiro(limite - gasto)}',
      ),
    };
    return Toque(
      aoTocar: () => aoAbrir(nome),
      rotulo:
          'Limite de $nome: ${formatarDinheiro(gasto)} de ${formatarDinheiro(limite)}. $frase',
      escala: 0.98,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Row(
          children: [
            IconeCategoria(nome, tamanho: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          nome,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: cores.tinta,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        formatarDinheiro(limite),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: cores.tintaSuave,
                          fontFeatures: algarismosFixos,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  Progresso(gasto / limite, cor),
                  const SizedBox(height: 6),
                  Text(
                    frase,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: cor == cores.gasto ? cor : cores.tintaSuave,
                      fontFeatures: algarismosFixos,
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

// =====================================================================
// tela_analise.dart: para onde foi o dinheiro do mês.
// =====================================================================

import 'package:material_ui/material_ui.dart';
import 'carteira.dart';
import 'componentes.dart';
import 'descobertas.dart' show calendarioDaLiberdade;
import 'folha_descobertas.dart' show CartaoAguenta, CartaoLiberdade;
import 'folha_trabalho.dart' show SeletorDeLado;
import 'graficos.dart';
import 'planejamento.dart';
import 'tela_inicio.dart' show SeletorDeMes;
import 'tema.dart';
import 'transacao.dart';
import 'tutorial.dart' show Marco;

class TelaAnalise extends StatefulWidget {
  final Carteira carteira;
  final DateTime mes, hoje;
  final ValueChanged<DateTime> aoMudarMes;
  final void Function([String? categoria]) aoAbrirLimite;
  final bool comSeletor;
  const TelaAnalise({
    super.key,
    required this.carteira,
    required this.mes,
    required this.hoje,
    required this.aoMudarMes,
    required this.aoAbrirLimite,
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
    final panorama = widget.carteira.panorama(widget.hoje);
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
        if (widget.comSeletor) ...[
          const TituloDaTela('Análise'),
          const SizedBox(height: 20),
          SeletorDeLado(widget.carteira),
          SeletorDeMes(
            mes: widget.mes,
            hoje: widget.hoje,
            lista: lista,
            aoMudar: widget.aoMudarMes,
          ),
          const SizedBox(height: 16),
        ],
        Marco(
          'rosca',
          child: Cartao(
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
        ),
        const SizedBox(height: 12),
        // Limite é da pessoa: no lado do negócio ele não aparece.
        if (widget.carteira.lado != Lado.trabalho) ...[
          Marco(
            'limites',
            child: _CartaoLimites(
              limites: widget.carteira.limites,
              categorias: widget.carteira.categorias(entrada: false),
              lista: widget.carteira.listaDaPessoa,
              mes: widget.mes,
              aoAbrir: widget.aoAbrirLimite,
            ),
          ),
          const SizedBox(height: 12),
        ],
        CartaoLiberdade(calendarioDaLiberdade(panorama), hoje: widget.hoje),
        const SizedBox(height: 12),
        _CartaoPrevisao(panorama),
        if (widget.carteira.lado != Lado.trabalho && lista.isNotEmpty) ...[
          const SizedBox(height: 12),
          CartaoAguenta(widget.carteira.simulador(widget.hoje)),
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

// O "mês a mês" da planilha: o que entra, o que sai e com quanto a pessoa
// termina cada um dos próximos doze meses.
class _CartaoPrevisao extends StatelessWidget {
  final Panorama panorama;
  const _CartaoPrevisao(this.panorama);

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final planejou = panorama.fixas.isNotEmpty || panorama.cartoes.isNotEmpty;
    final meses = panorama.previsao(12);
    final vermelho = meses.where((m) => m.acumulado < 0).firstOrNull;
    final ultimo = meses.last;

    Widget linha(List<String> celulas, List<Color?> tons, {bool topo = false}) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            for (final (i, texto) in celulas.indexed)
              Expanded(
                flex: i == 0 ? 3 : 4,
                child: Text(
                  texto,
                  textAlign: i == 0 ? TextAlign.left : TextAlign.right,
                  maxLines: 1,
                  style: letra(
                    context,
                    topo ? 12 : 14,
                    peso: topo || i != 0 && i != 3 ? 600 : 700,
                    suave: topo || i == 1 || i == 2,
                    cor: tons[i],
                  ),
                ),
              ),
          ],
        ),
      );
    }

    const semCor = <Color?>[null, null, null, null];
    return Cartao(
      recuo: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const CabecalhoDeSecao('Próximos meses'),
            Text(
              !planejou
                  ? 'Cadastre suas contas fixas e cartões em Contas para ver com quanto você termina cada mês.'
                  : vermelho != null
                  ? 'Só com o que já está marcado, falta dinheiro em ${nomeDoMes(vermelho.mes)}.'
                  : 'Só com o que já está marcado, você chegaria a ${nomeDoMes(ultimo.mes)} com ${formatarDinheiro(ultimo.acumulado)}.',
              style: letra(
                context,
                14,
                suave: vermelho == null || !planejou,
                cor: planejou && vermelho != null ? cores.gasto : null,
              ).copyWith(height: 1.45),
            ),
            if (planejou) ...[
              const SizedBox(height: 8),
              linha(
                const ['Mês', 'Entra', 'Sai', 'Saldo no fim'],
                semCor,
                topo: true,
              ),
              for (final m in meses)
                linha(
                  [
                    m.mes.month == 1
                        ? '${mesCurto(m.mes)} ${m.mes.year % 100}'
                        : mesCurto(m.mes),
                    formatarInteiro(m.entradas),
                    formatarInteiro(m.contas + m.cartoes),
                    formatarInteiro(m.acumulado),
                  ],
                  [null, null, null, m.acumulado < 0 ? cores.gasto : null],
                ),
              const SizedBox(height: 4),
              Text(
                'Em reais. Conta o que já foi lançado, as contas fixas e as faturas. O mercado e os outros gastos do dia a dia ainda vão sair daí.',
                style: letra(
                  context,
                  12,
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
  final List<Transacao> lista;
  final DateTime mes;
  final void Function([String? categoria]) aoAbrir;
  const _CartaoLimites({
    required this.limites,
    required this.categorias,
    required this.lista,
    required this.mes,
    required this.aoAbrir,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    // Quem está mais perto de estourar aparece primeiro.
    final linhas = [
      for (final MapEntry(key: nome, value: limite) in limites.entries)
        (nome: nome, limite: limite, gasto: gastoDaCategoria(lista, mes, nome)),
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
                'Escolha quanto quer gastar por mês numa categoria e o Fold avisa quando chegar perto.',
                style: TextStyle(
                  fontSize: 14,
                  height: 1.45,
                  fontWeight: FontWeight.w500,
                  color: cores.tintaSuave,
                ),
              ),
            ),
          for (final l in linhas) _linha(context, l.nome, l.gasto, l.limite),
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

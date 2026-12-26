// =====================================================================
// folha_descobertas.dart: "você reconhece esta compra?", o que fazer num
// golpe, a conta de luz explicada e os cartões que moram em Contas e Análise.
// =====================================================================

import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'carteira.dart';
import 'componentes.dart';
import 'descobertas.dart';
import 'fala.dart' show descreverMeses;
import 'simulador.dart';
import 'tema.dart';
import 'transacao.dart';

String descreverAlarme(Estranha e) => switch (e.alarme) {
  Alarme.repetida => 'Cobrança repetida?',
  Alarme.acima => 'Muito acima do normal',
  Alarme.lugarNovo => 'Lugar novo, valor alto',
};

TextStyle _texto(BuildContext context) =>
    letra(context, 15, peso: 500, suave: true).copyWith(height: 1.45);

// Fecha devolvendo o que a pessoa quer fazer, ou nada se foi ela.
enum AcaoDaEstranha { apagar, golpe }

class FolhaEstranha extends StatelessWidget {
  final Carteira carteira;
  final Estranha estranha;
  const FolhaEstranha(this.carteira, this.estranha, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = estranha.t;
    final repetida = estranha.alarme == Alarme.repetida;
    final motivo = switch (estranha.alarme) {
      Alarme.repetida =>
        'Há outra igual no mesmo dia: mesmo lugar e mesmo valor. Se o banco cobrou em dobro, peça o estorno à loja ou conteste no app.',
      Alarme.acima =>
        'Aqui você costuma gastar perto de ${formatarDinheiro(estranha.comum)}.',
      Alarme.lugarNovo =>
        'Você nunca comprou aqui, e é mais do que o seu maior gasto até hoje, de ${formatarDinheiro(estranha.comum)}.',
    };
    return Folha(
      child: Column(
        children: [
          const TopoDaFolha(centro: TituloDaFolha('Você reconhece?')),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${t.descricao} · ${formatarDia(t.data, DateTime.now())}',
                  textAlign: TextAlign.center,
                  style: letra(context, 15, peso: 700),
                ),
                Text(
                  formatarDinheiro(t.centavos * (t.parcela?.total ?? 1)),
                  textAlign: TextAlign.center,
                  style: letra(context, 38, peso: 800),
                ),
                const SizedBox(height: 8),
                Text(
                  motivo,
                  textAlign: TextAlign.center,
                  style: _texto(context),
                ),
                const SizedBox(height: 20),
                BotaoPrincipal(
                  repetida ? 'Foram duas mesmo' : 'Fui eu',
                  aoTocar: () {
                    carteira.conhecer(t.codigo);
                    Navigator.pop(context);
                  },
                ),
                const SizedBox(height: 8),
                BotaoPrincipal(
                  repetida ? 'Apagar a repetida' : 'Não fui eu',
                  discreto: true,
                  aoTocar: () => Navigator.pop<AcaoDaEstranha>(
                    context,
                    repetida ? AcaoDaEstranha.apagar : AcaoDaEstranha.golpe,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// O passo a passo. Marcar o golpe deixa o prazo à vista no Início.
class FolhaGolpe extends StatelessWidget {
  final Carteira carteira;
  final Transacao t;
  const FolhaGolpe(this.carteira, this.t, {super.key});

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final marcado = t.detalhes?.golpe ?? false;
    final noCartao = carteira.cartoes.any((c) => c.codigo == t.cartao);
    final resta = restaParaContestar(t, DateTime.now());
    final passos = noCartao
        ? const [
            (
              'Bloqueie o cartão',
              'No app do banco, agora. Dá para desbloquear depois.',
            ),
            (
              'Conteste a compra',
              'No app, abra a compra na fatura e diga que não reconhece. Se não achar a opção, ligue para o número atrás do cartão.',
            ),
            (
              'Guarde o protocolo',
              'Anote o número e o dia em que você avisou.',
            ),
          ]
        : const [
            (
              'Conteste no app do banco',
              'Abra o extrato, toque no Pix e procure "contestar" ou "devolução". Faça isso já: o banco só consegue bloquear o dinheiro enquanto ele está em alguma conta.',
            ),
            (
              'Guarde o protocolo',
              'Salve também as conversas, o comprovante e o nome de quem recebeu.',
            ),
            (
              'Registre a ocorrência',
              'Dá para fazer pela internet, na delegacia online do seu estado.',
            ),
            (
              'Troque as senhas',
              'Se você passou senha, código ou instalou algum app, avise o banco também disso.',
            ),
          ];
    return Folha(
      child: Column(
        children: [
          const TopoDaFolha(centro: TituloDaFolha('Não reconheço')),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!noCartao) ...[
                  Text(
                    resta > 0
                        ? resta == 1
                              ? 'Último dia para contestar'
                              : 'Faltam $resta dias para contestar'
                        : 'O prazo de contestação passou',
                    textAlign: TextAlign.center,
                    style: letra(
                      context,
                      24,
                      peso: 800,
                      cor: resta > 10 ? null : cores.gasto,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    resta > 0
                        ? 'São $diasParaContestar dias a partir do Pix. Quanto antes, maior a chance.'
                        : 'Eram $diasParaContestar dias a partir do Pix. Fale com o banco mesmo assim.',
                    textAlign: TextAlign.center,
                    style: _texto(context),
                  ),
                  const SizedBox(height: 20),
                ],
                for (final (i, (titulo, detalhe)) in passos.indexed)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 32,
                          child: Text(
                            '${i + 1}',
                            style: letra(
                              context,
                              20,
                              peso: 800,
                              cor: cores.entrada,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                titulo,
                                style: letra(context, 16, peso: 800),
                              ),
                              const SizedBox(height: 2),
                              Text(detalhe, style: _texto(context)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                if (!noCartao)
                  Text(
                    'Isso vale para golpe e fraude. Pix mandado para a pessoa errada ou compra de que você se arrependeu não entram: aí é pedir a quem recebeu.',
                    style: letra(
                      context,
                      13,
                      suave: true,
                    ).copyWith(height: 1.45),
                  ),
                const SizedBox(height: 20),
                if (!marcado)
                  BotaoPrincipal(
                    noCartao ? 'Acompanhar' : 'Acompanhar o prazo',
                    aoTocar: () {
                      carteira.guardarTodos([t.comDetalhe('golpe', true)]);
                      Navigator.pop(context);
                    },
                  )
                else ...[
                  BotaoPrincipal(
                    'O dinheiro voltou',
                    aoTocar: () {
                      carteira.guardarTodos([
                        t.comDetalhe('golpe', false),
                        devolver(t, DateTime.now()),
                      ]);
                      Navigator.pop(context);
                    },
                  ),
                  const SizedBox(height: 8),
                  BotaoPrincipal(
                    'Parar de acompanhar',
                    discreto: true,
                    aoTocar: () {
                      carteira
                        ..conhecer(t.codigo)
                        ..guardarTodos([t.comDetalhe('golpe', false)]);
                      Navigator.pop(context);
                    },
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------- LUZ E ÁGUA -----------------------------

String _cadaUm(String unidade) => unidade == 'kWh' ? 'cada kWh' : 'cada m³';

// "Subiu R$ 32,00: usou mais" ou, onde o espaço é curto, "Subiu: usou mais".
String resumirConsumo(Consumo c, {bool curto = false}) {
  if (c.diferenca == 0) return 'Igual à conta anterior';
  final verbo = c.diferenca > 0 ? 'Subiu' : 'Caiu';
  final motivo = (c.porUso.abs() >= c.porPreco.abs())
      ? (c.porUso > 0 ? 'usou mais' : 'usou menos')
      : (c.porPreco > 0 ? 'ficou mais cara' : 'ficou mais barata');
  if (curto) return '$verbo: $motivo';
  return '$verbo ${formatarDinheiro(c.diferenca.abs())}: $motivo';
}

class FolhaConsumo extends StatelessWidget {
  final List<Transacao> contas; // da mais nova para a mais antiga
  const FolhaConsumo(this.contas, {super.key});

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final agora = contas.first;
    final unidade = unidadeDe(agora.descricao) ?? 'kWh';
    final antes = contas.skip(1).firstOrNull;
    final anoPassado = contas
        .where((t) => mesDe(t.data) == somarMeses(mesDe(agora.data), -12))
        .firstOrNull;
    final maior = contas.take(12).map((t) => t.detalhes!.consumo!).reduce(max);

    Widget comparar(Transacao com) {
      final c = Consumo(com, agora);
      String mais(int v) => '${v > 0 ? '+ ' : ''}${formatarDinheiro(v)}';
      Widget linha(String nome, String detalhe, int valor) => LinhaDeItem(
        icone: IconeRedondo(
          nome == 'Consumo' ? Icons.speed_rounded : Icons.sell_rounded,
        ),
        titulo: nome,
        detalhe: detalhe,
        valor: mais(valor),
        corDoValor: valor > 0
            ? cores.gasto
            : valor < 0
            ? cores.entrada
            : null,
      );
      final uso = formatarMedida(c.aMais.abs());
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
            child: Text(
              'Comparando com ${tituloDoMes(com.data, agora.data).toLowerCase()}',
              style: letra(context, 13, suave: true),
            ),
          ),
          linha(
            'Consumo',
            c.aMais == 0
                ? 'Usou o mesmo tanto'
                : 'Usou $uso $unidade a ${c.aMais > 0 ? 'mais' : 'menos'}',
            c.porUso,
          ),
          linha(
            'Preço',
            c.tarifa == 0
                ? 'Quase não mudou por $unidade'
                : '${_cadaUm(unidade)[0].toUpperCase()}${_cadaUm(unidade).substring(1)} ${c.tarifa > 0 ? 'subiu' : 'caiu'} ${c.tarifa.abs()}%',
            c.porPreco,
          ),
        ],
      );
    }

    return Folha(
      child: Column(
        children: [
          TopoDaFolha(centro: TituloDaFolha(agora.descricao)),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  antes == null
                      ? 'Falta a próxima conta'
                      : resumirConsumo(Consumo(antes, agora)),
                  textAlign: TextAlign.center,
                  style: letra(context, 20, peso: 800),
                ),
                const SizedBox(height: 4),
                Text(
                  '${formatarMedida(agora.detalhes!.consumo!)} $unidade em ${nomeDoMes(agora.data)}, por ${formatarDinheiro(agora.centavos)}',
                  textAlign: TextAlign.center,
                  style: letra(context, 14, suave: true),
                ),
                if (antes == null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      'Anote o consumo da próxima também. Aí eu separo o que você gastou a mais do que ficou mais caro.',
                      textAlign: TextAlign.center,
                      style: _texto(context),
                    ),
                  )
                else
                  comparar(antes),
                if (anoPassado != null && anoPassado.codigo != antes?.codigo)
                  comparar(anoPassado),
                const SizedBox(height: 12),
                for (final t in contas.take(12))
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 7,
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 44,
                          child: Text(
                            mesCurto(t.data),
                            style: letra(context, 13, suave: true),
                          ),
                        ),
                        Expanded(
                          child: Progresso(
                            t.detalhes!.consumo! / maior,
                            cores.entrada,
                          ),
                        ),
                        SizedBox(
                          width: 92,
                          child: Text(
                            '${formatarMedida(t.detalhes!.consumo!)} $unidade',
                            textAlign: TextAlign.right,
                            style: letra(context, 13, peso: 700),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------- CARTÕES DAS TELAS -------------------------

class CartaoConsumo extends StatelessWidget {
  final List<List<Transacao>> contas;
  final ValueChanged<List<Transacao>> aoAbrir;
  const CartaoConsumo(this.contas, {super.key, required this.aoAbrir});

  @override
  Widget build(BuildContext context) => Cartao(
    recuo: const EdgeInsets.all(12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(left: 8),
          child: CabecalhoDeSecao('Luz e água'),
        ),
        for (final c in contas)
          LinhaDeItem(
            icone: IconeCategoria(c.first.categoria, tamanho: 40),
            titulo: c.first.descricao,
            detalhe: c.length == 1
                ? 'Falta a próxima para comparar'
                : resumirConsumo(Consumo(c[1], c[0]), curto: true),
            valor:
                '${formatarMedida(c.first.detalhes!.consumo!)} ${unidadeDe(c.first.descricao) ?? 'kWh'}',
            aoTocar: () => aoAbrir(c),
          ),
      ],
    ),
  );
}

String descreverPrazo(Prazo p) {
  final quando = switch (p.dias) {
    0 => 'só até hoje',
    1 => 'até amanhã',
    <= 30 => 'mais ${p.dias} dias',
    _ => 'até ${mesCurto(p.ate)} de ${p.ate.year}',
  };
  return p.troca ? 'Dá para devolver, $quando' : 'Na garantia, $quando';
}

class CartaoPrazos extends StatelessWidget {
  final List<Prazo> prazos;
  final ValueChanged<Transacao> aoAbrir;
  const CartaoPrazos(this.prazos, {super.key, required this.aoAbrir});

  @override
  Widget build(BuildContext context) => Cartao(
    recuo: const EdgeInsets.all(12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(left: 8),
          child: CabecalhoDeSecao('Trocas e garantias'),
        ),
        for (final p in prazos)
          LinhaDeItem(
            icone: IconeRedondo(
              p.troca
                  ? Icons.assignment_return_rounded
                  : Icons.verified_rounded,
            ),
            titulo: p.t.descricao,
            detalhe: descreverPrazo(p),
            corDoDetalhe: p.troca && p.dias <= 2
                ? Cores.de(context).gasto
                : null,
            valor: formatarDinheiro(p.t.centavos * (p.t.parcela?.total ?? 1)),
            aoTocar: () => aoAbrir(p.t),
          ),
      ],
    ),
  );
}

// "Em março acaba o sofá e sobram R$ 180 por mês."
class CartaoLiberdade extends StatelessWidget {
  final List<Fim> fins;
  final DateTime hoje;
  const CartaoLiberdade(this.fins, {super.key, required this.hoje});

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final porMes = <DateTime, List<Fim>>{};
    for (final f in fins) {
      (porMes[f.livre] ??= []).add(f);
    }
    final total = fins.fold(0, (s, f) => s + f.porMes);
    var livre = 0;
    return Cartao(
      recuo: const EdgeInsets.all(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const CabecalhoDeSecao('Calendário da liberdade'),
            Text(
              fins.isEmpty
                  ? 'Nenhuma parcela em aberto. Quando houver, eu digo em que mês ela acaba e quanto sobra.'
                  : 'Até ${tituloDoMes(porMes.keys.last, hoje).toLowerCase()}, ${formatarDinheiro(total)} por mês voltam para você.',
              style: letra(
                context,
                14,
                peso: 500,
                suave: true,
              ).copyWith(height: 1.45),
            ),
            for (final MapEntry(key: mes, value: itens) in porMes.entries)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 76,
                      child: Text(
                        mes.year == hoje.year
                            ? mesCurto(mes)
                            : '${mesCurto(mes)} ${mes.year}',
                        style: letra(context, 14, peso: 800),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final f in itens)
                            Text(
                              '${f.nome} acaba',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: letra(context, 14, peso: 700),
                            ),
                          Text(
                            '${formatarDinheiro(livre += itens.fold(0, (s, f) => s + f.porMes))} livres por mês',
                            style: letra(context, 13, suave: true),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '+ ${formatarDinheiro(itens.fold(0, (s, f) => s + f.porMes))}',
                      style: letra(context, 14, peso: 700, cor: cores.entrada),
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

// "Quanto tempo eu aguento" se a renda parar.
class CartaoAguenta extends StatelessWidget {
  final Simulador simulador;
  const CartaoAguenta(this.simulador, {super.key});

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final (:meses, :porMes) = simulador.aguenta;
    final guardado = simulador.metas.fold(0, (s, m) => s + m.guardado);
    return Cartao(
      recuo: const EdgeInsets.all(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const CabecalhoDeSecao('E se a renda parar?'),
            Text(
              porMes == 0
                  ? 'Ainda não sei quanto você gasta num mês. Cadastre as contas fixas ou espere um mês completo.'
                  : descreverMeses(meses),
              style: porMes == 0
                  ? _texto(context)
                  : letra(context, 24, peso: 800),
            ),
            if (porMes > 0) ...[
              const SizedBox(height: 12),
              Progresso(
                min(1, meses / 6),
                meses >= 3 ? cores.entrada : cores.gasto,
              ),
              const SizedBox(height: 10),
              Text(
                [
                  'Você gasta perto de ${formatarDinheiro(porMes)} por mês.',
                  // Sem isto, dividir o saldo pelo gasto não daria o número acima.
                  if (simulador.panorama.lista.any(
                    (t) =>
                        t.parcela != null &&
                        !t.ehEntrada &&
                        t.data.isAfter(simulador.panorama.hoje),
                  ))
                    'Já conto que ele cai quando as parcelas acabam.',
                  if (guardado > 0)
                    'Conto também os ${formatarDinheiro(guardado)} das metas.',
                  'A barra fica cheia com seis meses de reserva.',
                ].join(' '),
                style: letra(context, 13, suave: true).copyWith(height: 1.45),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

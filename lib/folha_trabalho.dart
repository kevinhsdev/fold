// =====================================================================
// folha_trabalho.dart: separar o negócio da casa, tirar dinheiro dele e
// descobrir de quanto pode ser o salário de quem trabalha por conta.
// =====================================================================

import 'package:material_ui/material_ui.dart';
import 'carteira.dart';
import 'componentes.dart';
import 'descobertas.dart';
import 'folha_fixa.dart' show EscolhaDeDia;
import 'planejamento.dart';
import 'teclado.dart';
import 'tema.dart';
import 'transacao.dart';

// Tudo, Pessoal ou o negócio: o que as telas mostram.
class SeletorDeLado extends StatelessWidget {
  final Carteira carteira;
  const SeletorDeLado(this.carteira, {super.key});

  @override
  Widget build(BuildContext context) => carteira.temTrabalho
      ? Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Alternador(
            opcoes: ['Tudo', 'Pessoal', carteira.nomeDoTrabalho],
            atual: carteira.lado.index,
            aoMudar: (i) => carteira.verLado(Lado.values[i]),
          ),
        )
      : const SizedBox();
}

// De quem é este lançamento. Tocar troca.
class PilulaDoLado extends StatelessWidget {
  final Carteira carteira;
  final bool trabalho;
  final String prefixo;
  final ValueChanged<bool> aoMudar;
  const PilulaDoLado(
    this.carteira, {
    super.key,
    required this.trabalho,
    required this.aoMudar,
    this.prefixo = '',
  });

  @override
  Widget build(BuildContext context) {
    final nome = trabalho ? carteira.nomeDoTrabalho : 'Pessoal';
    return Pilula(
      '$prefixo$nome',
      rotulo: '${prefixo}De: $nome',
      icone: trabalho ? Icons.storefront_rounded : Icons.home_rounded,
      aoTocar: () => aoMudar(!trabalho),
    );
  }
}

// Liga a separação e dá nome ao negócio.
class FolhaTrabalho extends StatefulWidget {
  final Carteira carteira;
  const FolhaTrabalho(this.carteira, {super.key});

  @override
  State<FolhaTrabalho> createState() => _FolhaTrabalhoState();
}

class _FolhaTrabalhoState extends State<FolhaTrabalho> {
  late final _nome = TextEditingController(
    text: widget.carteira.nomeDoTrabalho,
  );

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  void _salvar() {
    final nome = _nome.text.trim();
    if (nome.isEmpty) return;
    widget.carteira.separarTrabalho(nome);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final ligado = widget.carteira.temTrabalho;
    return Folha(
      child: Column(
        children: [
          const TopoDaFolha(centro: TituloDaFolha('Casa e negócio')),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Em cada gasto e em cada entrada você diz se é seu ou do negócio. O "livre para gastar hoje" passa a olhar só o que é seu, e o que você retira do negócio entra como o seu salário.',
                  style: letra(
                    context,
                    15,
                    peso: 500,
                    suave: true,
                  ).copyWith(height: 1.45),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _nome,
                  maxLength: 14, // cabe no seletor do Início
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _salvar(),
                  style: letra(context, 15),
                  decoration: decorarCampo(
                    Cores.de(context),
                    'Nome, como Consultório ou Loja',
                  ),
                ),
                const SizedBox(height: 16),
                BotaoPrincipal(
                  ligado ? 'Salvar nome' : 'Separar',
                  aoTocar: _salvar,
                ),
                if (ligado) ...[
                  const SizedBox(height: 8),
                  if (widget.carteira.podeJuntar)
                    BotaoPrincipal(
                      'Parar de separar',
                      discreto: true,
                      aoTocar: () {
                        widget.carteira.juntarTrabalho();
                        Navigator.pop(context);
                      },
                    )
                  else
                    Text(
                      'Para parar de separar, primeiro passe para "Pessoal" o que está marcado como do negócio.',
                      textAlign: TextAlign.center,
                      style: letra(context, 13, suave: true),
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

// Tira dinheiro do negócio: agora, ou todo mês no mesmo dia.
class FolhaRetirada extends StatefulWidget {
  final Carteira carteira;
  final Transacao? editar;
  final Fixa? fixa;
  final int sugestao;
  final bool todoMes;
  const FolhaRetirada(
    this.carteira, {
    super.key,
    this.editar,
    this.fixa,
    this.sugestao = 0,
    this.todoMes = false,
  });

  @override
  State<FolhaRetirada> createState() => _FolhaRetiradaState();
}

class _FolhaRetiradaState extends State<FolhaRetirada> with DigitaValor {
  final _hoje = DateTime.now();
  late bool _todoMes = widget.todoMes || widget.fixa != null;
  late int _dia = widget.fixa?.dia ?? 5;
  bool _escolhendoDia = false;

  bool get _editando => widget.editar != null || widget.fixa != null;

  @override
  void initState() {
    super.initState();
    centavos = widget.sugestao > 0
        ? widget.sugestao
        : widget.editar?.centavos ?? widget.fixa?.centavos ?? 0;
  }

  void _salvar() {
    if (centavos == 0) return recusar();
    final carteira = widget.carteira;
    if (_todoMes) {
      // Já existe um salário todo mês? É ele que muda, para não sair dois.
      final antiga =
          widget.fixa?.real ??
          carteira.todasFixas.where((f) => f.ehRetirada).firstOrNull;
      carteira.guardarFixa(
        Fixa(
          codigo: antiga?.codigo,
          descricao: 'Retirada',
          categoria: categoriaDaRetirada,
          centavos: centavos,
          dia: _dia,
          ehEntrada: false,
          trabalho: true,
          // O dia deste mês já passou: começa no próximo.
          inicio:
              antiga?.inicio ??
              somarMeses(mesDe(_hoje), _dia < _hoje.day ? 1 : 0),
          pulados: antiga?.pulados ?? const {},
        ),
      );
    } else {
      final t = retirar(centavos, widget.editar?.data ?? _hoje);
      carteira.guardarTodos([
        widget.editar == null
            ? t
            : t.com({'id': widget.editar!.id, 'codigo': widget.editar!.codigo}),
      ]);
    }
    Navigator.pop(context);
  }

  void _apagar() {
    if (widget.editar case final t?) widget.carteira.apagarTodos([t]);
    if (widget.fixa case final f?) widget.carteira.apagarFixa(f);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final nome = widget.carteira.nomeDoTrabalho;
    final tem = widget.carteira.panorama(_hoje, Lado.trabalho).saldoHoje;
    return Focus(
      autofocus: true,
      onKeyEvent: tecla,
      child: Folha(
        child: Column(
          children: [
            TopoDaFolha(
              centro: _editando
                  ? const TituloDaFolha('Retirada')
                  : SizedBox(
                      width: 208,
                      child: Alternador(
                        opcoes: const ['Agora', 'Todo mês'],
                        atual: _todoMes ? 1 : 0,
                        aoMudar: (i) => setState(() {
                          _todoMes = i == 1;
                          _escolhendoDia = false;
                        }),
                      ),
                    ),
              acao: _editando
                  ? BotaoRedondo(
                      Icons.delete_rounded,
                      'Apagar retirada',
                      _apagar,
                      cor: Cores.de(context).gasto,
                    )
                  : null,
            ),
            const SizedBox(height: 16),
            Text('De $nome para você', style: letra(context, 13, suave: true)),
            ValorGrande(centavos: centavos, erros: erros),
            if (_todoMes)
              Pilula(
                'Todo dia $_dia',
                icone: Icons.event_repeat_rounded,
                aberta: _escolhendoDia,
                aoTocar: () => setState(() => _escolhendoDia = !_escolhendoDia),
              )
            else
              Text(
                'Em $nome há ${formatarDinheiro(tem)}',
                style: letra(context, 13, suave: true),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: _escolhendoDia
                  ? EscolhaDeDia(
                      atual: _dia,
                      aoEscolher: (d) => setState(() {
                        _dia = d;
                        _escolhendoDia = false;
                      }),
                    )
                  : Teclado(
                      aoDigitar: digitar,
                      aoVoltar: voltar,
                      aoLimpar: () => voltar(tudo: true),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: BotaoPrincipal(
                _todoMes ? 'Retirar todo mês' : 'Retirar',
                rotulo: 'Salvar',
                aoTocar: _salvar,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Quanto o negócio aguenta pagar todo mês, e por quê. Fecha devolvendo o
// valor, para a folha de retirada abrir preenchida.
class FolhaSalario extends StatelessWidget {
  final Carteira carteira;
  const FolhaSalario(this.carteira, {super.key});

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final hoje = DateTime.now();
    final s = salarioProprio(carteira.todas, hoje);
    final tem = carteira.panorama(hoje, Lado.trabalho).saldoHoje;
    final nome = carteira.nomeDoTrabalho;
    Widget texto(String t) => Text(
      t,
      style: letra(context, 15, peso: 500, suave: true).copyWith(height: 1.45),
    );
    Widget linha(String nome, String valor, {Color? cor}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Expanded(child: Text(nome, style: letra(context, 15))),
          const SizedBox(width: 12),
          Text(valor, style: letra(context, 15, peso: 700, cor: cor)),
        ],
      ),
    );

    return Folha(
      child: Column(
        children: [
          const TopoDaFolha(centro: TituloDaFolha('Salário próprio')),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: s == null || s.sugerido == 0
                ? texto(
                    s == null
                        ? 'O ganho muda a cada mês, mas o seu salário pode ser sempre o mesmo. Com três meses completos de entradas e gastos em $nome, eu digo quanto dá para retirar sem apertar.'
                        : 'Nos últimos ${s.meses} meses, $nome deixou em média ${formatarDinheiro(s.media)} por mês. Ainda não dá para prometer um salário fixo.',
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Dá para retirar todo mês',
                        textAlign: TextAlign.center,
                        style: letra(context, 14, suave: true),
                      ),
                      Text(
                        formatarDinheiro(s.sugerido),
                        textAlign: TextAlign.center,
                        style: letra(context, 38, peso: 800),
                      ),
                      const SizedBox(height: 14),
                      linha(
                        'Sobrou por mês, em média',
                        formatarDinheiro(s.media),
                      ),
                      linha(
                        'Mês mais fraco: ${nomeDoMes(s.mesPior)}',
                        formatarDinheiro(s.pior),
                      ),
                      if (s.colchao > 0)
                        linha(
                          'Deixe guardado em $nome',
                          formatarDinheiro(s.colchao),
                        ),
                      linha(
                        'Hoje há em $nome',
                        formatarDinheiro(tem),
                        cor: tem < s.colchao ? cores.gasto : cores.entrada,
                      ),
                      const SizedBox(height: 8),
                      texto(
                        s.colchao == 0
                            ? 'É a média dos últimos ${s.meses} meses com 10% de folga. Nenhum deles teria faltado.'
                            : tem < s.colchao
                            ? 'É a média dos últimos ${s.meses} meses com 10% de folga. Os meses fracos pedem uma reserva, e ainda faltam ${formatarDinheiro(s.colchao - tem)} para ela. Comece com menos.'
                            : 'É a média dos últimos ${s.meses} meses com 10% de folga. A reserva que já existe cobre os meses fracos.',
                      ),
                    ],
                  ),
          ),
          if (s != null && s.sugerido > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
              child: BotaoPrincipal(
                'Receber todo mês',
                aoTocar: () => Navigator.pop<int>(context, s.sugerido),
              ),
            ),
        ],
      ),
    );
  }
}

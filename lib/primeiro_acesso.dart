// =====================================================================
// primeiro_acesso.dart: na primeira vez, uma pergunta por tela. Tudo pode
// ficar para depois, e cada resposta usa a mesma folha que o app já tem.
// =====================================================================

import 'package:material_ui/material_ui.dart';
import 'bancos.dart';
import 'carteira.dart';
import 'cenas.dart';
import 'componentes.dart';
import 'conta.dart';
import 'folha_cartao.dart';
import 'folha_conta.dart';
import 'folha_fixa.dart';
import 'folha_simulador.dart' show FolhaGasto, FolhaSaldo;
import 'tema.dart';
import 'transacao.dart';

enum _Etapa {
  ola,
  nome,
  negocio,
  cartoes,
  importar,
  saldo,
  salario,
  gasto,
  conta,
  fim,
}

class PrimeiroAcesso extends StatefulWidget {
  final Carteira carteira;
  final Conta conta;
  final Future<void> Function() aoImportar;
  final ValueChanged<bool> aoTerminar; // quer ver o tutorial?
  const PrimeiroAcesso({
    super.key,
    required this.carteira,
    required this.conta,
    required this.aoImportar,
    required this.aoTerminar,
  });

  @override
  State<PrimeiroAcesso> createState() => _PrimeiroAcessoState();
}

class _PrimeiroAcessoState extends State<PrimeiroAcesso> {
  // Fechou o app no meio? Volta na mesma pergunta, com o que já respondeu.
  late final _nome = TextEditingController(text: _carteira.nomeDaPessoa);
  late final _negocio = TextEditingController(text: _carteira.nomeDoTrabalho);
  late bool _separa = _carteira.temTrabalho;
  bool _voltando = false;
  late int _n = _carteira.etapa.clamp(0, _etapas.length - 1);

  Carteira get _carteira => widget.carteira;
  late final _etapas = [
    for (final e in _Etapa.values)
      if (e != _Etapa.conta || widget.conta.disponivel) e,
  ];
  _Etapa get _etapa => _etapas[_n];

  @override
  void dispose() {
    _nome.dispose();
    _negocio.dispose();
    super.dispose();
  }

  void _andar(int passo) {
    FocusScope.of(context).unfocus();
    setState(() {
      _voltando = passo < 0;
      _n = (_n + passo).clamp(0, _etapas.length - 1);
    });
    _carteira.lembrarInicio(_n, _nome.text.trim());
  }

  void _seguir() {
    if (_etapa == _Etapa.negocio) {
      final nome = _negocio.text.trim();
      if (_separa && nome.isNotEmpty) {
        _carteira.separarTrabalho(nome);
      } else if (_carteira.temTrabalho && _carteira.podeJuntar) {
        _carteira.juntarTrabalho();
      }
    }
    _andar(1);
  }

  Future<void> _entrar({bool jaTenho = false}) async {
    await subirPorCima<void>(
      context,
      FolhaConta(widget.conta, nome: _nome.text.trim(), jaTenho: jaTenho),
    );
    // Entrou na conta de sempre: os dados dela já vêm de lá.
    if (mounted && jaTenho && widget.conta.conectada) widget.aoTerminar(false);
  }

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    return ColoredBox(
      color: cores.fundo,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -1.3),
            radius: 1.1,
            colors: [cores.brilho, cores.brilho.withValues(alpha: 0)],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: ListenableBuilder(
                listenable: Listenable.merge([_carteira, widget.conta]),
                builder: (context, _) => Column(
                  children: [
                    _topo(cores),
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: duracao(context, 280),
                        reverseDuration: duracao(context, 120),
                        switchInCurve: curvaSaida,
                        transitionBuilder: (filho, a) => FadeTransition(
                          opacity: a,
                          child: SlideTransition(
                            position: a.drive(
                              Tween(
                                begin: Offset(_voltando ? -0.06 : 0.06, 0),
                                end: Offset.zero,
                              ),
                            ),
                            child: filho,
                          ),
                        ),
                        child: KeyedSubtree(
                          key: ValueKey(_etapa),
                          child: _tela(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _topo(Cores cores) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
    child: SizedBox(
      height: 44,
      child: _n == 0
          ? null
          : Row(
              children: [
                BotaoRedondo(
                  Icons.arrow_back_rounded,
                  'Voltar',
                  () => _andar(-1),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Semantics(
                    label: 'Etapa $_n de ${_etapas.length - 1}',
                    child: Center(
                      child: Progresso(
                        _n / (_etapas.length - 1),
                        cores.entrada,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 60),
              ],
            ),
    ),
  );

  // Toda etapa tem a mesma ordem: a cena, a pergunta, uma frase, a resposta.
  Widget _molde({
    required Widget cena,
    required String titulo,
    required String texto,
    Widget? resposta,
    required List<Widget> botoes,
  }) => Column(
    children: [
      Expanded(
        child: LayoutBuilder(
          builder: (context, c) => Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
              child: Column(
                children: [
                  // A cena cede lugar à resposta e ao teclado.
                  AnimatedContainer(
                    duration: duracao(context, 320),
                    curve: curvaFolha,
                    height: (c.maxHeight * (resposta == null ? 0.42 : 0.28))
                        .clamp(96.0, 270.0),
                    child: cena,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    titulo,
                    textAlign: TextAlign.center,
                    style: letra(context, 28, peso: 800).copyWith(height: 1.2),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    texto,
                    textAlign: TextAlign.center,
                    style: letra(
                      context,
                      16,
                      peso: 500,
                      cor: Cores.de(context).tinta.withValues(alpha: 0.75),
                    ).copyWith(height: 1.45),
                  ),
                  if (resposta != null) ...[
                    const SizedBox(height: 24),
                    resposta,
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(spacing: 8, children: botoes),
      ),
    ],
  );

  // Respondeu? "Continuar" vira o botão principal. Não? Dá para deixar.
  List<Widget> _responder(String acao, VoidCallback fazer, bool feito) => feito
      ? [
          BotaoPrincipal('Continuar', aoTocar: _seguir),
          BotaoPrincipal(acao, discreto: true, aoTocar: fazer),
        ]
      : [
          BotaoPrincipal(acao, aoTocar: fazer),
          BotaoPrincipal('Agora não', discreto: true, aoTocar: _seguir),
        ];

  Widget _feito(String texto) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Icon(
        Icons.check_circle_rounded,
        size: 20,
        color: Cores.de(context).entrada,
      ),
      const SizedBox(width: 8),
      Flexible(child: Text(texto, style: letra(context, 15, peso: 700))),
    ],
  );

  Widget _tela() {
    final nome = _nome.text.trim();
    switch (_etapa) {
      case _Etapa.ola:
        return _molde(
          cena: cenaDeOla(),
          titulo: 'Todo o seu dinheiro num lugar só',
          texto:
              'Cartões e contas de qualquer banco. E, todo dia, quanto dá para gastar sem aperto.',
          botoes: [
            BotaoPrincipal('Começar', aoTocar: _seguir),
            if (widget.conta.disponivel)
              BotaoPrincipal(
                'Já tenho conta',
                discreto: true,
                aoTocar: () => _entrar(jaTenho: true),
              ),
          ],
        );
      case _Etapa.nome:
        return _molde(
          cena: ValueListenableBuilder(
            valueListenable: _nome,
            builder: (_, v, _) => cenaDoNome(v.text.trim()),
          ),
          titulo: 'Como podemos te chamar?',
          texto: 'Pode ser só o primeiro nome.',
          resposta: TextField(
            controller: _nome,
            maxLength: 40,
            textAlign: TextAlign.center,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.givenName],
            onSubmitted: (_) => _seguir(),
            style: letra(context, 18, peso: 700),
            decoration: decorarCampo(Cores.de(context), 'Seu nome'),
          ),
          botoes: [BotaoPrincipal('Continuar', aoTocar: _seguir)],
        );
      case _Etapa.negocio:
        return _molde(
          cena: cenaDoNegocio(_separa),
          titulo:
              '${nome.isEmpty ? 'Você' : '$nome, você'} também cuida do dinheiro de um negócio?',
          texto: 'O Fold separa o seu dinheiro do dinheiro do trabalho.',
          resposta: Column(
            children: [
              Alternador(
                opcoes: const ['Só o meu', 'O meu e o do negócio'],
                atual: _separa ? 1 : 0,
                aoMudar: (i) => setState(() => _separa = i == 1),
              ),
              if (_separa) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _negocio,
                  maxLength: 14, // cabe no seletor do Início
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  style: letra(context, 15),
                  decoration: decorarCampo(
                    Cores.de(context),
                    'Nome, como Consultório ou Loja',
                  ),
                ),
              ],
            ],
          ),
          botoes: [BotaoPrincipal('Continuar', aoTocar: _seguir)],
        );
      case _Etapa.cartoes:
        final cartoes = _carteira.cartoes;
        return _molde(
          cena: cenaDosCartoes(cartoes),
          titulo: 'Quais cartões você usa?',
          texto:
              'Só o banco e os dias da fatura. Nunca pedimos número nem senha.',
          resposta: cartoes.isEmpty
              ? null
              : Cartao(
                  recuo: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Column(
                    children: [
                      for (final c in cartoes)
                        LinhaDeItem(
                          icone: MiniCartao(c),
                          titulo: c.nome,
                          detalhe:
                              'Fecha dia ${c.fechamento} · vence dia ${c.vencimento}',
                          valor: '',
                          aoTocar: () => subirPorCima<void>(
                            context,
                            FolhaCartao(_carteira, editar: c),
                          ),
                        ),
                    ],
                  ),
                ),
          botoes: _responder(
            cartoes.isEmpty ? 'Adicionar cartão' : 'Adicionar outro cartão',
            () => subirPorCima<void>(context, FolhaCartao(_carteira)),
            cartoes.isNotEmpty,
          ),
        );
      case _Etapa.importar:
        final n = _carteira.todas.length;
        return _molde(
          cena: cenaDeImportar(),
          titulo: 'Quer trazer o que já tem?',
          texto:
              'A fatura ou o extrato do banco (OFX ou CSV), ou a sua planilha. É opcional.',
          resposta: n == 0
              ? null
              : _feito(
                  n == 1 ? '1 lançamento no Fold' : '$n lançamentos no Fold',
                ),
          botoes: _responder(
            n == 0 ? 'Escolher arquivo' : 'Trazer outro arquivo',
            widget.aoImportar,
            n > 0,
          ),
        );
      case _Etapa.saldo:
        final informou = _carteira.saldosInformados.contains(Lado.pessoal);
        return _molde(
          cena: cenaDoSaldo(),
          titulo: 'Quanto você tem hoje?',
          texto:
              'Some as suas contas${_carteira.temTrabalho ? ' pessoais' : ''}. Daí sai quanto dá para gastar por dia.',
          resposta: informou
              ? _feito(
                  formatarDinheiro(
                    _carteira
                        .panorama(
                          relogio(),
                          _carteira.temTrabalho ? Lado.pessoal : Lado.tudo,
                        )
                        .saldoHoje,
                  ),
                )
              : null,
          botoes: _responder(
            informou ? 'Corrigir o valor' : 'Informar o saldo',
            () => subirPorCima<void>(context, FolhaSaldo(_carteira)),
            informou,
          ),
        );
      case _Etapa.salario:
        final entradas = _carteira.todasFixas
            .where((f) => f.ehEntrada)
            .toList();
        return _molde(
          cena: cenaDaRenda(entradas.lastOrNull?.dia ?? 5),
          titulo: 'Quanto entra por mês?',
          texto:
              'O valor e o dia em que cai. Se varia, ponha o que costuma vir.',
          resposta: entradas.isEmpty
              ? null
              : Column(
                  spacing: 8,
                  children: [
                    for (final f in entradas)
                      _feito(
                        '${f.descricao}: ${formatarDinheiro(f.centavos)}, dia ${f.dia}',
                      ),
                  ],
                ),
          botoes: _responder(
            entradas.isEmpty ? 'Informar a renda' : 'Adicionar outra renda',
            () => subirPorCima<void>(
              context,
              FolhaFixa(_carteira, salario: true),
            ),
            entradas.isNotEmpty,
          ),
        );
      case _Etapa.gasto:
        final gasto = _carteira.gastoPorMes;
        return _molde(
          cena: cenaDoGasto(gasto != null),
          titulo: 'Quanto você gasta por mês, mais ou menos?',
          texto: 'Mercado, transporte, lazer. Sem contar as contas fixas.',
          resposta: gasto == null
              ? null
              : _feito('${formatarDinheiro(gasto)} por mês'),
          botoes: _responder(
            gasto == null ? 'Informar o gasto' : 'Corrigir o valor',
            () => subirPorCima<void>(context, FolhaGasto(_carteira)),
            gasto != null,
          ),
        );
      case _Etapa.conta:
        final conectada = widget.conta.conectada;
        return _molde(
          cena: cenaDaConta(),
          titulo: 'Usar em outros aparelhos?',
          texto:
              'Com uma conta, tudo aparece igual no celular e no computador.',
          resposta: conectada ? _feito('Conta ${widget.conta.email}') : null,
          botoes: conectada
              ? [BotaoPrincipal('Continuar', aoTocar: _seguir)]
              : _responder('Criar conta', _entrar, false),
        );
      case _Etapa.fim:
        return _molde(
          cena: cenaDoFim(),
          titulo: nome.isEmpty ? 'Tudo pronto' : 'Tudo pronto, $nome',
          texto: 'Em um minuto você anota um gasto de exemplo e já sabe usar.',
          botoes: [
            BotaoPrincipal(
              'Mostrar como usar',
              aoTocar: () => widget.aoTerminar(true),
            ),
            BotaoPrincipal(
              'Ir direto para o app',
              discreto: true,
              aoTocar: () => widget.aoTerminar(false),
            ),
          ],
        );
    }
  }
}

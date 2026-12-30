// =====================================================================
// folha_fixa.dart: cadastrar o que se repete todo mês.
// =====================================================================

import 'package:material_ui/material_ui.dart';
import 'carteira.dart';
import 'componentes.dart';
import 'folha_categoria.dart';
import 'folha_trabalho.dart' show PilulaDoLado;
import 'planejamento.dart';
import 'teclado.dart';
import 'transacao.dart';
import 'tema.dart';

enum _Painel { teclado, dia, pagamento, duracao }

class FolhaFixa extends StatefulWidget {
  final Carteira carteira;
  final Fixa? editar;
  final bool salario; // no primeiro acesso, já vem como a renda do mês
  const FolhaFixa(
    this.carteira, {
    super.key,
    this.editar,
    this.salario = false,
  });

  @override
  State<FolhaFixa> createState() => _FolhaFixaState();
}

class _FolhaFixaState extends State<FolhaFixa> with DigitaValor, PedeNome {
  final _hoje = relogio();
  late bool _ehEntrada = widget.editar?.ehEntrada ?? widget.salario;
  late String _categoria =
      widget.editar?.categoria ?? (widget.salario ? 'Salário' : 'Moradia');
  late int _dia = widget.editar?.dia ?? _hoje.day;
  late DateTime _inicio = widget.editar?.inicio ?? mesDe(_hoje);
  late String? _cartao = widget.editar?.cartao;
  late bool _escolheuCartao = widget.editar != null;
  bool _faltaCartao = false;
  late bool _automatica = widget.editar?.automatica ?? false;
  late int? _meses = switch (widget.editar?.fim) {
    null => null,
    final fim => (fim.year - _inicio.year) * 12 + fim.month - _inicio.month + 1,
  };
  late bool _trabalho =
      widget.editar?.trabalho ?? widget.carteira.lado == Lado.trabalho;
  _Painel _painel = _Painel.teclado;
  // Duração e "marcar sozinha" ficam guardadas até alguém pedir, ou já à vista
  // quando esta conta usa algo diferente do comum.
  late bool _mais = widget.editar?.fim != null || _automatica;

  @override
  void initState() {
    super.initState();
    centavos = widget.editar?.centavos ?? 0;
    nome.text = widget.editar?.descricao ?? (widget.salario ? 'Salário' : '');
  }

  void _alternar(_Painel painel) {
    focoDoNome.unfocus();
    setState(() => _painel = _painel == painel ? _Painel.teclado : painel);
  }

  void _salvar() {
    if (centavos == 0) return recusar();
    if (!conferirNome()) return;
    if (!_ehEntrada && !_escolheuCartao) {
      return setState(() {
        _faltaCartao = true;
        _painel = _Painel.pagamento;
      });
    }
    // O dia já passou: o deste mês está no saldo que a pessoa informou.
    if (widget.salario && _dia <= _hoje.day) {
      _inicio = somarMeses(mesDe(_hoje), 1);
    }
    widget.carteira.guardarFixa(
      Fixa(
        codigo: widget.editar?.codigo,
        descricao: nome.text.trim(),
        categoria: _categoria,
        centavos: centavos,
        dia: _dia,
        ehEntrada: _ehEntrada,
        inicio: _inicio,
        fim: _meses == null ? null : somarMeses(_inicio, _meses! - 1),
        // No cartão não há o que confirmar: a cobrança vem sozinha.
        automatica: _automatica || _cartao != null,
        cartao: _cartao,
        trabalho: _trabalho,
        pulados: widget.editar?.pulados ?? const {},
      ),
    );
    Navigator.pop(context);
  }

  Future<void> _novaCategoria() async {
    final nova = await subirPorCima<String>(
      context,
      FolhaCategoria(widget.carteira, ehEntrada: _ehEntrada),
    );
    if (mounted) setState(() => _categoria = nova ?? _categoria);
  }

  @override
  Widget build(BuildContext context) {
    final opcoes = widget.carteira.categorias(entrada: _ehEntrada);
    if (!opcoes.contains(_categoria)) opcoes.insert(0, _categoria);
    final cartoes = widget.carteira.cartoes;
    final cartao = cartoes.where((c) => c.codigo == _cartao).firstOrNull;

    return Focus(
      autofocus: true,
      onKeyEvent: tecla,
      child: Folha(
        rodape: BotaoPrincipal(
          widget.salario
              ? 'Salvar renda'
              : widget.editar == null
              ? 'Salvar conta fixa'
              : 'Salvar daqui para a frente',
          rotulo: 'Salvar',
          aoTocar: _salvar,
        ),
        child: Column(
          children: [
            TopoDaFolha(
              centro: widget.salario
                  ? const TituloDaFolha('Quanto entra por mês')
                  : SizedBox(
                      width: 208,
                      child: Alternador(
                        opcoes: const ['Gasto', 'Entrada'],
                        atual: _ehEntrada ? 1 : 0,
                        aoMudar: (i) => setState(() {
                          _ehEntrada = i == 1;
                          _categoria = _ehEntrada ? 'Salário' : 'Moradia';
                          if (_ehEntrada) _cartao = null;
                          _painel = _Painel.teclado;
                        }),
                      ),
                    ),
              acao: widget.editar == null
                  ? null
                  : BotaoRedondo(Icons.delete_rounded, 'Apagar conta fixa', () {
                      widget.carteira.apagarFixa(widget.editar!);
                      Navigator.pop(context);
                    }, cor: Cores.de(context).gasto),
            ),
            const SizedBox(height: 20),
            ValorGrande(
              centavos: centavos,
              erros: erros,
              ehEntrada: _ehEntrada,
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: campoDoNome(
                _ehEntrada ? 'Nome, como Salário' : 'Nome, como Aluguel',
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 0, // a pílula já traz a folga do toque
                alignment: WrapAlignment.center,
                children: [
                  Pilula(
                    widget.salario ? 'Cai todo dia $_dia' : 'Todo dia $_dia',
                    icone: Icons.event_repeat_rounded,
                    aberta: _painel == _Painel.dia,
                    aoTocar: () => _alternar(_Painel.dia),
                  ),
                  // Começar no mês que vem muda este mês: isso não se esconde.
                  if (widget.editar == null &&
                      !widget.salario &&
                      (_mais || _inicio != mesDe(_hoje)))
                    Pilula(
                      'Começa em ${nomeDoMes(_inicio)}',
                      aoTocar: () => setState(
                        () => _inicio = _inicio == mesDe(_hoje)
                            ? somarMeses(_inicio, 1)
                            : mesDe(_hoje),
                      ),
                    ),
                  if (_mais)
                    Pilula(
                      _meses == null
                          ? 'Sem data para acabar'
                          : 'Até ${mesCurto(somarMeses(_inicio, _meses! - 1))} ${somarMeses(_inicio, _meses! - 1).year}',
                      aberta: _painel == _Painel.duracao,
                      aoTocar: () => _alternar(_Painel.duracao),
                    ),
                  if (!_ehEntrada)
                    Pilula(
                      _escolheuCartao
                          ? cartao?.nome ?? semCartaoCurto
                          : 'Cartão',
                      rotulo: _escolheuCartao
                          ? 'Pagamento: ${cartao?.nome ?? pagoNaHora}'
                          : 'Cartão',
                      icone: _escolheuCartao && cartao == null
                          ? Icons.payments_rounded
                          : Icons.credit_card_rounded,
                      aberta: _painel == _Painel.pagamento,
                      aoTocar: () => _alternar(_Painel.pagamento),
                    ),
                  if (_mais && _cartao == null)
                    Pilula(
                      switch ((_automatica, _ehEntrada)) {
                        (true, true) => 'Marcar como recebida sozinha',
                        (true, false) => 'Marcar como paga sozinha',
                        (false, true) => 'Eu marco quando receber',
                        (false, false) => 'Eu marco quando pagar',
                      },
                      icone: _automatica
                          ? Icons.bolt_rounded
                          : Icons.touch_app_rounded,
                      aoTocar: () => setState(() => _automatica = !_automatica),
                    ),
                  if (widget.carteira.temTrabalho && !widget.salario)
                    PilulaDoLado(
                      widget.carteira,
                      trabalho: _trabalho,
                      aoMudar: (v) => setState(() => _trabalho = v),
                    ),
                  if (!_mais && !widget.salario)
                    Pilula(
                      'Mais',
                      rotulo: 'Mais opções',
                      icone: Icons.more_horiz_rounded,
                      aoTocar: () => setState(() => _mais = true),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (!widget.salario)
              ChipsDeCategoria(
                key: ValueKey(_ehEntrada),
                opcoes: opcoes,
                atual: _categoria,
                aoMudar: (c) => setState(() => _categoria = c),
                aoCriar: _novaCategoria,
              ),
            painel(switch (_painel) {
              _Painel.teclado => teclado,
              _Painel.dia => EscolhaDeDia(
                atual: _dia,
                aoEscolher: (dia) => setState(() {
                  _dia = dia;
                  // Já passou este mês: o normal é começar no próximo.
                  if (widget.editar == null) {
                    _inicio = somarMeses(mesDe(_hoje), dia < _hoje.day ? 1 : 0);
                  }
                  _painel = _Painel.teclado;
                }),
              ),
              _Painel.duracao => Grade<int?>(
                opcoes: [
                  (null, 'Sem fim'),
                  for (final n in [2, 3, 4, 6, 8, 10, 12, 18, 24, 36, 48])
                    (n, '$n meses'),
                ],
                colunas: 3,
                atual: _meses,
                aoEscolher: (n) => setState(() {
                  _meses = n;
                  _painel = _Painel.teclado;
                }),
              ),
              _Painel.pagamento => EscolhaDePagamento(
                cartoes: cartoes,
                atual: _cartao,
                escolheu: _escolheuCartao,
                falta: _faltaCartao,
                aoEscolher: (c) => setState(() {
                  _cartao = c;
                  _escolheuCartao = true;
                  _faltaCartao = false;
                  _painel = _Painel.teclado;
                }),
              ),
            }),
          ],
        ),
      ),
    );
  }
}

class EscolhaDeDia extends StatelessWidget {
  final int atual;
  final ValueChanged<int> aoEscolher;
  const EscolhaDeDia({
    super.key,
    required this.atual,
    required this.aoEscolher,
  });

  @override
  Widget build(BuildContext context) => Grade<int>(
    opcoes: [for (var d = 1; d <= 31; d++) (d, '$d')],
    colunas: 7,
    altura: 44,
    atual: atual,
    aoEscolher: aoEscolher,
  );
}

class EscolhaDePagamento extends StatelessWidget {
  final List<CartaoDeCredito> cartoes;
  final String? atual;
  final ValueChanged<String?> aoEscolher;
  final String semCartao;
  final bool escolheu; // false: nada marcado ainda
  final bool falta; // tentou salvar sem escolher
  final bool estorno; // entrada em cartão é dinheiro de volta na fatura
  const EscolhaDePagamento({
    super.key,
    this.semCartao = pagoNaHora,
    this.escolheu = true,
    this.falta = false,
    this.estorno = false,
    required this.cartoes,
    required this.atual,
    required this.aoEscolher,
  });

  @override
  Widget build(BuildContext context) => Column(
    spacing: 8,
    children: [
      if (falta)
        Semantics(
          liveRegion: true,
          child: Text(
            'Escolha uma opção para salvar',
            style: letra(context, 14, cor: Cores.de(context).gasto),
          ),
        ),
      Grade<String?>(
        opcoes: [(null, semCartao)],
        colunas: 1,
        atual: escolheu ? atual : '',
        aoEscolher: aoEscolher,
      ),
      if (cartoes.isEmpty)
        Text(
          'Pagou no crédito? Cadastre o cartão na aba Cartões e ele aparece aqui.',
          textAlign: TextAlign.center,
          style: letra(context, 14, suave: true).copyWith(height: 1.45),
        )
      else
        Grade<String?>(
          opcoes: [
            for (final c in cartoes)
              (c.codigo, estorno ? 'Estorno no ${c.nome}' : c.nome),
          ],
          colunas: 2,
          atual: atual ?? '',
          aoEscolher: aoEscolher,
        ),
    ],
  );
}

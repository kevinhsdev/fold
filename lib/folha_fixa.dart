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
  const FolhaFixa(this.carteira, {super.key, this.editar});

  @override
  State<FolhaFixa> createState() => _FolhaFixaState();
}

class _FolhaFixaState extends State<FolhaFixa> with DigitaValor, PedeNome {
  final _hoje = DateTime.now();
  late bool _ehEntrada = widget.editar?.ehEntrada ?? false;
  late String _categoria = widget.editar?.categoria ?? 'Moradia';
  late int _dia = widget.editar?.dia ?? _hoje.day;
  late DateTime _inicio = widget.editar?.inicio ?? mesDe(_hoje);
  late String? _cartao = widget.editar?.cartao;
  late bool _automatica = widget.editar?.automatica ?? false;
  late int? _meses = switch (widget.editar?.fim) {
    null => null,
    final fim => (fim.year - _inicio.year) * 12 + fim.month - _inicio.month + 1,
  };
  late bool _trabalho =
      widget.editar?.trabalho ?? widget.carteira.lado == Lado.trabalho;
  _Painel _painel = _Painel.teclado;

  @override
  void initState() {
    super.initState();
    centavos = widget.editar?.centavos ?? 0;
    nome.text = widget.editar?.descricao ?? '';
  }

  void _alternar(_Painel painel) {
    focoDoNome.unfocus();
    setState(() => _painel = _painel == painel ? _Painel.teclado : painel);
  }

  void _salvar() {
    if (centavos == 0) return recusar();
    if (!conferirNome()) return;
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
        child: Column(
          children: [
            TopoDaFolha(
              centro: SizedBox(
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
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  Pilula(
                    'Todo dia $_dia',
                    icone: Icons.event_repeat_rounded,
                    aberta: _painel == _Painel.dia,
                    aoTocar: () => _alternar(_Painel.dia),
                  ),
                  if (widget.editar == null)
                    Pilula(
                      'Começa em ${nomeDoMes(_inicio)}',
                      aoTocar: () => setState(
                        () => _inicio = _inicio == mesDe(_hoje)
                            ? somarMeses(_inicio, 1)
                            : mesDe(_hoje),
                      ),
                    ),
                  Pilula(
                    _meses == null
                        ? 'Sem data para acabar'
                        : 'Até ${mesCurto(somarMeses(_inicio, _meses! - 1))} ${somarMeses(_inicio, _meses! - 1).year}',
                    aberta: _painel == _Painel.duracao,
                    aoTocar: () => _alternar(_Painel.duracao),
                  ),
                  if (!_ehEntrada && cartoes.isNotEmpty)
                    Pilula(
                      cartao == null ? 'Sai da conta' : cartao.nome,
                      rotulo: 'Pagamento: ${cartao?.nome ?? 'conta'}',
                      icone: cartao == null
                          ? Icons.account_balance_rounded
                          : Icons.credit_card_rounded,
                      aberta: _painel == _Painel.pagamento,
                      aoTocar: () => _alternar(_Painel.pagamento),
                    ),
                  if (_cartao == null)
                    Pilula(
                      _automatica ? 'Entra sozinha no dia' : 'Eu confirmo',
                      icone: _automatica
                          ? Icons.bolt_rounded
                          : Icons.touch_app_rounded,
                      aoTocar: () => setState(() => _automatica = !_automatica),
                    ),
                  if (widget.carteira.temTrabalho)
                    PilulaDoLado(
                      widget.carteira,
                      trabalho: _trabalho,
                      aoMudar: (v) => setState(() => _trabalho = v),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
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
                aoEscolher: (c) => setState(() {
                  _cartao = c;
                  _painel = _Painel.teclado;
                }),
              ),
            }),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: BotaoPrincipal(
                widget.editar == null
                    ? 'Salvar conta fixa'
                    : 'Salvar daqui para a frente',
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
    altura: 40,
    atual: atual,
    aoEscolher: aoEscolher,
  );
}

class EscolhaDePagamento extends StatelessWidget {
  final List<CartaoDeCredito> cartoes;
  final String? atual;
  final ValueChanged<String?> aoEscolher;
  const EscolhaDePagamento({
    super.key,
    required this.cartoes,
    required this.atual,
    required this.aoEscolher,
  });

  @override
  Widget build(BuildContext context) => Grade<String?>(
    opcoes: [(null, 'Da conta'), for (final c in cartoes) (c.codigo, c.nome)],
    colunas: 2,
    atual: atual,
    aoEscolher: aoEscolher,
  );
}

// =====================================================================
// folha_cartao.dart: cadastrar um cartão e abrir a fatura dele.
// =====================================================================

import 'package:material_ui/material_ui.dart';
import 'bancos.dart';
import 'carteira.dart';
import 'componentes.dart';
import 'folha_fixa.dart' show EscolhaDeDia;
import 'planejamento.dart';
import 'teclado.dart';
import 'tema.dart';
import 'transacao.dart';

enum _Painel { banco, teclado, bandeira, fechamento, vencimento }

class FolhaCartao extends StatefulWidget {
  final Carteira carteira;
  final CartaoDeCredito? editar;
  const FolhaCartao(this.carteira, {super.key, this.editar});

  @override
  State<FolhaCartao> createState() => _FolhaCartaoState();
}

class _FolhaCartaoState extends State<FolhaCartao> with DigitaValor, PedeNome {
  late int _cor =
      widget.editar?.cor ??
      widget.carteira.cartoes.length % coresDosCartoes.length;
  late int _fechamento = widget.editar?.fechamento ?? 3;
  late int _vencimento = widget.editar?.vencimento ?? 10;
  late String? _banco = widget.editar?.banco;
  late String? _bandeira = widget.editar?.bandeira;
  // Cartão novo começa pelo banco: ele já traz a cor, a marca e o nome.
  late _Painel _painel = widget.editar == null
      ? _Painel.banco
      : _Painel.teclado;
  bool _confirmar = false; // tocou uma vez em apagar

  @override
  void initState() {
    super.initState();
    centavos = widget.editar?.limite ?? 0;
    nome.text = widget.editar?.nome ?? '';
  }

  void _alternar(_Painel painel) {
    focoDoNome.unfocus();
    setState(() => _painel = _painel == painel ? _Painel.teclado : painel);
  }

  void _escolherBanco(String? chave) => setState(() {
    // Só troca o nome que a pessoa não escreveu.
    if (nome.text.isEmpty || nome.text == bancos[_banco]?.nome) {
      nome.text = bancos[chave]?.nome ?? '';
    }
    _banco = chave;
    _bandeira ??= bancos[chave]?.bandeira;
    _painel = _Painel.teclado;
  });

  CartaoDeCredito get _cartao => CartaoDeCredito(
    codigo: widget.editar?.codigo,
    nome: nome.text.trim(),
    banco: _banco,
    bandeira: _bandeira,
    cor: _cor,
    fechamento: _fechamento,
    vencimento: _vencimento,
    limite: centavos == 0 ? null : centavos,
    pagas: widget.editar?.pagas ?? const {},
  );

  void _salvar() {
    if (!conferirNome()) return;
    widget.carteira.guardarCartao(_cartao);
    Navigator.pop(context);
  }

  void _apagar() {
    if (!_confirmar) return setState(() => _confirmar = true);
    widget.carteira.apagarCartao(widget.editar!);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    return Focus(
      autofocus: true,
      onKeyEvent: tecla,
      child: Folha(
        child: Column(
          children: [
            TopoDaFolha(
              centro: TituloDaFolha(
                widget.editar == null ? 'Novo cartão' : 'Editar cartão',
              ),
              acao: widget.editar == null
                  ? null
                  : BotaoRedondo(
                      Icons.delete_rounded,
                      'Apagar cartão',
                      _apagar,
                      cor: cores.gasto,
                    ),
            ),
            if (_confirmar)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
                child: Text(
                  'Toque na lixeira de novo para apagar. As compras dele continuam no app, como se tivessem saído da conta.',
                  textAlign: TextAlign.center,
                  style: letra(
                    context,
                    13,
                    cor: cores.gasto,
                  ).copyWith(height: 1.45),
                ),
              ),
            const SizedBox(height: 14),
            if (_painel == _Painel.banco)
              _EscolhaDeBanco(atual: _banco, aoEscolher: _escolherBanco)
            else ...[
              ListenableBuilder(
                listenable: nome,
                builder: (context, _) => SizedBox(
                  height: 128,
                  child: FittedBox(
                    child: CartaoVisual(_cartao, hoje: DateTime.now()),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text('Limite (opcional)', style: letra(context, 13, suave: true)),
              ValorGrande(centavos: centavos, erros: erros),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: campoDoNome('Nome do cartão', maximo: 40),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  Pilula(
                    bancos[_banco]?.nome ?? 'Escolher banco',
                    rotulo: 'Banco: ${bancos[_banco]?.nome ?? 'nenhum'}',
                    aoTocar: () => _alternar(_Painel.banco),
                  ),
                  Pilula(
                    bandeiras[_bandeira] ?? 'Bandeira',
                    rotulo: 'Bandeira: ${bandeiras[_bandeira] ?? 'nenhuma'}',
                    aberta: _painel == _Painel.bandeira,
                    aoTocar: () => _alternar(_Painel.bandeira),
                  ),
                  Pilula(
                    'Fecha dia $_fechamento',
                    aberta: _painel == _Painel.fechamento,
                    aoTocar: () => _alternar(_Painel.fechamento),
                  ),
                  Pilula(
                    'Vence dia $_vencimento',
                    aberta: _painel == _Painel.vencimento,
                    aoTocar: () => _alternar(_Painel.vencimento),
                  ),
                ],
              ),
              if (_banco == null) ...[
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final (i, (claro, escuro)) in coresDosCartoes.indexed)
                      Toque(
                        aoTocar: () => setState(() => _cor = i),
                        rotulo: 'Cor ${i + 1}',
                        marcado: i == _cor,
                        raio: 22,
                        escala: 0.88,
                        child: SizedBox.square(
                          dimension: 44,
                          child: Center(
                            child: Container(
                              width: 34,
                              height: 34,
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  width: 2,
                                  color: i == _cor
                                      ? cores.tinta
                                      : cores.tinta.withValues(alpha: 0),
                                ),
                              ),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LinearGradient(
                                    colors: [claro, escuro],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              painel(switch (_painel) {
                _Painel.banco || _Painel.teclado => teclado,
                _Painel.bandeira => Grade(
                  opcoes: [for (final b in bandeiras.entries) (b.key, b.value)],
                  atual: _bandeira,
                  colunas: 3,
                  aoEscolher: (b) => setState(() {
                    _bandeira = b;
                    _painel = _Painel.teclado;
                  }),
                ),
                _Painel.fechamento => EscolhaDeDia(
                  atual: _fechamento,
                  aoEscolher: (d) => setState(() {
                    _fechamento = d;
                    _painel = _Painel.teclado;
                  }),
                ),
                _Painel.vencimento => EscolhaDeDia(
                  atual: _vencimento,
                  aoEscolher: (d) => setState(() {
                    _vencimento = d;
                    _painel = _Painel.teclado;
                  }),
                ),
              }),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: BotaoPrincipal(
                  'Salvar cartão',
                  rotulo: 'Salvar',
                  aoTocar: _salvar,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _EscolhaDeBanco extends StatelessWidget {
  final String? atual;
  final ValueChanged<String?> aoEscolher;
  const _EscolhaDeBanco({required this.atual, required this.aoEscolher});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, espaco) {
      final colunas = espaco.maxWidth < 360 ? 3 : 4;
      final largura = (espaco.maxWidth - 24) / colunas;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Wrap(
          runSpacing: 6,
          children: [
            for (final chave in [...bancos.keys, null])
              SizedBox(
                width: largura,
                child: Toque(
                  aoTocar: () => aoEscolher(chave),
                  rotulo: bancos[chave]?.nome ?? 'Outro cartão',
                  marcado: chave == atual,
                  raio: 14,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      children: [
                        MiniCartao(
                          CartaoDeCredito(
                            nome: '',
                            banco: chave,
                            fechamento: 1,
                            vencimento: 1,
                          ),
                          largura: 68,
                        ),
                        const SizedBox(height: 6),
                        FittedBox(
                          child: Text(
                            bancos[chave]?.nome ?? 'Outro',
                            style: letra(context, 13, peso: 700),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

// A fatura, mês a mês. Fecha devolvendo o que fazer em seguida, se for abrir
// outra folha: uma por vez na tela.
class FolhaFatura extends StatefulWidget {
  final Carteira carteira;
  final CartaoDeCredito cartao;
  final DateTime mes;
  final ValueChanged<Transacao> aoEditar;
  final ValueChanged<CartaoDeCredito> aoEditarCartao;
  const FolhaFatura(
    this.carteira, {
    super.key,
    required this.cartao,
    required this.mes,
    required this.aoEditar,
    required this.aoEditarCartao,
  });

  @override
  State<FolhaFatura> createState() => _FolhaFaturaState();
}

class _FolhaFaturaState extends State<FolhaFatura> {
  final _hoje = DateTime.now();
  late DateTime _mes = widget.mes;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.carteira,
    builder: (context, _) {
      final cartao = widget.carteira.cartoes.firstWhere(
        (c) => c.codigo == widget.cartao.codigo,
        orElse: () => widget.cartao,
      );
      // A fatura inteira, dos dois lados: é ela que o banco cobra.
      final panorama = widget.carteira.tudo(_hoje);
      final fatura = panorama.fatura(cartao, _mes);
      final itens = fatura.itens..sort((a, b) => b.data.compareTo(a.data));
      final lancados = {for (final t in widget.carteira.todas) t.codigo};

      Widget seta(int passo, IconData icone, String rotulo) => BotaoRedondo(
        icone,
        rotulo,
        () => setState(() => _mes = somarMeses(_mes, passo)),
      );

      return Folha(
        child: Column(
          children: [
            TopoDaFolha(
              centro: TituloDaFolha(cartao.nome),
              acao: BotaoRedondo(
                Icons.tune_rounded,
                'Editar cartão',
                () => Navigator.pop<VoidCallback>(
                  context,
                  () => widget.aoEditarCartao(cartao),
                ),
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: CartaoVisual.altura(context),
              child: CartaoVisual(
                cartao,
                fatura: fatura,
                usado: panorama.usado(cartao),
                hoje: _hoje,
              ),
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  seta(-1, Icons.chevron_left_rounded, 'Fatura anterior'),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        fatura.fechada(_hoje)
                            ? 'Fechou em ${fatura.fechamento.day} de ${mesCurto(fatura.fechamento)}'
                            : 'Fecha em ${fatura.fechamento.day} de ${mesCurto(fatura.fechamento)}. Compras a partir daí vão para a próxima.',
                        textAlign: TextAlign.center,
                        style: letra(context, 13, suave: true),
                      ),
                    ),
                  ),
                  seta(1, Icons.chevron_right_rounded, 'Próxima fatura'),
                ],
              ),
            ),
            if (somar(itens.where((t) => t.trabalho), entrada: false)
                case final doTrabalho when doTrabalho > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '${formatarDinheiro(doTrabalho)} são de ${widget.carteira.nomeDoTrabalho}',
                  style: letra(context, 14, peso: 700),
                ),
              ),
            const SizedBox(height: 8),
            if (itens.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Text(
                  'Nenhuma compra nesta fatura.',
                  style: letra(context, 15, suave: true),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(
                children: [
                  for (final t in itens)
                    LinhaDeItem(
                      icone: IconeCategoria(t.categoria, tamanho: 40),
                      titulo: t.descricao,
                      detalhe: [
                        if (lancados.contains(t.codigo))
                          formatarDia(t.data, _hoje)
                        else
                          'previsto para ${t.data.day}/${t.data.month}',
                        if (t.parcela case final p?)
                          '${p.numero} de ${p.total}',
                        ?t.devedor,
                      ].join(' · '),
                      valor:
                          '${t.ehEntrada ? '+ ' : ''}${formatarDinheiro(t.centavos)}',
                      aoTocar: lancados.contains(t.codigo)
                          ? () => Navigator.pop<VoidCallback>(
                              context,
                              () => widget.aoEditar(t),
                            )
                          : null,
                    ),
                ],
              ),
            ),
            if (fatura.total > 0 && fatura.fechada(_hoje)) ...[
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: BotaoPrincipal(
                  fatura.paga
                      ? 'Desfazer pagamento'
                      : 'Paguei ${formatarDinheiro(fatura.total)}',
                  discreto: fatura.paga,
                  aoTocar: () =>
                      widget.carteira.marcarFatura(fatura, paga: !fatura.paga),
                ),
              ),
            ],
          ],
        ),
      );
    },
  );
}

// O que uma pessoa ainda precisa devolver.
class FolhaDivida extends StatelessWidget {
  final Carteira carteira;
  final String nome;
  final DateTime ate;
  const FolhaDivida(
    this.carteira, {
    super.key,
    required this.nome,
    required this.ate,
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: carteira,
    builder: (context, _) {
      final hoje = DateTime.now();
      final itens =
          dividas(
            carteira.lista,
            ate,
          ).where((d) => d.nome == nome).firstOrNull?.itens ??
          const <Transacao>[];
      final total = somar(itens, entrada: false);
      void receber(Iterable<Transacao> quais) =>
          carteira.guardarTodos([for (final t in quais) reembolsar(t, hoje)]);
      return Folha(
        child: Column(
          children: [
            TopoDaFolha(centro: TituloDaFolha(nome)),
            const SizedBox(height: 16),
            Text(
              itens.isEmpty ? 'Não deve mais nada' : 'Falta devolver',
              style: letra(context, 14, suave: true),
            ),
            NumeroRolante(
              formatarDinheiro(total),
              estilo: letra(context, 34, peso: 800),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.only(left: 12, right: 8),
              child: Column(
                children: [
                  for (final t in itens)
                    LinhaDeItem(
                      key: ValueKey(t.codigo),
                      icone: IconeCategoria(t.categoria, tamanho: 40),
                      titulo: t.descricao,
                      detalhe: [
                        formatarDia(t.data, hoje),
                        if (t.parcela case final p?)
                          '${p.numero} de ${p.total}',
                      ].join(' · '),
                      valor: formatarDinheiro(t.centavos),
                      noFim: BotaoFeito(
                        feito: false,
                        rotulo: 'Recebi ${t.descricao}',
                        aoTocar: () => receber([t]),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: itens.isEmpty
                  ? BotaoPrincipal(
                      'Fechar',
                      discreto: true,
                      aoTocar: () => Navigator.pop(context),
                    )
                  : BotaoPrincipal(
                      'Recebi tudo',
                      aoTocar: () => receber(itens),
                    ),
            ),
          ],
        ),
      );
    },
  );
}

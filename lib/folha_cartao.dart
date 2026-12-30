// =====================================================================
// folha_cartao.dart: cadastrar um cartão e receber de quem me deve.
// =====================================================================

import 'package:material_ui/material_ui.dart';
import 'bancos.dart';
import 'carteira.dart';
import 'componentes.dart';
import 'folha_cobrar.dart';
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
  // Cartão novo não tem dia inventado: data errada põe a compra na fatura
  // errada, sem ninguém perceber.
  late int? _fechamento = widget.editar?.fechamento;
  late int? _vencimento = widget.editar?.vencimento;
  late bool _escolheuFechamento = widget.editar != null;
  bool _faltaDia = false;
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
    _painel = _vencimento == null ? _Painel.vencimento : _Painel.teclado;
  });

  // Que dia vence diz quando fecha, até a pessoa corrigir.
  void _escolherVencimento(int dia) => setState(() {
    _vencimento = dia;
    if (!_escolheuFechamento) _fechamento = fechamentoSugerido(dia);
    _faltaDia = false;
    _painel = _Painel.teclado;
  });

  CartaoDeCredito get _cartao {
    final (fechamento, vencimento) = (_fechamento ?? 0, _vencimento ?? 0);
    final antes = widget.editar?.comDias(
      fechamento: fechamento,
      vencimento: vencimento,
    );
    return CartaoDeCredito(
      codigo: antes?.codigo,
      nome: nome.text.trim(),
      banco: _banco,
      bandeira: _bandeira,
      cor: _cor,
      fechamento: fechamento,
      vencimento: vencimento,
      limite: centavos == 0 ? null : centavos,
      pagas: antes?.pagas ?? const {},
      antigos: antes?.antigos ?? const [],
    );
  }

  void _salvar() {
    if (_vencimento == null || _fechamento == null) {
      focoDoNome.unfocus();
      return setState(() {
        _faltaDia = true;
        _painel = _Painel.vencimento;
      });
    }
    if (!conferirNome()) return;
    widget.carteira.guardarCartao(_cartao);
    Navigator.pop(context);
  }

  void _apagar() {
    if (!_confirmar) return setState(() => _confirmar = true);
    widget.carteira.apagarCartao(widget.editar!);
    Navigator.pop(context);
  }

  String? get _explicarDias {
    if (_vencimento == null) {
      return _faltaDia
          ? 'Escolha o dia em que a fatura vence para salvar'
          : 'Escolha o dia em que a fatura vence. Está na fatura e no app do banco.';
    }
    if (_escolheuFechamento) return null;
    return _banco == 'nubank'
        ? 'No Nubank, a fatura fecha 7 dias antes de vencer.'
        : 'Sugeri fechar 7 dias antes de vencer. Confira no app do banco: é esse dia que decide em qual fatura a compra cai.';
  }

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    return Focus(
      autofocus: true,
      onKeyEvent: tecla,
      child: Folha(
        rodape: _painel == _Painel.banco
            ? null
            : BotaoPrincipal(
                'Salvar cartão',
                rotulo: 'Salvar',
                aoTocar: _salvar,
              ),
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
                  'Toque na lixeira de novo para apagar. As compras dele continuam no app, como pagas em dinheiro, Pix ou débito.',
                  textAlign: TextAlign.center,
                  style: letra(
                    context,
                    13,
                    cor: cores.gasto,
                  ).copyWith(height: 1.45),
                ),
              ),
            const SizedBox(height: 14),
            if (_painel == _Painel.banco) ...[
              _EscolhaDeBanco(atual: _banco, aoEscolher: _escolherBanco),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: AvisoDasMarcas(),
              ),
            ] else ...[
              ListenableBuilder(
                listenable: nome,
                builder: (context, _) => SizedBox(
                  height: 128,
                  child: FittedBox(
                    child: CartaoVisual(_cartao, hoje: relogio()),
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
                runSpacing: 0, // a pílula já traz a folga do toque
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
                    _vencimento == null
                        ? 'Que dia vence?'
                        : 'Vence dia $_vencimento',
                    aberta: _painel == _Painel.vencimento,
                    aoTocar: () => _alternar(_Painel.vencimento),
                  ),
                  if (_fechamento != null)
                    Pilula(
                      'Fecha dia $_fechamento',
                      aberta: _painel == _Painel.fechamento,
                      aoTocar: () => _alternar(_Painel.fechamento),
                    ),
                ],
              ),
              if (_explicarDias case final texto?)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      texto,
                      textAlign: TextAlign.center,
                      style: letra(
                        context,
                        13,
                        suave: !_faltaDia,
                        cor: _faltaDia ? cores.gasto : null,
                      ).copyWith(height: 1.45),
                    ),
                  ),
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
                  atual: _fechamento ?? 0,
                  aoEscolher: (d) => setState(() {
                    _fechamento = d;
                    _escolheuFechamento = true;
                    _painel = _Painel.teclado;
                  }),
                ),
                _Painel.vencimento => EscolhaDeDia(
                  atual: _vencimento ?? 0,
                  aoEscolher: _escolherVencimento,
                ),
              }),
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
      final hoje = relogio();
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
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 8,
                      children: [
                        BotaoPrincipal(
                          'Recebi tudo',
                          aoTocar: () => receber(itens),
                        ),
                        BotaoPrincipal(
                          'Cobrar',
                          discreto: true,
                          aoTocar: () => subirPorCima<void>(
                            context,
                            FolhaCobrar(nome, itens),
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      );
    },
  );
}

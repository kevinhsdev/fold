// =====================================================================
// folha_importar.dart: escolher o extrato ou a planilha, conferir linha por linha e só
// então lançar. O arquivo é lido no aparelho e não vai para lugar nenhum.
// =====================================================================

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'carteira.dart';
import 'componentes.dart';
import 'bancos.dart' show MiniCartao;
import 'esqueleto.dart';
import 'extrato.dart';
import 'folha_fixa.dart' show EscolhaDePagamento;
import 'folha_trabalho.dart' show PilulaDoLado;
import 'plano.dart';
import 'planilha.dart';
import 'teclado.dart';
import 'tema.dart';
import 'transacao.dart';

typedef Importacao = ({List<Transacao> transacoes, String? cartao});
typedef EscolherArquivo = Future<List<int>?> Function();

Future<List<int>?> escolherExtrato() async {
  final arquivo = await openFile(
    // O Android não conhece o tipo .ofx e esconderia o arquivo.
    acceptedTypeGroups:
        defaultTargetPlatform == TargetPlatform.android && !kIsWeb
        ? const []
        : const [
            XTypeGroup(
              label: 'Extrato ou planilha',
              extensions: ['ofx', 'csv', 'xlsx', 'json'],
              uniformTypeIdentifiers: ['public.data'],
            ),
          ],
  );
  return arquivo?.readAsBytes();
}

class FolhaImportar extends StatefulWidget {
  final Carteira carteira;
  final EscolherArquivo escolher;
  final VoidCallback? aoUsarAvisos; // só onde o app lê notificações
  const FolhaImportar(
    this.carteira, {
    super.key,
    this.escolher = escolherExtrato,
    this.aoUsarAvisos,
  });

  @override
  State<FolhaImportar> createState() => _FolhaImportarState();
}

class _FolhaImportarState extends State<FolhaImportar> {
  final _hoje = DateTime.now();
  Plano? _plano; // a planilha com o ano inteiro e os cartões
  List<Aba>? _abas; // a planilha tem várias: qual delas?
  List<ItemParaImportar>? _itens;
  bool _ehCartao = false;
  int _repetidos = 0;
  String? _cartao, _erro;
  bool _escolhendoCartao = false;
  bool _lendo = false;
  ItemParaImportar? _aberto; // mostrando as categorias dele

  Future<void> _escolher({bool planilha = false}) async {
    final List<int>? bytes;
    try {
      bytes = await widget.escolher();
    } catch (_) {
      if (mounted) setState(() => _erro = 'Não consegui abrir esse arquivo.');
      return;
    }
    if (bytes == null || !mounted) return;
    // Mostra que está lendo antes de começar: planilha grande demora.
    setState(() => _lendo = true);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    if (!mounted) return;
    _lendo = false;
    if (lerPlano(bytes, _hoje) case final plano?) {
      return setState(() {
        _plano = plano;
        _erro = null;
      });
    }
    // Tocou no botão errado? Tenta do outro jeito antes de desistir.
    final doBanco = planilha ? null : lerExtrato(bytes);
    var abas = doBanco != null
        ? [(nome: '', extrato: doBanco)]
        : lerPlanilha(bytes, _hoje);
    if (abas.isEmpty) {
      if (lerExtrato(bytes) case final e?) abas = [(nome: '', extrato: e)];
    }
    if (abas.length == 1) return _usar(abas.single.extrato);
    setState(() {
      _abas = abas.isEmpty ? null : abas;
      _erro = abas.isNotEmpty
          ? null
          : planilha
          ? 'Não achei gastos nessa planilha. Ela precisa ter colunas de data e valor, ou um mês em cada coluna, e estar em .xlsx ou .csv.'
          : 'Não encontrei lançamentos nesse arquivo. Baixe o extrato em OFX ou CSV no app do seu banco.';
    });
  }

  void _usar(Extrato extrato) {
    setState(() {
      _erro = null;
      _itens = conferir(extrato, widget.carteira.tudo(_hoje));
      for (final i in _itens!) {
        i.trabalho =
            adivinharTrabalho(
              i.linha.descricao,
              widget.carteira.todas,
              ehEntrada: i.linha.ehEntrada,
            ) ??
            widget.carteira.lado == Lado.trabalho;
      }
      // A categoria que a pessoa já usava na planilha vale mais que o palpite.
      for (final i in _itens!) {
        final daPlanilha = simplificar(i.linha.categoria);
        i.categoria = widget.carteira
            .categorias(entrada: i.linha.ehEntrada)
            .firstWhere(
              (c) => simplificar(c) == daPlanilha,
              orElse: () => i.categoria,
            );
      }
      _repetidos = extrato.linhas.length - _itens!.length;
      _ehCartao = extrato.ehCartao;
      final cartoes = widget.carteira.cartoes;
      if (_ehCartao && cartoes.length == 1) _cartao = cartoes.single.codigo;
      _escolhendoCartao = _ehCartao && cartoes.length > 1;
    });
  }

  @override
  Widget build(BuildContext context) => Folha(
    child: Column(
      children: [
        const TopoDaFolha(centro: TituloDaFolha('Importar')),
        const SizedBox(height: 20),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _lendo
              ? const Esqueleto(child: EsqueletoDeLinhas(6))
              : _plano != null
              ? _resumoDoPlano(_plano!)
              : _itens != null
              ? _conferencia(_itens!)
              : _abas != null
              ? _escolherAba(_abas!)
              : _convite(),
        ),
      ],
    ),
  );

  // O ano inteiro tem linhas demais para conferir uma a uma. O que dá para
  // comparar com a planilha é o total de cada mês.
  Widget _resumoDoPlano(Plano plano) {
    final cores = Cores.de(context);
    final cartoes = plano.cartoes.length;
    Widget linha(String mes, String entra, String sai, {bool topo = false}) {
      Widget celula(String texto, TextAlign lado, Color? cor) => Expanded(
        child: Text(
          texto,
          textAlign: lado,
          maxLines: 1,
          style: letra(
            context,
            topo ? 12 : 14,
            peso: topo ? 600 : 700,
            suave: topo,
            cor: topo ? null : cor,
          ),
        ),
      );
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            celula(mes, TextAlign.left, null),
            celula(entra, TextAlign.right, cores.entrada),
            celula(sai, TextAlign.right, null),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Confira com a sua planilha',
          textAlign: TextAlign.center,
          style: letra(context, 18, peso: 800),
        ),
        const SizedBox(height: 4),
        Text(
          'Os totais de cada mês têm que bater. Se você já trouxe esta planilha antes, o que veio dela será trocado, sem somar duas vezes.',
          textAlign: TextAlign.center,
          style: letra(context, 13, suave: true).copyWith(height: 1.45),
        ),
        const SizedBox(height: 12),
        linha('Mês', 'Entra', 'Sai', topo: true),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.3,
          ),
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final mes in plano.meses)
                linha(
                  '${mesCurto(mes)} ${mes.year}',
                  formatarDinheiro(plano.total(mes).entra),
                  formatarDinheiro(plano.total(mes).sai),
                ),
            ],
          ),
        ),
        if (cartoes > 0) ...[
          const SizedBox(height: 16),
          Text(
            cartoes == 1 ? '1 cartão' : '$cartoes cartões',
            textAlign: TextAlign.center,
            style: letra(context, 14, peso: 700),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              for (final c in plano.cartoes)
                SizedBox(
                  width: 74,
                  child: Column(
                    spacing: 4,
                    children: [
                      MiniCartao(c, largura: 56),
                      Text(
                        c.nome,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: letra(context, 12, suave: true),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 18),
        BotaoPrincipal(
          'Trazer tudo',
          aoTocar: () => Navigator.pop<Object>(context, plano),
        ),
      ],
    );
  }

  Widget _escolherAba(List<Aba> abas) => Column(
    children: [
      Text(
        'Qual parte você quer trazer?',
        style: letra(context, 18, peso: 800),
      ),
      const SizedBox(height: 4),
      Text(
        'Uma de cada vez, para não somar duas vezes o mesmo gasto.',
        textAlign: TextAlign.center,
        style: letra(context, 13, suave: true),
      ),
      const SizedBox(height: 12),
      for (final a in abas)
        LinhaDeItem(
          icone: Icon(
            Icons.table_chart_rounded,
            color: Cores.de(context).entrada,
          ),
          titulo: a.nome,
          detalhe: a.extrato.linhas.length == 1
              ? '1 lançamento'
              : '${a.extrato.linhas.length} lançamentos',
          valor: '',
          aoTocar: () => _usar(a.extrato),
        ),
    ],
  );

  Widget _convite() {
    final cores = Cores.de(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: cores.entrada.withValues(alpha: 0.16),
            ),
            child: Icon(
              Icons.upload_file_rounded,
              size: 32,
              color: cores.entrada,
            ),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'Traga o que você já tem',
          textAlign: TextAlign.center,
          style: letra(context, 20, peso: 800),
        ),
        const SizedBox(height: 8),
        Text(
          'Do banco, o extrato ou a fatura em OFX ou CSV. Da sua planilha, em Excel ou CSV: com data e valor, ou com um mês em cada coluna.\n\nO arquivo é lido aqui no aparelho e não é enviado para ninguém. Você confere tudo antes de salvar.',
          textAlign: TextAlign.center,
          style: letra(
            context,
            14,
            peso: 500,
            suave: true,
          ).copyWith(height: 1.45),
        ),
        Semantics(
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Text(
              _erro ?? '',
              textAlign: TextAlign.center,
              style: letra(
                context,
                13,
                cor: cores.gasto,
              ).copyWith(height: 1.45),
            ),
          ),
        ),
        BotaoPrincipal('Extrato do banco', aoTocar: _escolher),
        const SizedBox(height: 8),
        BotaoPrincipal(
          'Minha planilha',
          discreto: true,
          aoTocar: () => _escolher(planilha: true),
        ),
        if (widget.aoUsarAvisos case final usar?) ...[
          const SizedBox(height: 8),
          BotaoPrincipal(
            'Usar as notificações do banco',
            discreto: true,
            aoTocar: () {
              Navigator.pop(context);
              usar();
            },
          ),
        ],
      ],
    );
  }

  Widget _conferencia(List<ItemParaImportar> itens) {
    final cores = Cores.de(context);
    final marcados = itens.where((i) => i.marcado).toList();
    final cartoes = widget.carteira.cartoes;
    final cartao = cartoes.where((c) => c.codigo == _cartao).firstOrNull;
    if (itens.isEmpty) {
      return Column(
        children: [
          Text(
            'Tudo desse arquivo já estava aqui.',
            style: letra(context, 16, peso: 700),
          ),
          const SizedBox(height: 20),
          BotaoPrincipal(
            'Fechar',
            discreto: true,
            aoTocar: () => Navigator.pop(context),
          ),
        ],
      );
    }
    final entrou = marcados
        .where((i) => i.linha.ehEntrada)
        .fold(0, (s, i) => s + i.linha.centavos);
    final saiu = marcados
        .where((i) => !i.linha.ehEntrada)
        .fold(0, (s, i) => s + i.linha.centavos);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          [
            '${itens.length} ${itens.length == 1 ? 'lançamento novo' : 'lançamentos novos'}',
            if (_repetidos > 0) '$_repetidos já estavam aqui',
          ].join(' · '),
          textAlign: TextAlign.center,
          style: letra(context, 16, peso: 700),
        ),
        const SizedBox(height: 4),
        Text(
          'Entrou ${formatarDinheiro(entrou)} · saiu ${formatarDinheiro(saiu)}',
          textAlign: TextAlign.center,
          style: letra(context, 13, suave: true),
        ),
        if (cartoes.isNotEmpty) ...[
          const SizedBox(height: 12),
          Center(
            child: Pilula(
              cartao == null
                  ? 'É o extrato do banco'
                  : 'É a fatura do ${cartao.nome}',
              rotulo:
                  'O que é este arquivo: ${cartao == null ? 'extrato do banco' : 'fatura do ${cartao.nome}'}',
              icone: cartao == null
                  ? Icons.account_balance_rounded
                  : Icons.credit_card_rounded,
              aberta: _escolhendoCartao,
              aoTocar: () =>
                  setState(() => _escolhendoCartao = !_escolhendoCartao),
            ),
          ),
          if (_escolhendoCartao) ...[
            const SizedBox(height: 12),
            EscolhaDePagamento(
              cartoes: cartoes,
              atual: _cartao,
              semCartao: 'Extrato do banco',
              aoEscolher: (c) => setState(() {
                _cartao = c;
                _escolhendoCartao = false;
              }),
            ),
          ],
        ],
        if (widget.carteira.temTrabalho) ...[
          const SizedBox(height: 8),
          Center(
            child: PilulaDoLado(
              widget.carteira,
              // Marca todos de uma vez; tocar num item muda só ele.
              trabalho: itens.every((i) => i.trabalho),
              prefixo: 'Tudo: ',
              aoMudar: (v) => setState(() {
                for (final i in itens) {
                  i.trabalho = v;
                }
              }),
            ),
          ),
        ],
        const SizedBox(height: 8),
        // Extrato de um ano tem centenas de linhas: só as visíveis existem.
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.46,
          ),
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: itens.length,
            itemBuilder: (context, i) => _item(itens[i], cores),
          ),
        ),
        const SizedBox(height: 12),
        BotaoPrincipal(
          marcados.isEmpty
              ? 'Nenhum marcado'
              : 'Importar ${marcados.length} ${marcados.length == 1 ? 'lançamento' : 'lançamentos'}',
          rotulo: 'Importar',
          discreto: marcados.isEmpty,
          aoTocar: () {
            if (marcados.isEmpty) return;
            Navigator.pop<Importacao>(context, (
              transacoes: [for (final i in marcados) i.paraTransacao(_cartao)],
              cartao: _cartao,
            ));
          },
        ),
      ],
    );
  }

  Widget _item(ItemParaImportar i, Cores cores) {
    final l = i.linha;
    final aviso = switch (i.motivo) {
      Motivo.parecido => 'Parece já lançado',
      Motivo.faturaDoCartao => 'Pagamento de fatura',
      Motivo.novo => i.fixa == null ? null : 'Dá baixa em ${i.fixa!.descricao}',
    };
    return Column(
      children: [
        LinhaDeItem(
          icone: IconeCategoria(i.categoria, tamanho: 40),
          titulo: l.descricao,
          detalhe: [
            '${l.data.day} de ${mesCurto(l.data)}',
            aviso ?? i.categoria,
            if (i.trabalho) widget.carteira.nomeDoTrabalho,
          ].join(' · '),
          corDoDetalhe: i.motivo == Motivo.novo && i.fixa != null
              ? cores.entrada
              : null,
          valor: '${l.ehEntrada ? '+ ' : ''}${formatarDinheiro(l.centavos)}',
          corDoValor: l.ehEntrada ? cores.entrada : null,
          aoTocar: () => setState(() => _aberto = _aberto == i ? null : i),
          noFim: BotaoFeito(
            feito: i.marcado,
            rotulo:
                '${i.marcado ? 'Deixar de fora' : 'Incluir'} ${l.descricao}',
            aoTocar: () => setState(() => i.marcado = !i.marcado),
          ),
        ),
        if (_aberto == i && widget.carteira.temTrabalho)
          PilulaDoLado(
            widget.carteira,
            trabalho: i.trabalho,
            aoMudar: (v) => setState(() => i.trabalho = v),
          ),
        if (_aberto == i)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: ChipsDeCategoria(
              opcoes: widget.carteira.categorias(entrada: l.ehEntrada),
              atual: i.categoria,
              aoMudar: (c) => setState(() {
                // Muda junto os outros com o mesmo nome.
                for (final outro in _itens!) {
                  if (outro.linha.descricao == l.descricao &&
                      outro.linha.ehEntrada == l.ehEntrada) {
                    outro.categoria = c;
                  }
                }
                _aberto = null;
              }),
            ),
          ),
      ],
    );
  }
}

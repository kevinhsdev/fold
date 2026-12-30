// =====================================================================
// folha_importar.dart: escolher o extrato ou a planilha, conferir linha por linha e só
// então lançar. O arquivo é lido no aparelho e não vai para lugar nenhum.
// =====================================================================

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'carteira.dart';
import 'componentes.dart';
import 'copia.dart';
import 'bancos.dart' show MiniCartao;
import 'esqueleto.dart';
import 'extrato.dart';
import 'folha_fixa.dart' show EscolhaDePagamento;
import 'folha_trabalho.dart' show PilulaDoLado;
import 'organizar.dart';
import 'planejamento.dart' show Fixa;
import 'plano.dart';
import 'planilha.dart';
import 'teclado.dart';
import 'tema.dart';
import 'transacao.dart';

// O que já aconteceu, e o que fica em Contas para marcar depois.
typedef Importacao = ({
  List<Transacao> transacoes,
  List<Fixa> contas,
  String? cartao,
});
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
  final void Function(Copia? copia)? aoVerCopia; // a cópia de segurança
  const FolhaImportar(
    this.carteira, {
    super.key,
    this.escolher = escolherExtrato,
    this.aoUsarAvisos,
    this.aoVerCopia,
  });

  @override
  State<FolhaImportar> createState() => _FolhaImportarState();
}

class _FolhaImportarState extends State<FolhaImportar> {
  final _hoje = relogio();
  Plano? _plano; // a planilha com o ano inteiro e os cartões
  List<Aba>? _abas; // a planilha tem várias: qual delas?
  List<ItemParaImportar>? _itens;
  late Extrato _lido; // como o arquivo foi entendido, antes de perguntar
  // Um arquivo sem sinal não diz de que lado é o dinheiro: a pessoa diz.
  bool? _saiu;
  bool _faltaSaiu = false;
  // Fatura com mais de um cartão: qual deles? Também é obrigatório.
  bool _escolheuCartao = false, _faltaCartao = false;
  int _repetidos = 0;
  String? _cartao, _erro;
  bool _escolhendoCartao = false;
  bool _lendo = false;
  ItemParaImportar? _aberto; // mostrando as opções dele
  ContaLida? _contaAberta;

  Future<void> _escolher() async {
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
    // Escolheu a cópia de segurança por aqui: abre na tela dela.
    if (lerCopia(bytes) case (
      :final copia,
      :final erro,
    ) when copia != null || erro != null) {
      if (copia == null) return setState(() => _erro = erro);
      Navigator.pop(context);
      return widget.aoVerCopia?.call(copia);
    }
    if (lerPlano(bytes, _hoje) case final plano?) return _usarPlano(plano);
    // O app percebe sozinho se é do banco ou uma planilha: quem anota à mão
    // dá uma categoria a cada gasto, e a leitura do banco a jogaria fora.
    final doBanco = lerExtrato(bytes);
    final daPlanilha = doBanco != null && doBanco.ehCartao
        ? const <Aba>[]
        : lerPlanilha(bytes, _hoje);
    final anotada = daPlanilha.any(
      (a) => a.extrato.linhas.any((l) => l.categoria.isNotEmpty),
    );
    final abas = doBanco != null && !anotada
        ? [(nome: '', extrato: doBanco)]
        : daPlanilha;
    _bytes = bytes;
    if (abas.length == 1) return _usarAba(abas.single);
    setState(() {
      _abas = abas.isEmpty ? null : abas;
      _erro = abas.isNotEmpty
          ? null
          : String.fromCharCodes(_bytes.take(4)) == '%PDF'
          ? 'Isso é um PDF, e dele eu não consigo ler os valores. No app do banco, baixe o extrato ou a fatura em OFX ou CSV.'
          : 'Não achei lançamentos nesse arquivo. Do banco, baixe em OFX ou CSV. A planilha precisa de colunas de data e valor, ou de um mês em cada coluna.';
    });
  }

  late List<int> _bytes;

  // Um mês em cada coluna: cada linha é uma conta, e não um gasto solto.
  void _usarAba(Aba aba) {
    final plano = aba.extrato.planilha
        ? lerPlano(_bytes, _hoje, aba: aba.nome)
        : null;
    plano == null ? _usar(aba.extrato) : _usarPlano(plano);
  }

  void _usarPlano(Plano plano) {
    widget.carteira.prepararPlano(plano, _hoje);
    for (final c in plano.contas) {
      if (widget.carteira.temFixaDe(
        c.meses.values.first.com({'codigo': c.codigo}),
      )) {
        continue; // já veio antes, com o que ela escolheu
      }
      c.trabalho =
          adivinharTrabalho(
            c.nome,
            widget.carteira.todas,
            ehEntrada: c.ehEntrada,
          ) ??
          widget.carteira.lado == Lado.trabalho;
    }
    setState(() {
      _plano = plano;
      _erro = null;
    });
  }

  void _usar(Extrato extrato) {
    final cartoes = widget.carteira.cartoes;
    setState(() {
      _erro = null;
      _lido = extrato;
      if (extrato.ehCartao && cartoes.length == 1) {
        _cartao = cartoes.single.codigo;
      }
      _escolheuCartao = !extrato.ehCartao || cartoes.length < 2;
      _escolhendoCartao = !_escolheuCartao;
      _conferir();
    });
  }

  void _conferir() {
    final extrato = _lido.como(
      // Na fatura, o que mais tem é compra. Se veio como entrada, o arquivo
      // escreve a compra sem o sinal de menos.
      trocar: _cartao != null ? _lido.maisEntradas : _saiu ?? false,
      ehCartao: _lido.ehCartao || _cartao != null,
    );
    final antes = {
      for (final i in _itens ?? const <ItemParaImportar>[]) i.linha.codigo: i,
    };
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
    marcarTodoMes(_itens!, widget.carteira.tudo(_hoje));
    // Trocar a resposta não desfaz o que ela já marcou.
    for (final i in _itens!) {
      final era = antes[i.linha.codigo];
      if (era == null || era.motivo != i.motivo) continue;
      if (i.faltaConta && !era.faltaConta) i.escolherConta(era.conta);
      i.marcado = era.marcado;
      i.trabalho = era.trabalho;
      if (!extrato.ehCartao) i.pendente = era.pendente;
      if (era.linha.ehEntrada == i.linha.ehEntrada) i.todoMes = era.todoMes;
      if (era.linha.ehEntrada == i.linha.ehEntrada) {
        i.categoria = era.categoria;
      }
    }
    _repetidos = extrato.linhas.length - _itens!.length;
  }

  // Sem dizer se o dinheiro entrou ou saiu, ou de qual cartão é, não importa.
  bool get _perguntarSaiu => _lido.duvida && _cartao == null;

  void _importar(List<ItemParaImportar> marcados) {
    if (marcados.isEmpty) return;
    if (!_escolheuCartao || _perguntarSaiu && _saiu == null) {
      return setState(() {
        _faltaCartao = !_escolheuCartao;
        _escolhendoCartao = _escolhendoCartao || !_escolheuCartao;
        _faltaSaiu = true;
      });
    }
    Navigator.pop<Importacao>(context, (
      transacoes: [
        for (final i in marcados)
          if (!i.pendente) i.paraTransacao(_cartao),
      ],
      contas: contasDosItens(marcados, _hoje, _cartao),
      cartao: _cartao,
    ));
  }

  // "MERCADO X, R$ 120,50: esse dinheiro saiu ou entrou?"
  Widget _saiuOuEntrou(Cores cores) {
    final l = _lido.linhas.firstWhere((l) => l.ehEntrada);
    return Column(
      spacing: 8,
      children: [
        const SizedBox(height: 8),
        Text(
          'Este arquivo não diz se o dinheiro saiu ou entrou. Por exemplo: ${l.descricao}, ${formatarDinheiro(l.centavos)}.',
          textAlign: TextAlign.center,
          style: letra(context, 14, peso: 700).copyWith(height: 1.45),
        ),
        if (_faltaSaiu && _saiu == null)
          Semantics(
            liveRegion: true,
            child: Text(
              'Escolha uma opção para importar',
              style: letra(context, 14, cor: cores.gasto),
            ),
          ),
        Grade<bool?>(
          opcoes: const [(true, 'Saiu, é gasto'), (false, 'Entrou')],
          colunas: 2,
          atual: _saiu,
          aoEscolher: (v) => setState(() {
            _saiu = v;
            _conferir();
          }),
        ),
      ],
    );
  }

  Widget _linhasNaoLidas(Cores cores) {
    final n = _lido.naoLidas.length;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        '${n == 1 ? '1 linha não foi lida' : '$n linhas não foram lidas'} e vai ficar de fora: "${_lido.naoLidas.take(2).join('", "')}"${n > 2 ? '...' : ''}. Lance à mão se precisar.'
            .replaceFirst('lidas e vai', 'lidas e vão'),
        textAlign: TextAlign.center,
        maxLines: 5,
        overflow: TextOverflow.ellipsis,
        style: letra(context, 13, cor: cores.gasto).copyWith(height: 1.45),
      ),
    );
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
        ..._contasDoPlano(plano, cores),
        const SizedBox(height: 18),
        BotaoPrincipal(
          'Trazer tudo',
          aoTocar: () => Navigator.pop<Object>(context, plano),
        ),
      ],
    );
  }

  // O que cada linha da planilha vira. O círculo é o mesmo da aba Contas: cheio
  // quer dizer que a deste mês já foi paga.
  List<Widget> _contasDoPlano(Plano plano, Cores cores) {
    final atual = mesDe(_hoje);
    final contas = [
      for (final c in plano.contas)
        if (c.abertos.isNotEmpty) c,
    ];
    if (contas.isEmpty) return const [];
    bool venceu(ContaLida c) =>
        c.abertaEm(atual) && !diaNoMes(atual, c.dia).isAfter(_hoje);
    final vencidas = contas.where(venceu).toList();
    return [
      const SizedBox(height: 20),
      Text(
        'Isto vai para Contas',
        textAlign: TextAlign.center,
        style: letra(context, 16, peso: 800),
      ),
      const SizedBox(height: 4),
      Text(
        contas.any((c) => c.abertaEm(atual))
            ? 'Fica a pagar ou a receber até você marcar. Marque aqui o que já foi pago em ${nomeDoMes(atual)}.'
            : 'Fica a pagar ou a receber até você marcar.',
        textAlign: TextAlign.center,
        style: letra(context, 13, suave: true).copyWith(height: 1.45),
      ),
      if (vencidas.length > 1)
        Center(
          child: Pilula(
            'Marcar o que já venceu',
            icone: Icons.done_all_rounded,
            aberta: vencidas.every((c) => c.pago),
            aoTocar: () => setState(() {
              final todas = vencidas.every((c) => c.pago);
              for (final c in vencidas) {
                c.pago = !todas;
              }
            }),
          ),
        ),
      const SizedBox(height: 4),
      for (final c in contas) _contaDoPlano(c, atual, cores),
    ];
  }

  Widget _contaDoPlano(ContaLida c, DateTime atual, Cores cores) {
    final proximo = c.abertos.contains(atual)
        ? atual
        : c.abertos.reduce((a, b) => a.isBefore(b) ? a : b);
    final fixas = c.fixas;
    return Column(
      children: [
        LinhaDeItem(
          icone: IconeCategoria(c.categoria, tamanho: 40),
          titulo: c.nome,
          detalhe: c.jaTem != null
              ? 'Você já cadastrou: fica a sua'
              : [
                  c.abertos.length == 1
                      ? 'Só em ${c.dia} de ${mesCurto(proximo)}'
                      : 'Todo dia ${c.dia}',
                  if (fixas.length > 1)
                    'o valor muda'
                  else if (c.abertos.length > 1 && fixas.single.fim != null)
                    'até ${mesCurto(fixas.single.fim!)} ${fixas.single.fim!.year}',
                  if (c.abertaEm(atual))
                    c.pago
                        ? (c.ehEntrada ? 'recebido' : 'pago')
                        : (c.ehEntrada ? 'a receber' : 'a pagar'),
                  if (c.trabalho) widget.carteira.nomeDoTrabalho,
                ].join(' · '),
          linhasDoDetalhe: 2,
          valor:
              '${c.ehEntrada ? '+ ' : ''}${formatarDinheiro(c.meses[proximo]!.centavos)}',
          corDoValor: c.ehEntrada ? cores.entrada : null,
          aoTocar: c.jaTem != null
              ? null
              : () =>
                    setState(() => _contaAberta = _contaAberta == c ? null : c),
          noFim: !c.abertaEm(atual)
              ? const SizedBox(width: 44)
              : BotaoFeito(
                  feito: c.pago,
                  rotulo:
                      '${c.nome}: já ${c.ehEntrada ? 'recebi' : 'paguei'} em ${nomeDoMes(atual)}',
                  aoTocar: () => setState(() => c.pago = !c.pago),
                ),
        ),
        if (_contaAberta == c) ...[
          if (widget.carteira.temTrabalho)
            PilulaDoLado(
              widget.carteira,
              trabalho: c.trabalho,
              aoMudar: (v) => setState(() => c.trabalho = v),
            ),
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: ChipsDeCategoria(
              opcoes: widget.carteira.categorias(entrada: c.ehEntrada),
              atual: c.categoria,
              aoMudar: (nome) => setState(() {
                c.categoria = nome;
                _contaAberta = null;
              }),
            ),
          ),
        ],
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
          aoTocar: () => _usarAba(a),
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
          'Do banco, o extrato ou a fatura em OFX ou CSV. Da sua planilha, em Excel ou CSV: com data e valor, ou com um mês em cada coluna.\n\nO arquivo é lido aqui no aparelho. Você confere tudo antes de salvar.',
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
        BotaoPrincipal('Escolher arquivo', aoTocar: _escolher),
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
          if (_lido.naoLidas.isNotEmpty) _linhasNaoLidas(cores),
          const SizedBox(height: 20),
          BotaoPrincipal(
            'Fechar',
            discreto: true,
            aoTocar: () => Navigator.pop(context),
          ),
        ],
      );
    }
    int soma(bool entrada, bool pendente) => marcados
        .where((i) => i.linha.ehEntrada == entrada && i.pendente == pendente)
        .fold(0, (s, i) => s + i.linha.centavos);
    final (aPagar, aReceber) = (soma(false, true), soma(true, true));
    // Cada coisa debaixo do lugar para onde ela vai.
    final lugares = [
      for (final (titulo, detalhe, deles) in [
        (
          'Todo mês',
          'Vão também para Contas fixas',
          itens.where((i) => i.todoMes),
        ),
        (
          'Ainda vai acontecer',
          'Ficam em Contas até você marcar',
          itens.where((i) => !i.todoMes && i.pendente),
        ),
        (
          'Já aconteceu',
          'Entram nos lançamentos',
          itens.where((i) => !i.todoMes && !i.pendente),
        ),
      ])
        if (deles.isNotEmpty) ...[(titulo, detalhe), ...deles],
    ];
    final umLugar = lugares.whereType<(String, String)>().length == 1;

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
          [
            'Entrou ${formatarDinheiro(soma(true, false))} · saiu ${formatarDinheiro(soma(false, false))}',
            if (aPagar + aReceber > 0)
              [
                if (aPagar > 0) 'A pagar ${formatarDinheiro(aPagar)}',
                if (aReceber > 0) 'A receber ${formatarDinheiro(aReceber)}',
              ].join(' · '),
          ].join('\n'),
          textAlign: TextAlign.center,
          style: letra(context, 13, suave: true),
        ),
        if (_lido.naoLidas.isNotEmpty) _linhasNaoLidas(cores),
        if (_perguntarSaiu) _saiuOuEntrou(cores),
        if (cartoes.isNotEmpty) ...[
          const SizedBox(height: 12),
          Center(
            child: Pilula(
              !_escolheuCartao
                  ? 'É a fatura de qual cartão?'
                  : cartao == null
                  ? 'É o extrato do banco'
                  : 'É a fatura do ${cartao.nome}',
              rotulo:
                  'O que é este arquivo: ${!_escolheuCartao
                      ? 'escolher'
                      : cartao == null
                      ? 'extrato do banco'
                      : 'fatura do ${cartao.nome}'}',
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
              escolheu: _escolheuCartao,
              falta: _faltaCartao && !_escolheuCartao,
              semCartao: 'Extrato do banco',
              aoEscolher: (c) => setState(() {
                _cartao = c;
                _escolheuCartao = true;
                _escolhendoCartao = false;
                _conferir();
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
            itemCount: lugares.length,
            itemBuilder: (context, i) => switch (lugares[i]) {
              final ItemParaImportar item => _item(item, cores),
              (final String titulo, final String detalhe) =>
                umLugar && titulo == 'Já aconteceu'
                    ? const SizedBox()
                    : CabecalhoDeSecao(titulo, detalhe: detalhe),
              _ => const SizedBox(),
            },
          ),
        ),
        const SizedBox(height: 12),
        BotaoPrincipal(
          marcados.isEmpty
              ? 'Nenhum marcado'
              : 'Importar ${marcados.length} ${marcados.length == 1 ? 'lançamento' : 'lançamentos'}',
          rotulo: 'Importar',
          discreto: marcados.isEmpty,
          aoTocar: () => _importar(marcados),
        ),
      ],
    );
  }

  // Quem sabe se já pagou, e se volta todo mês, é ela.
  Widget _quando(ItemParaImportar i) {
    void mudar(VoidCallback mudanca) => setState(() {
      mudanca();
      i.marcado = i.marcado || !i.faltaConta;
      _aberto = null; // ele muda de lugar na lista
    });
    return Wrap(
      spacing: 8,
      runSpacing: 0, // a pílula já traz a folga do toque
      alignment: WrapAlignment.center,
      children: [
        if (_cartao == null && !_lido.ehCartao)
          Pilula(
            switch ((i.pendente, i.linha.ehEntrada)) {
              (true, true) => 'Já recebi',
              (true, false) => 'Já paguei',
              (false, true) => 'Ainda vou receber',
              (false, false) => 'Ainda vou pagar',
            },
            icone: i.pendente
                ? Icons.check_circle_rounded
                : Icons.schedule_rounded,
            aoTocar: () => mudar(() => i.pendente = !i.pendente),
          ),
        Pilula(
          i.todoMes ? 'Não é todo mês' : 'É todo mês',
          icone: Icons.event_repeat_rounded,
          aoTocar: () => mudar(() => i.todoMes = !i.todoMes),
        ),
      ],
    );
  }

  Widget _item(ItemParaImportar i, Cores cores) {
    final l = i.linha;
    final aviso = switch (i.motivo) {
      Motivo.parecido => 'Parece já lançado',
      Motivo.faturaDoCartao => 'Pagamento de fatura',
      Motivo.guardado =>
        l.ehEntrada
            ? 'Voltou do guardado, não é renda'
            : 'Dinheiro guardado, não é gasto',
      Motivo.corrigir => 'Corrige o que entrou errado',
      Motivo.novo when i.faltaConta => 'Qual conta?',
      Motivo.novo => i.fixa == null ? null : 'Dá baixa em ${i.fixa!.descricao}',
    };
    return Column(
      children: [
        LinhaDeItem(
          icone: IconeCategoria(i.categoria, tamanho: 40),
          titulo: l.descricao,
          detalhe: [
            '${l.data.day} de ${mesCurto(l.data)}',
            // O resto o título da seção já diz.
            if (i.pendente && i.todoMes) l.ehEntrada ? 'a receber' : 'a pagar',
            aviso ?? i.categoria,
            if (i.trabalho) widget.carteira.nomeDoTrabalho,
          ].join(' · '),
          corDoDetalhe: i.faltaConta
              ? cores.gasto
              : i.motivo == Motivo.novo && i.fixa != null
              ? cores.entrada
              : null,
          valor: '${l.ehEntrada ? '+ ' : ''}${formatarDinheiro(l.centavos)}',
          corDoValor: l.ehEntrada ? cores.entrada : null,
          aoTocar: () => setState(() => _aberto = _aberto == i ? null : i),
          noFim: BotaoFeito(
            feito: i.marcado,
            rotulo:
                '${i.marcado ? 'Deixar de fora' : 'Incluir'} ${l.descricao}',
            // Sem saber qual conta foi, pergunta antes de incluir.
            aoTocar: () => setState(
              () => i.faltaConta ? _aberto = i : i.marcado = !i.marcado,
            ),
          ),
        ),
        if (_aberto == i && i.motivo == Motivo.novo && i.candidatas.isNotEmpty)
          QualConta(
            i,
            ocupadas: {
              for (final outro in _itens!)
                if (outro.conta case final c?) c.fixa.codigoEm(c.mes),
            },
            aoEscolher: (c) => setState(() {
              i.escolherConta(c);
              _aberto = null;
            }),
          ),
        if (_aberto == i && i.fixa == null && i.errado == null) _quando(i),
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

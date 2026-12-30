// =====================================================================
// folha_lancamento.dart: a folha que sobe para criar ou editar.
// O valor é digitado como no Pix: os centavos entram primeiro, então
// 1 5 0 0 vira 15,00 e o que se vê é sempre o que será salvo.
// =====================================================================

import 'package:material_ui/material_ui.dart';
import 'carteira.dart';
import 'componentes.dart';
import 'descobertas.dart' show historicoDe, unidadeDe;
import 'extrato.dart'
    show Frase, adivinharCategoria, adivinharTrabalho, lerFrase, lerValor;
import 'folha_categoria.dart';
import 'folha_fixa.dart' show EscolhaDePagamento;
import 'folha_trabalho.dart' show PilulaDoLado;
import 'organizar.dart';
import 'planejamento.dart' show Fixa;
import 'teclado.dart';
import 'tema.dart';
import 'transacao.dart';
import 'tutorial.dart' show Marco;

// Uma compra já decidida no simulador: falta só dizer o que é.
// `pago`: a pessoa já disse como, e cartão vazio é dinheiro ou Pix.
typedef Compra = ({int centavos, int vezes, String? cartao, bool pago});

// O que a folha devolve ao fechar (nada, se a pessoa desistiu).
sealed class ResultadoDaFolha {}

class Guardar extends ResultadoDaFolha {
  final List<Transacao> transacoes; // mais de uma quando é parcelado
  Guardar(this.transacoes);
}

// A data ainda não chegou: fica em Contas até a pessoa marcar.
class Agendar extends ResultadoDaFolha {
  final List<Fixa> contas;
  Agendar(this.contas);
}

class Apagar extends ResultadoDaFolha {}

// "Não fui eu": abre o passo a passo do golpe.
class NaoReconhecer extends ResultadoDaFolha {}

// O que aparece embaixo: o teclado, ou uma escolha no lugar dele.
enum _Painel {
  teclado,
  calendario,
  parcelas,
  pagamento,
  devedor,
  consumo,
  garantia,
}

class FolhaLancamento extends StatefulWidget {
  final Carteira carteira;
  final Transacao? editar;
  // `editar` é a vez deste mês de uma conta fixa, que ainda não foi lançada.
  final bool previsto;
  final Compra? compra;
  // `editar` é uma conta marcada para uma vez só, que ainda não foi paga.
  final bool agendado;
  const FolhaLancamento(
    this.carteira, {
    super.key,
    this.editar,
    this.previsto = false,
    this.compra,
    this.agendado = false,
  });

  @override
  State<FolhaLancamento> createState() => _FolhaLancamentoState();
}

class _FolhaLancamentoState extends State<FolhaLancamento>
    with DigitaValor, PedeNome {
  late bool _ehEntrada = widget.editar?.ehEntrada ?? false;
  late String _categoria = widget.editar?.categoria ?? 'Outros';
  late DateTime _data = widget.previsto
      ? relogio()
      : widget.editar?.data ?? relogio();
  late String? _cartao = widget.editar?.cartao ?? widget.compra?.cartao;
  // Ninguém salva sem dizer de onde o dinheiro saiu ou onde entrou.
  late bool _escolheuCartao =
      widget.editar != null || (widget.compra?.pago ?? false);
  bool _faltaCartao = false;
  late final _devedor = TextEditingController(text: widget.editar?.devedor);
  final _focoDevedor = FocusNode();
  bool _escolheuCategoria = false;
  late bool _trabalho =
      widget.editar?.trabalho ?? widget.carteira.lado == Lado.trabalho;
  bool _escolheuLado = false;
  late DateTime? _devolverAte = widget.editar?.detalhes?.devolverAte;
  late DateTime? _garantiaAte = widget.editar?.detalhes?.garantiaAte;
  late final _consumo = TextEditingController(
    text: switch (widget.editar?.detalhes?.consumo) {
      null => '',
      final c => formatarMedida(c),
    },
  );
  final _focoConsumo = FocusNode();
  _Painel _painel = _Painel.teclado;
  bool _mais = false; // abriu o que quase ninguém usa
  late int _vezes = widget.compra?.vezes ?? 1; // 1 é à vista

  @override
  bool get escrevendo =>
      super.escrevendo || _focoDevedor.hasFocus || _focoConsumo.hasFocus;

  @override
  void initState() {
    super.initState();
    centavos = widget.editar?.centavos ?? widget.compra?.centavos ?? 0;
    nome
      ..text = widget.editar?.descricao ?? ''
      ..addListener(_leuDescricao);
    _focoDevedor.addListener(() => setState(() {}));
    _focoConsumo.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _devedor.dispose();
    _focoDevedor.dispose();
    _consumo.dispose();
    _focoConsumo.dispose();
    super.dispose();
  }

  List<String> get _opcoes => widget.carteira.categorias(entrada: _ehEntrada);

  // Pela descrição dá para adivinhar a categoria, até a pessoa escolher uma.
  void _leuDescricao() => setState(() {
    if (widget.editar != null) return;
    if (!_escolheuLado) {
      _trabalho =
          adivinharTrabalho(
            nome.text,
            widget.carteira.todas,
            ehEntrada: _ehEntrada,
          ) ??
          widget.carteira.lado == Lado.trabalho;
    }
    if (_escolheuCategoria) return;
    // Sem palpite fica "Outros": chutar uma categoria estraga a análise.
    _categoria = adivinharCategoria(
      nome.text,
      widget.carteira.todas,
      ehEntrada: _ehEntrada,
    );
  });

  // "mercado 32,50 ontem" já diz tudo: valor, data e nome.
  Frase? get _frase => widget.editar != null || nome.text.length < 3
      ? null
      : lerFrase(nome.text, relogio());

  void _usarFrase(Frase f) {
    _mudarTipo(f.ehEntrada);
    centavos = f.centavos;
    erros = 0;
    _data = f.data;
    _vezes = f.vezes;
    nome.text = f.descricao;
    focoDoNome.unfocus();
  }

  Future<void> _novaCategoria() async {
    final nova = await subirPorCima<String>(
      context,
      FolhaCategoria(widget.carteira, ehEntrada: _ehEntrada),
    );
    if (nova == null || !mounted) return;
    setState(() {
      _categoria = nova;
      _escolheuCategoria = true;
    });
  }

  void _mudarTipo(bool entrada) {
    if (entrada == _ehEntrada) return;
    setState(() {
      _ehEntrada = entrada;
      _vezes = 1;
      _cartao = null; // no cartão, entrada é estorno: pergunta de novo
      _escolheuCartao = false;
      _faltaCartao = false;
      _painel = _Painel.teclado;
      if (!_opcoes.contains(_categoria)) _categoria = 'Outros';
    });
  }

  void _salvar() {
    // Escreveu a frase e foi direto no salvar: ela vale.
    if (_frase case final f? when centavos == 0 && f.valores.length == 1) {
      _usarFrase(f);
    }
    if (centavos < _vezes) return recusar(); // nem um centavo por parcela
    if (!_escolheuCartao) {
      _alternar(_Painel.teclado); // fecha o teclado do celular
      return setState(() {
        _faltaCartao = true;
        _painel = _Painel.pagamento;
      });
    }
    final lancamento = _lancamento;
    Navigator.pop(
      context,
      _vaiParaContas
          ? Agendar(agendar(lancamento, _vezes))
          : Guardar(_vezes == 1 ? [lancamento] : parcelar(lancamento, _vezes)),
    );
  }

  // Dar baixa é dizer que já aconteceu: aí a data não passa de hoje.
  late final bool _soAteHoje =
      widget.previsto ||
      !widget.agendado &&
          widget.editar != null &&
          widget.carteira.temFixaDe(widget.editar!);
  bool get _vaiParaContas => !_soAteHoje && podeAgendar(_lancamento, relogio());

  Transacao get _lancamento {
    final texto = nome.text.trim();
    final devedor = _devedor.text.trim();
    return Transacao(
      id: widget.editar?.id,
      codigo: widget.editar?.codigo,
      descricao: texto.isEmpty ? _categoria : texto,
      centavos: centavos,
      ehEntrada: _ehEntrada,
      categoria: _categoria,
      data: _data,
      parcela: widget.editar?.parcela,
      exemplo: widget.editar?.exemplo ?? false,
      cartao: _cartao,
      devedor: _ehEntrada || devedor.isEmpty ? null : devedor,
      trabalho: _trabalho,
      detalhes: _ehEntrada ? null : _detalhes,
    );
  }

  Detalhes? get _detalhes {
    final d = Detalhes(
      devolverAte: _devolverAte,
      garantiaAte: _garantiaAte,
      consumo: switch (lerValor(_consumo.text)) {
        null || 0 => null,
        final c => c,
      },
      golpe: widget.editar?.detalhes?.golpe ?? false,
    );
    return d.vazio ? null : d;
  }

  void _alternar(_Painel painel) {
    focoDoNome.unfocus();
    _focoDevedor.unfocus();
    _focoConsumo.unfocus();
    setState(() => _painel = _painel == painel ? _Painel.teclado : painel);
  }

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final hoje = relogio();
    final opcoes = _opcoes;
    // Lançamento antigo com categoria que não é deste tipo: não perde.
    if (!opcoes.contains(_categoria)) opcoes.insert(0, _categoria);

    return Focus(
      autofocus: true,
      onKeyEvent: tecla,
      child: Folha(
        rodape: Marco(
          'salvar',
          child: BotaoPrincipal(
            widget.previsto
                ? (_ehEntrada ? 'Já recebi' : 'Já paguei')
                : _vaiParaContas
                ? (_ehEntrada ? 'Deixar a receber' : 'Deixar a pagar')
                : widget.editar == null
                ? 'Salvar ${_ehEntrada ? 'entrada' : 'gasto'}'
                : 'Salvar alterações',
            rotulo: 'Salvar',
            aoTocar: _salvar,
          ),
        ),
        child: Column(
          children: [
            TopoDaFolha(
              centro: SizedBox(
                width: 208,
                child: Alternador(
                  opcoes: const ['Gasto', 'Entrada'],
                  atual: _ehEntrada ? 1 : 0,
                  aoMudar: (i) => _mudarTipo(i == 1),
                ),
              ),
              acao: widget.editar == null
                  ? null
                  : BotaoRedondo(
                      widget.previsto
                          ? Icons.event_busy_rounded
                          : Icons.delete_rounded,
                      widget.previsto
                          ? 'Não teve este mês'
                          : 'Apagar lançamento',
                      () => Navigator.pop(context, Apagar()),
                      cor: cores.gasto,
                    ),
            ),
            SizedBox(height: telaBaixa(context) ? 4 : 20),
            Marco(
              'valor',
              pronto: centavos > 0,
              child: ValorGrande(
                centavos: centavos,
                erros: erros,
                ehEntrada: _ehEntrada,
                mensagem: centavos == 0
                    ? 'Digite um valor para salvar'
                    : 'Valor pequeno demais para ${_vezes}x',
              ),
            ),
            _escolhas(cores),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: campoDoNome(
                      widget.editar == null
                          ? 'Ex.: mercado 32,50'
                          : 'Descrição (opcional)',
                      aoEnviar: () {
                        if (_frase case final f?) setState(() => _usarFrase(f));
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  _botaoData(cores, hoje),
                ],
              ),
            ),
            if (_frase case final f?)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Pilula(
                  _descreverFrase(f, hoje),
                  rotulo: 'Usar ${_descreverFrase(f, hoje)}',
                  icone: Icons.auto_awesome_rounded,
                  aberta: true,
                  aoTocar: () => setState(() => _usarFrase(f)),
                ),
              ),
            if (_vaiParaContas)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    'Fica em Contas, a ${_ehEntrada ? 'receber' : 'pagar'} em ${_data.day} de ${nomeDoMes(_data)}. No dia, é só marcar.',
                    textAlign: TextAlign.center,
                    style: letra(context, 13, suave: true),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            ChipsDeCategoria(
              key: ValueKey(_ehEntrada),
              opcoes: opcoes,
              atual: _categoria,
              aoMudar: (nome) => setState(() {
                _categoria = nome;
                _escolheuCategoria = true;
              }),
              aoCriar: _novaCategoria,
            ),
            painel(switch (_painel) {
              _Painel.teclado => Marco('teclado', child: teclado),
              _Painel.calendario => Calendario(
                escolhido: _data,
                hoje: hoje,
                ate: _soAteHoje ? hoje : null,
                aoEscolher: (dia) => setState(() {
                  // Mantém a hora, para a ordem do dia.
                  _data = DateTime(
                    dia.year,
                    dia.month,
                    dia.day,
                    _data.hour,
                    _data.minute,
                    _data.second,
                  );
                  _painel = _Painel.teclado;
                }),
              ),
              _Painel.parcelas => _EscolhaDeParcelas(
                atual: _vezes,
                aoEscolher: (n) => setState(() {
                  _vezes = n;
                  erros = 0;
                  _painel = _Painel.teclado;
                }),
              ),
              _Painel.pagamento => Marco(
                'pagamento',
                child: EscolhaDePagamento(
                  cartoes: widget.carteira.cartoes,
                  atual: _cartao,
                  semCartao: _ehEntrada ? semCartaoCurto : pagoNaHora,
                  escolheu: _escolheuCartao,
                  falta: _faltaCartao,
                  estorno: _ehEntrada,
                  aoEscolher: (c) => setState(() {
                    _cartao = c;
                    _escolheuCartao = true;
                    _faltaCartao = false;
                    _painel = _Painel.teclado;
                  }),
                ),
              ),
              _Painel.devedor => _escolhaDeDevedor(cores),
              _Painel.consumo => _escolhaDeConsumo(cores),
              _Painel.garantia => _escolhaDeGarantia(hoje),
            }),
          ],
        ),
      ),
    );
  }

  String _descreverFrase(Frase f, DateTime hoje) => [
    if (f.descricao.isNotEmpty) f.descricao,
    '${f.ehEntrada ? '+ ' : ''}${formatarDinheiro(f.centavos)}',
    if (f.vezes > 1) '${f.vezes}x',
    if (!mesmoDia(f.data, hoje)) formatarDia(f.data, hoje),
  ].join(' · ');

  // Embaixo do valor: em quantas vezes, de onde sai e de quem é o gasto.
  Widget _escolhas(Cores cores) {
    final parcela = widget.editar?.parcela;
    final cartao = widget.carteira.cartoes
        .where((c) => c.codigo == _cartao)
        .firstOrNull;
    final devedor = _devedor.text.trim();
    final vezes = _vezes == 1
        ? 'À vista'
        : centavos < _vezes
        ? '${_vezes}x'
        : descreverParcelas(centavos, _vezes);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Column(
        spacing: 8,
        children: [
          if (parcela != null)
            Text(
              'Parcela ${parcela.numero} de ${parcela.total} · você edita só esta',
              style: letra(context, 13, suave: true),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 0, // a pílula já traz a folga do toque
            alignment: WrapAlignment.center,
            children: [
              Marco(
                'cartao',
                pronto: _escolheuCartao,
                child: Pilula(
                  !_escolheuCartao
                      ? 'Cartão'
                      : cartao == null
                      ? semCartaoCurto
                      : _ehEntrada
                      ? 'Estorno no ${cartao.nome}'
                      : cartao.nome,
                  rotulo: _escolheuCartao
                      ? 'Pagamento: ${cartao?.nome ?? pagoNaHora}'
                      : 'Cartão',
                  icone: _escolheuCartao && cartao == null
                      ? Icons.payments_rounded
                      : Icons.credit_card_rounded,
                  aberta: _painel == _Painel.pagamento,
                  aoTocar: () => _alternar(_Painel.pagamento),
                ),
              ),
              if (widget.editar == null && !_ehEntrada)
                Pilula(
                  vezes,
                  rotulo: 'Parcelas: $vezes',
                  aberta: _painel == _Painel.parcelas,
                  aoTocar: () => _alternar(_Painel.parcelas),
                ),
              if (!_ehEntrada)
                Pilula(
                  devedor.isEmpty ? 'Comprei para mim' : '$devedor me deve',
                  rotulo:
                      'Para quem: ${devedor.isEmpty ? 'para mim' : '$devedor me deve'}',
                  icone: Icons.person_rounded,
                  aberta: _painel == _Painel.devedor,
                  aoTocar: () => _alternar(_Painel.devedor),
                ),
              if (widget.carteira.temTrabalho)
                PilulaDoLado(
                  widget.carteira,
                  trabalho: _trabalho,
                  aoMudar: (v) => setState(() {
                    _trabalho = v;
                    _escolheuLado = true;
                  }),
                ),
              if (!_ehEntrada &&
                  (_consumo.text.isNotEmpty ||
                      _mais && unidadeDe(nome.text) != null))
                Pilula(
                  _consumo.text.isEmpty
                      ? 'Quanto usou?'
                      : '${_consumo.text} $_unidade',
                  rotulo: 'Consumo da conta',
                  icone: Icons.speed_rounded,
                  aberta: _painel == _Painel.consumo,
                  aoTocar: () => _alternar(_Painel.consumo),
                ),
              if (!_ehEntrada &&
                  (_devolverAte != null ||
                      _garantiaAte != null ||
                      _mais && unidadeDe(nome.text) == null))
                Pilula(
                  _devolverAte == null && _garantiaAte == null
                      ? 'Troca e garantia'
                      : 'Com garantia',
                  rotulo: 'Troca e garantia',
                  icone: Icons.verified_rounded,
                  aberta: _painel == _Painel.garantia,
                  aoTocar: () => _alternar(_Painel.garantia),
                ),
              if (_mais &&
                  widget.editar != null &&
                  !widget.previsto &&
                  !_ehEntrada)
                Pilula(
                  'Não reconheço',
                  icone: Icons.gpp_maybe_rounded,
                  aoTocar: () => Navigator.pop(context, NaoReconhecer()),
                ),
              if (!_mais && !_ehEntrada)
                Pilula(
                  'Mais',
                  rotulo: 'Mais opções',
                  icone: Icons.more_horiz_rounded,
                  aoTocar: () => setState(() => _mais = true),
                ),
            ],
          ),
          // Sem isto, a compra parece que sumiu do mês.
          if (cartao != null && (parcela?.numero ?? 1) == 1)
            Semantics(
              liveRegion: true,
              child: Text(
                '${_ehEntrada
                    ? 'Diminui a'
                    : _vezes > 1
                    ? '1ª parcela na'
                    : 'Entra na'} fatura de ${nomeDoMes(cartao.faturaDe(_data))}',
                textAlign: TextAlign.center,
                style: letra(context, 13, suave: true),
              ),
            ),
        ],
      ),
    );
  }

  String get _unidade => unidadeDe(nome.text) ?? 'kWh';

  Widget _escolhaDeConsumo(Cores cores) => Column(
    children: [
      Text(
        'Está na conta, perto do total: quantos $_unidade no mês. Com duas contas eu separo o que você usou a mais do que ficou mais caro.',
        textAlign: TextAlign.center,
        style: letra(context, 14, suave: true).copyWith(height: 1.45),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _consumo,
        focusNode: _focoConsumo,
        autofocus: true,
        maxLength: 9,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: TextInputAction.done,
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _alternar(_Painel.consumo),
        style: letra(context, 15),
        decoration: decorarCampo(cores, 'Consumo em $_unidade'),
      ),
    ],
  );

  // Comprou fora da loja: sete dias para desistir, contados da entrega
  // (artigo 49 do Código de Defesa do Consumidor).
  Widget _escolhaDeGarantia(DateTime hoje) {
    DateTime mais(DateTime dia, int dias) =>
        DateTime(dia.year, dia.month, dia.day + dias);
    DateTime ate(int meses) =>
        diaNoMes(somarMeses(mesDe(_data), meses), _data.day);
    final internet = _devolverAte != null;
    return Column(
      children: [
        Text(
          internet
              ? 'Dá para devolver até ${_devolverAte!.day} de ${nomeDoMes(_devolverAte!)}, sem dar motivo. O prazo de 7 dias conta da entrega.'
              : 'Comprou pela internet? A lei dá 7 dias para desistir. Eu aviso antes de acabar.',
          textAlign: TextAlign.center,
          style: letra(context, 14, suave: true).copyWith(height: 1.45),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 0, // a pílula já traz a folga do toque
          alignment: WrapAlignment.center,
          children: [
            Pilula(
              'Comprei pela internet',
              icone: Icons.local_shipping_rounded,
              aberta: internet,
              aoTocar: () => setState(
                () => _devolverAte = internet ? null : mais(_data, 7),
              ),
            ),
            if (internet)
              Pilula(
                'Chegou hoje',
                aberta: mesmoDia(_devolverAte!, mais(hoje, 7)),
                aoTocar: () => setState(() => _devolverAte = mais(hoje, 7)),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Text('Garantia', style: letra(context, 14, suave: true)),
        const SizedBox(height: 8),
        Grade<DateTime?>(
          opcoes: [
            (null, 'Sem'),
            (ate(3), '3 meses'),
            (ate(6), '6 meses'),
            (ate(12), '1 ano'),
            (ate(24), '2 anos'),
            (ate(36), '3 anos'),
          ],
          colunas: 3,
          atual: _garantiaAte,
          aoEscolher: (d) => setState(() => _garantiaAte = d),
        ),
      ],
    );
  }

  Widget _escolhaDeDevedor(Cores cores) {
    final quem = _devedor.text.trim();
    final antes = historicoDe(quem, widget.carteira.todas, relogio());
    final conhecidos = {
      for (final t in widget.carteira.todas) ?t.devedor,
    }.take(6);
    void usar(String nome) => setState(() {
      _devedor.text = nome;
      _painel = _Painel.teclado;
      _focoDevedor.unfocus();
    });
    return Column(
      children: [
        Text(
          quem.isEmpty || antes.deve == 0 && antes.dias == null
              ? 'Você pagou, mas alguém vai devolver?'
              : [
                  if (antes.deve > 0)
                    'Ainda deve ${formatarDinheiro(antes.deve)}',
                  if (antes.dias case final d?)
                    d == 0
                        ? 'Costuma pagar no mesmo dia'
                        : 'Costuma pagar em $d ${d == 1 ? 'dia' : 'dias'}',
                ].join(' · '),
          textAlign: TextAlign.center,
          style: letra(context, 14, suave: true),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _devedor,
          focusNode: _focoDevedor,
          autofocus: true,
          maxLength: 60,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() {}),
          onSubmitted: (nome) => usar(nome.trim()),
          style: letra(context, 15),
          decoration: decorarCampo(cores, 'Quem vai devolver'),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 0, // a pílula já traz a folga do toque
          alignment: WrapAlignment.center,
          children: [
            Pilula('Foi para mim', aoTocar: () => usar('')),
            for (final nome in conhecidos)
              Pilula(nome, aoTocar: () => usar(nome)),
          ],
        ),
      ],
    );
  }

  Widget _botaoData(Cores cores, DateTime hoje) {
    final texto = formatarDia(_data, hoje);
    final aberto = _painel == _Painel.calendario;
    return Toque(
      aoTocar: () => _alternar(_Painel.calendario),
      rotulo: 'Data: $texto',
      marcado: aberto,
      raio: 24,
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: aberto ? cores.tinta : cores.relevo,
          borderRadius: BorderRadius.circular(24),
          border: contornar(cores, sim: !aberto),
        ),
        child: Row(
          children: [
            Icon(
              Icons.calendar_today_rounded,
              size: 16,
              color: aberto ? cores.fundo : cores.tintaSuave,
            ),
            const SizedBox(width: 8),
            Text(
              texto,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: aberto ? cores.fundo : cores.tinta,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EscolhaDeParcelas extends StatelessWidget {
  final int atual;
  final ValueChanged<int> aoEscolher;
  const _EscolhaDeParcelas({required this.atual, required this.aoEscolher});

  @override
  Widget build(BuildContext context) => Grade<int>(
    opcoes: [
      (1, 'À vista'),
      for (final n in [2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 15, 18, 21, 24])
        (n, '${n}x'),
    ],
    atual: atual,
    aoEscolher: aoEscolher,
  );
}

class Calendario extends StatefulWidget {
  final DateTime escolhido, hoje;
  final DateTime? ate; // null: qualquer data
  final ValueChanged<DateTime> aoEscolher;
  const Calendario({
    super.key,
    required this.escolhido,
    required this.hoje,
    this.ate,
    required this.aoEscolher,
  });

  @override
  State<Calendario> createState() => _CalendarioState();
}

class _CalendarioState extends State<Calendario> {
  late DateTime _mes = mesDe(widget.escolhido);

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final vazios = _mes.weekday % 7; // a semana começa no domingo
    final dias = diasNoMes(_mes);
    final ate = widget.ate;
    final podeAvancar = ate == null || _mes.isBefore(mesDe(ate));

    Widget seta(int passo, IconData icone, String rotulo, bool ativa) => Toque(
      aoTocar: ativa
          ? () => setState(() => _mes = somarMeses(_mes, passo))
          : null,
      rotulo: rotulo,
      raio: 22,
      child: SizedBox.square(
        dimension: 44,
        child: Icon(
          icone,
          color: cores.tinta.withValues(alpha: ativa ? 1 : 0.25),
        ),
      ),
    );

    Widget celula(int dia) {
      if (dia < 1 || dia > dias) return const SizedBox(height: 44);
      final data = DateTime(_mes.year, _mes.month, dia);
      final marcado = mesmoDia(data, widget.escolhido);
      final fora = ate != null && data.isAfter(ate);
      return Toque(
        aoTocar: fora ? null : () => widget.aoEscolher(data),
        rotulo: '$dia de ${nomeDoMes(_mes)}',
        marcado: marcado,
        raio: 20,
        escala: 0.88,
        child: Container(
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: marcado ? cores.tinta : null,
          ),
          child: Text(
            '$dia',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: marcado
                  ? cores.fundo
                  : mesmoDia(data, widget.hoje)
                  ? cores.entrada
                  : cores.tinta.withValues(alpha: fora ? 0.28 : 1),
              fontFeatures: algarismosFixos,
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Row(
          children: [
            seta(-1, Icons.chevron_left_rounded, 'Mês anterior', true),
            Expanded(
              child: Text(
                tituloDoMes(_mes, widget.hoje),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: cores.tinta,
                ),
              ),
            ),
            seta(1, Icons.chevron_right_rounded, 'Próximo mês', podeAvancar),
          ],
        ),
        Row(
          children: [
            for (final letra in const ['D', 'S', 'T', 'Q', 'Q', 'S', 'S'])
              Expanded(
                child: Text(
                  letra,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: cores.tintaSuave,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        for (var s = 0; s < ((vazios + dias) / 7).ceil(); s++)
          Row(
            children: [
              for (var c = 0; c < 7; c++)
                Expanded(child: celula(s * 7 + c - vazios + 1)),
            ],
          ),
      ],
    );
  }
}

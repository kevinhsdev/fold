// =====================================================================
// folha_meta.dart: criar uma meta e guardar (ou tirar) dinheiro dela.
// =====================================================================

import 'package:material_ui/material_ui.dart';
import 'carteira.dart';
import 'componentes.dart';
import 'extrato.dart' show adivinharCategoria;
import 'planejamento.dart';
import 'teclado.dart';
import 'tema.dart';
import 'transacao.dart';

class FolhaMeta extends StatefulWidget {
  final Carteira carteira;
  final Meta? editar;
  // Conta que vem uma vez por ano: nome e mês já sugeridos.
  final ({String nome, DateTime prazo})? anual;
  const FolhaMeta(this.carteira, {super.key, this.editar, this.anual});

  @override
  State<FolhaMeta> createState() => _FolhaMetaState();
}

class _FolhaMetaState extends State<FolhaMeta> with DigitaValor, PedeNome {
  final _hoje = DateTime.now();
  late DateTime? _prazo = widget.editar?.prazo ?? widget.anual?.prazo;
  late int _ano = (_prazo ?? _hoje).year;
  bool _escolhendo = false;
  bool get _anual => widget.anual != null || (widget.editar?.anual ?? false);

  @override
  void initState() {
    super.initState();
    centavos = widget.editar?.alvo ?? 0;
    nome.text = widget.editar?.nome ?? widget.anual?.nome ?? '';
  }

  void _salvar() {
    if (centavos == 0) return recusar();
    if (!conferirNome()) return;
    widget.carteira.guardarMeta(_meta(nome.text.trim()));
    Navigator.pop(context);
  }

  Meta _meta(String nome) => Meta(
    codigo: widget.editar?.codigo,
    nome: nome,
    alvo: centavos,
    guardado: widget.editar?.guardado ?? 0,
    prazo: _prazo,
    anual: _anual,
  );

  @override
  Widget build(BuildContext context) {
    final porMes = centavos == 0 ? null : _meta('').porMes(_hoje);
    return Focus(
      autofocus: true,
      onKeyEvent: tecla,
      child: Folha(
        child: Column(
          children: [
            TopoDaFolha(
              centro: TituloDaFolha(
                _anual
                    ? 'Uma vez por ano'
                    : widget.editar == null
                    ? 'Nova meta'
                    : 'Editar meta',
              ),
              acao: widget.editar == null
                  ? null
                  : BotaoRedondo(
                      Icons.delete_rounded,
                      _anual ? 'Apagar conta' : 'Apagar meta',
                      () {
                        widget.carteira.apagarMeta(widget.editar!);
                        Navigator.pop(context);
                      },
                      cor: Cores.de(context).gasto,
                    ),
            ),
            const SizedBox(height: 16),
            Text('Quanto custa', style: letra(context, 13, suave: true)),
            ValorGrande(centavos: centavos, erros: erros),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: campoDoNome(
                _anual
                    ? 'Nome, como IPVA ou Matrícula'
                    : 'Nome, como Viagem ou Reserva',
              ),
            ),
            const SizedBox(height: 12),
            Pilula(
              _prazo == null
                  ? 'Sem prazo'
                  : '${_anual ? 'Vence em' : 'Até'} ${nomeDoMes(_prazo!)} de ${_prazo!.year}',
              icone: _anual ? Icons.event_repeat_rounded : Icons.flag_rounded,
              aberta: _escolhendo,
              aoTocar: () {
                focoDoNome.unfocus();
                setState(() => _escolhendo = !_escolhendo);
              },
            ),
            SizedBox(
              height: 26,
              child: Center(
                child: Text(
                  porMes == null
                      ? ''
                      : '${_anual ? 'Guarde' : 'Dá'} ${formatarDinheiro(porMes)} por mês',
                  style: letra(context, 13, suave: true),
                ),
              ),
            ),
            painel(_escolhendo ? _meses() : teclado),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: BotaoPrincipal(
                _anual ? 'Salvar conta' : 'Salvar meta',
                rotulo: 'Salvar',
                aoTocar: _salvar,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _meses() {
    final livres = [
      for (var m = 1; m <= 12; m++)
        if (!DateTime(_ano, m).isBefore(mesDe(_hoje))) DateTime(_ano, m),
    ];
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            BotaoRedondo(
              Icons.chevron_left_rounded,
              'Ano anterior',
              () => setState(() => _ano -= _ano > _hoje.year ? 1 : 0),
            ),
            SizedBox(
              width: 96,
              child: Text(
                '$_ano',
                textAlign: TextAlign.center,
                style: letra(context, 16, peso: 700),
              ),
            ),
            BotaoRedondo(
              Icons.chevron_right_rounded,
              'Próximo ano',
              () => setState(() => _ano++),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Grade<DateTime?>(
          opcoes: [
            for (final m in livres) (m, mesCurto(m)),
            if (!_anual) (null, 'Sem prazo'),
          ],
          atual: _prazo,
          aoEscolher: (m) => setState(() {
            _prazo = m;
            _escolhendo = false;
          }),
        ),
      ],
    );
  }
}

class FolhaGuardar extends StatefulWidget {
  final Carteira carteira;
  final Meta meta;
  final VoidCallback aoEditar;
  const FolhaGuardar(
    this.carteira,
    this.meta, {
    super.key,
    required this.aoEditar,
  });

  @override
  State<FolhaGuardar> createState() => _FolhaGuardarState();
}

class _FolhaGuardarState extends State<FolhaGuardar> with DigitaValor {
  bool _tirar = false, _paguei = false;

  void _salvar() {
    final meta = widget.meta;
    if (_paguei && centavos > 0) {
      final todas = widget.carteira.todas;
      widget.carteira.pagarAnual(
        meta,
        centavos,
        adivinharCategoria(meta.nome, todas, ehEntrada: false),
        DateTime.now(),
      );
      return Navigator.pop(context);
    }
    if (centavos == 0 || _tirar && centavos > meta.guardado) return recusar();
    widget.carteira.guardarMeta(
      meta.com(guardado: meta.guardado + (_tirar ? -centavos : centavos)),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final meta = widget.meta;
    final sugestao = meta.porMes(DateTime.now());
    return Focus(
      autofocus: true,
      onKeyEvent: tecla,
      child: Folha(
        child: Column(
          children: [
            TopoDaFolha(
              centro: TituloDaFolha(meta.nome),
              acao: BotaoRedondo(
                Icons.tune_rounded,
                meta.anual ? 'Editar conta' : 'Editar meta',
                () => Navigator.pop<VoidCallback>(context, widget.aoEditar),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: meta.anual ? 288 : 208,
              child: Alternador(
                opcoes: ['Guardar', 'Tirar', if (meta.anual) 'Paguei'],
                atual: _paguei
                    ? 2
                    : _tirar
                    ? 1
                    : 0,
                aoMudar: (i) => setState(() {
                  _tirar = i == 1;
                  _paguei = i == 2;
                  if (_paguei) centavos = meta.alvo;
                  erros = 0;
                }),
              ),
            ),
            const SizedBox(height: 16),
            ValorGrande(
              centavos: centavos,
              erros: erros,
              ehEntrada: !_tirar && !_paguei,
              mensagem: centavos == 0
                  ? 'Digite um valor'
                  : 'Só tem ${formatarDinheiro(meta.guardado)} guardado',
            ),
            if (_paguei)
              Text(
                'Vira um gasto, e recomeça para ${meta.prazo!.year + 1}',
                style: letra(context, 13, suave: true),
              )
            else if (!_tirar && sugestao != null)
              Pilula(
                'Usar ${formatarDinheiro(sugestao)}, a parte deste mês',
                aoTocar: () => setState(() => centavos = sugestao),
              )
            else
              Text(
                'Guardado: ${formatarDinheiro(meta.guardado)}',
                style: letra(context, 13, suave: true),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Teclado(
                aoDigitar: digitar,
                aoVoltar: voltar,
                aoLimpar: () => voltar(tudo: true),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: BotaoPrincipal(
                _paguei
                    ? 'Paguei'
                    : _tirar
                    ? 'Tirar da meta'
                    : 'Guardar na meta',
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

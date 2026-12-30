// =====================================================================
// folha_chegadas.dart: o que o banco avisou, para conferir e lançar. Sem o
// acesso às notificações, explica o que ele faz e leva aos ajustes.
// =====================================================================

import 'package:material_ui/material_ui.dart';
import 'avisos.dart';
import 'bancos.dart';
import 'carteira.dart';
import 'componentes.dart';
import 'folha_privacidade.dart';
import 'extrato.dart';
import 'folha_fixa.dart' show EscolhaDePagamento;
import 'folha_trabalho.dart' show PilulaDoLado;
import 'teclado.dart';
import 'tema.dart';
import 'transacao.dart';

class FolhaChegadas extends StatefulWidget {
  final Carteira carteira;
  final Avisos avisos;
  // Lança estes; os códigos dizem quais avisos saem da espera.
  final void Function(List<Transacao> novos, Set<String> codigos) aoLancar;
  const FolhaChegadas(
    this.carteira,
    this.avisos, {
    super.key,
    required this.aoLancar,
  });

  @override
  State<FolhaChegadas> createState() => _FolhaChegadasState();
}

class _FolhaChegadasState extends State<FolhaChegadas> {
  // O que a pessoa mudou em cada um: a categoria e de onde saiu.
  final Map<String, String> _categorias = {};
  final Map<String, String?> _cartoes = {};
  final Map<String, bool> _doTrabalho = {};
  final Map<String, ContaDoMes?> _contas = {};
  String? _aberto;
  String? _faltaCartao; // tentou lançar sem dizer o cartão

  @override
  Widget build(BuildContext context) => Folha(
    child: ListenableBuilder(
      listenable: widget.avisos,
      builder: (context, _) {
        final vazia = widget.avisos.chegadas.isEmpty;
        return Column(
          children: [
            TopoDaFolha(
              centro: TituloDaFolha(
                vazia ? 'Gastos do banco' : 'Chegou do banco',
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: vazia ? _convite() : _lista(),
            ),
          ],
        );
      },
    ),
  );

  Widget _convite() {
    final cores = Cores.de(context);
    final avisos = widget.avisos;
    Widget passo(IconData icone, String titulo, String texto) => Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icone, size: 24, color: cores.entrada),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titulo, style: letra(context, 15, peso: 700)),
                const SizedBox(height: 2),
                Text(
                  texto,
                  style: letra(
                    context,
                    14,
                    peso: 500,
                    suave: true,
                  ).copyWith(height: 1.45),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (avisos.ativo) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Está ligado. Quando o banco avisar de uma compra ou de um Pix, ele aparece aqui.',
            textAlign: TextAlign.center,
            style: letra(
              context,
              15,
              peso: 500,
              suave: true,
            ).copyWith(height: 1.45),
          ),
          const SizedBox(height: 12),
          _sozinho(),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Pagou, já está no Fold',
          textAlign: TextAlign.center,
          style: letra(context, 22, peso: 800),
        ),
        const SizedBox(height: 20),
        passo(
          Icons.notifications_active_rounded,
          'O banco avisa, o Fold anota',
          'Valor, loja e cartão vêm da notificação. Você confere e confirma com um toque.',
        ),
        passo(
          Icons.lock_rounded,
          'Fica só neste celular',
          'O Android pede acesso a todas as notificações, mas o Fold guarda apenas as de bancos que falam em dinheiro. Mensagens e códigos são ignorados.',
        ),
        passo(
          Icons.toggle_on_rounded,
          'Ligue na próxima tela',
          'Toque em "Fold: gastos do banco" e permita. Se aparecer "configuração restrita", abra Configurações, Apps, Fold, toque nos três pontos e em "Permitir configurações restritas".',
        ),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: cores.relevo,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: cores.tinta, width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Antes de dar o acesso',
                style: letra(context, 16, peso: 800),
              ),
              const SizedBox(height: 6),
              Text(
                'O Fold vai ler as notificações dos aplicativos de banco para anotar seus gastos, mesmo com o app fechado. O texto do aviso fica só neste celular e não vai para a internet. Se você tiver conta no Fold, vai para ela apenas o que virar lançamento. Dá para desligar quando quiser, no mesmo lugar.',
                style: letra(context, 15, peso: 500).copyWith(height: 1.45),
              ),
              const SizedBox(height: 4),
              Toque(
                aoTocar: () =>
                    subirPorCima<void>(context, const FolhaPrivacidade()),
                rotulo: nomeDaPrivacidade,
                raio: 24,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  alignment: Alignment.centerLeft,
                  child: Text(
                    nomeDaPrivacidade,
                    style: letra(
                      context,
                      15,
                      peso: 700,
                    ).copyWith(decoration: TextDecoration.underline),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        BotaoPrincipal('Dar acesso', aoTocar: avisos.pedirAcesso),
        const SizedBox(height: 8),
        BotaoPrincipal(
          'Agora não',
          discreto: true,
          aoTocar: () {
            avisos.dispensar();
            Navigator.pop(context);
          },
        ),
      ],
    );
  }

  Widget _sozinho() => LinhaDeItem(
    icone: const SizedBox(),
    titulo: 'Lançar sem perguntar',
    detalhe: 'O que gerar dúvida continua esperando',
    valor: '',
    aoTocar: () => widget.avisos.lancarSozinho(!widget.avisos.sozinho),
    noFim: BotaoFeito(
      feito: widget.avisos.sozinho,
      rotulo: 'Lançar sem perguntar',
      aoTocar: () => widget.avisos.lancarSozinho(!widget.avisos.sozinho),
    ),
  );

  Widget _lista() {
    final itens = conferirChegadas(
      widget.avisos.chegadas,
      widget.carteira.tudo(relogio()),
    );
    for (final i in itens) {
      final codigo = i.chegada.linha.codigo;
      if (i.item.faltaConta && _contas.containsKey(codigo)) {
        i.item.escolherConta(_contas[codigo]);
      }
      i.item.categoria = _categorias[codigo] ?? i.item.categoria;
      i.item.trabalho = _doTrabalho[codigo] ?? i.item.trabalho;
      if (_cartoes.containsKey(codigo)) {
        i.cartao = _cartoes[codigo];
        i.escolhido = true;
      }
    }
    final certos = itens.where((i) => i.certa).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final i in itens)
          _linha(i, {
            for (final outro in itens)
              if (outro.item.conta case final c?) c.fixa.codigoEm(c.mes),
          }),
        const SizedBox(height: 4),
        if (widget.avisos.disponivel) _sozinho(),
        const SizedBox(height: 12),
        if (certos.length > 1)
          BotaoPrincipal(
            'Lançar os ${certos.length}',
            aoTocar: () => _lancar(certos),
          ),
      ],
    );
  }

  void _lancar(List<ChegadaConferida> quais) {
    final ultimos = quais.length == widget.avisos.chegadas.length;
    widget.aoLancar(
      [for (final i in quais) ...i.transacoes()],
      {for (final i in quais) i.chegada.linha.codigo},
    );
    if (ultimos) Navigator.pop(context);
  }

  Widget _linha(ChegadaConferida i, Set<String> ocupadas) {
    final cores = Cores.de(context);
    final l = i.chegada.linha;
    final cartoes = widget.carteira.cartoes;
    final cartao = cartoes.where((c) => c.codigo == i.cartao).firstOrNull;
    final aberto = _aberto == l.codigo;
    final duvida = i.item.motivo != Motivo.novo;
    return Column(
      children: [
        LinhaDeItem(
          icone: i.chegada.banco == null
              ? IconeCategoria(i.item.categoria, tamanho: 40)
              : marcaDoBanco(i.chegada.banco!),
          titulo: l.descricao,
          detalhe: [
            if (i.item.motivo == Motivo.guardado)
              'Dinheiro guardado'
            else if (duvida)
              'Parece já lançado'
            else if (i.item.faltaConta)
              'Qual conta?'
            else if (i.item.fixa != null)
              'Dá baixa em ${i.item.fixa!.descricao}'
            else
              i.item.categoria,
            if (i.item.trabalho) widget.carteira.nomeDoTrabalho,
            if (i.chegada.vezes > 1) '${i.chegada.vezes}x',
            if (cartao != null)
              cartao.nome
            else if (i.semCartao)
              'qual cartão?',
          ].join(' · '),
          corDoDetalhe: duvida || i.semCartao || i.item.faltaConta
              ? cores.gasto
              : null,
          valor: '${l.ehEntrada ? '+ ' : ''}${formatarDinheiro(l.centavos)}',
          corDoValor: l.ehEntrada ? cores.entrada : null,
          aoTocar: () => setState(() => _aberto = aberto ? null : l.codigo),
          noFim: BotaoRedondo(
            Icons.check_rounded,
            'Lançar ${l.descricao}',
            // Sem saber o cartão, pergunta antes de lançar.
            () => i.item.faltaConta
                ? setState(() => _aberto = l.codigo)
                : i.semCartao && cartoes.isNotEmpty
                ? setState(() => _aberto = _faltaCartao = l.codigo)
                : _lancar([i]),
            cor: cores.entrada,
          ),
        ),
        if (aberto) ...[
          if (!duvida && i.item.candidatas.isNotEmpty)
            QualConta(
              i.item,
              ocupadas: ocupadas,
              aoEscolher: (c) => setState(() {
                _contas[l.codigo] = c;
                _categorias.remove(l.codigo);
              }),
            ),
          ChipsDeCategoria(
            opcoes: widget.carteira.categorias(entrada: l.ehEntrada),
            atual: i.item.categoria,
            aoMudar: (c) => setState(() => _categorias[l.codigo] = c),
          ),
          if (!l.ehEntrada && cartoes.isNotEmpty) ...[
            const SizedBox(height: 12),
            EscolhaDePagamento(
              cartoes: cartoes,
              atual: i.cartao,
              escolheu: !i.semCartao,
              falta: i.semCartao && _faltaCartao == l.codigo,
              aoEscolher: (c) => setState(() => _cartoes[l.codigo] = c),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 0, // a pílula já traz a folga do toque
            alignment: WrapAlignment.center,
            children: [
              if (widget.carteira.temTrabalho)
                PilulaDoLado(
                  widget.carteira,
                  trabalho: i.item.trabalho,
                  aoMudar: (v) => setState(() => _doTrabalho[l.codigo] = v),
                ),
              Pilula(
                'Descartar',
                rotulo: 'Descartar ${l.descricao}',
                icone: Icons.delete_outline_rounded,
                aoTocar: () => widget.avisos.tirar([l.codigo]),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

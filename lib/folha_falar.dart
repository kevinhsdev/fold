// =====================================================================
// folha_falar.dart: "gastei 30 na padaria" e pronto. No celular, por voz;
// em qualquer lugar, escrevendo. Também responde perguntas.
// =====================================================================

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'aparelho.dart';
import 'carteira.dart';
import 'componentes.dart';
import 'fala.dart';
import 'folha_fixa.dart' show EscolhaDePagamento;
import 'tema.dart';
import 'transacao.dart';

// Fecha devolvendo o que precisa ser feito: Lancar ou Comprar.
class FolhaFalar extends StatefulWidget {
  final Carteira carteira;
  const FolhaFalar(this.carteira, {super.key});

  @override
  State<FolhaFalar> createState() => _FolhaFalarState();
}

class _FolhaFalarState extends State<FolhaFalar> {
  final _texto = TextEditingController();
  Responder? _resposta;
  Lancar? _lancar; // entendi, mas falta ela dizer o valor ou o cartão

  @override
  void initState() {
    super.initState();
    if (Aparelho.disponivel) _ouvir();
  }

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  Future<void> _ouvir() async {
    try {
      final dito = await Aparelho.ouvir();
      if (!mounted || dito == null) return;
      _texto.text = dito;
      _enviar();
    } on PlatformException {
      _avisar(
        'Não achei o reconhecimento de voz deste celular',
        'Toque no campo e use o microfone do teclado',
      );
    } on MissingPluginException {
      // Nos testes não há lado Android.
    }
  }

  void _avisar(String titulo, String detalhe) {
    if (!mounted) return;
    setState(() {
      _resposta = Responder(titulo, detalhe);
      _lancar = null;
    });
  }

  void _enviar([int? valor]) {
    if (_texto.text.trim().isEmpty) return;
    final hoje = relogio();
    final pedido = entender(
      _texto.text,
      widget.carteira.simulador(hoje),
      widget.carteira.listaDaPessoa,
      hoje,
      valor: valor,
    );
    switch (pedido) {
      case Responder():
        HapticFeedback.selectionClick();
        setState(() {
          _resposta = pedido;
          _lancar = null;
        });
      case null:
        _avisar(
          'Não entendi',
          'Diga o valor e onde foi, como "gastei 30 na padaria"',
        );
      case Lancar(:final frase, :final perguntar)
          when frase.valores.length > 1 || perguntar:
        HapticFeedback.selectionClick();
        FocusScope.of(context).unfocus(); // o teclado cobriria os botões
        final nome = frase.descricao.isEmpty ? 'Anotar' : frase.descricao;
        setState(() {
          _lancar = pedido;
          _resposta = frase.valores.length > 1
              ? Responder(nome, 'Qual destes é o valor?')
              : Responder(
                  '$nome: ${formatarDinheiro(frase.centavos)}',
                  frase.ehEntrada
                      ? 'Onde esse dinheiro entrou?'
                      : 'De onde saiu esse dinheiro?',
                );
        });
      case Lancar() || Comprar():
        Navigator.pop<Pedido>(context, pedido);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    return Folha(
      child: Column(
        children: [
          const TopoDaFolha(centro: TituloDaFolha('Fale com o Fold')),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_resposta case final r?) ...[
                  Semantics(
                    liveRegion: true,
                    child: Column(
                      children: [
                        Text(
                          r.titulo,
                          textAlign: TextAlign.center,
                          style: letra(
                            context,
                            22,
                            peso: 800,
                          ).copyWith(height: 1.25),
                        ),
                        if (r.detalhe.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            r.detalhe,
                            textAlign: TextAlign.center,
                            style: letra(
                              context,
                              14,
                              suave: true,
                            ).copyWith(height: 1.4),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
                if (_lancar case final l?) ...[
                  if (l.frase.valores.length > 1)
                    Wrap(
                      spacing: 8,
                      runSpacing: 0, // a pílula já traz a folga do toque
                      alignment: WrapAlignment.center,
                      children: [
                        for (final v in l.frase.valores)
                          Pilula(
                            formatarDinheiro(v),
                            aoTocar: () => _enviar(v),
                          ),
                      ],
                    )
                  else
                    EscolhaDePagamento(
                      cartoes: widget.carteira.cartoes,
                      atual: null,
                      escolheu: false,
                      estorno: l.frase.ehEntrada,
                      semCartao: l.frase.ehEntrada
                          ? 'Caiu na conta'
                          : pagoNaHora,
                      aoEscolher: (c) => Navigator.pop<Pedido>(
                        context,
                        Lancar(l.frase, cartao: c),
                      ),
                    ),
                  const SizedBox(height: 20),
                ],
                TextField(
                  controller: _texto,
                  autofocus: !Aparelho.disponivel,
                  maxLength: 120,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _enviar(),
                  // Mudou a frase: a pergunta de antes não vale mais.
                  onChanged: (_) {
                    if (_lancar != null) {
                      setState(() => _resposta = _lancar = null);
                    }
                  },
                  style: letra(context, 16),
                  decoration: decorarCampo(
                    cores,
                    'Gastei 30 na padaria',
                    noFim: IconButton(
                      onPressed: _enviar,
                      tooltip: 'Enviar',
                      icon: Icon(
                        Icons.arrow_upward_rounded,
                        color: cores.tinta,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 0, // a pílula já traz a folga do toque
                  children: [
                    for (final exemplo in const [
                      'Quanto posso gastar hoje?',
                      'Quanto gastei esse mês?',
                      'Posso comprar um tênis de 200?',
                    ])
                      Pilula(
                        exemplo,
                        aoTocar: () {
                          _texto.text = exemplo;
                          _enviar();
                        },
                      ),
                  ],
                ),
                if (Aparelho.disponivel) ...[
                  const SizedBox(height: 20),
                  BotaoPrincipal('Falar de novo', aoTocar: _ouvir),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

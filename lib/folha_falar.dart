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
import 'tema.dart';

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
    if (mounted) setState(() => _resposta = Responder(titulo, detalhe));
  }

  void _enviar() {
    if (_texto.text.trim().isEmpty) return;
    final hoje = DateTime.now();
    final pedido = entender(
      _texto.text,
      widget.carteira.simulador(hoje),
      widget.carteira.listaDaPessoa,
      hoje,
    );
    switch (pedido) {
      case Responder():
        HapticFeedback.selectionClick();
        setState(() => _resposta = pedido);
      case null:
        _avisar(
          'Não entendi',
          'Diga o valor e onde foi, como "gastei 30 na padaria"',
        );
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
                TextField(
                  controller: _texto,
                  autofocus: !Aparelho.disponivel,
                  maxLength: 120,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _enviar(),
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
                  runSpacing: 8,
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

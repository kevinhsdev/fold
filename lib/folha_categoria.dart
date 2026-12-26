// =====================================================================
// folha_categoria.dart: criar uma categoria própria, ou tirar uma antiga.
// =====================================================================

import 'package:material_ui/material_ui.dart';
import 'carteira.dart';
import 'componentes.dart';
import 'planejamento.dart';
import 'tema.dart';

// Devolve o nome da categoria criada.
class FolhaCategoria extends StatefulWidget {
  final Carteira carteira;
  final bool ehEntrada;
  const FolhaCategoria(this.carteira, {super.key, required this.ehEntrada});

  @override
  State<FolhaCategoria> createState() => _FolhaCategoriaState();
}

class _FolhaCategoriaState extends State<FolhaCategoria> {
  final _nome = TextEditingController();
  String _icone = iconesDisponiveis.keys.first;
  String? _erro;

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  void _criar() {
    final nome = _nome.text.trim();
    final existe = widget.carteira
        .categorias(entrada: widget.ehEntrada)
        .any((c) => c.toLowerCase() == nome.toLowerCase());
    if (nome.isEmpty || existe) {
      return setState(
        () => _erro = existe ? 'Já existe uma com esse nome' : 'Escreva o nome',
      );
    }
    widget.carteira.criarCategoria(
      CategoriaCriada(nome, _icone, ehEntrada: widget.ehEntrada),
    );
    Navigator.pop(context, nome);
  }

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final minhas = widget.carteira.categoriasCriadas
        .where((c) => c.ehEntrada == widget.ehEntrada)
        .toList();
    return Folha(
      child: Column(
        children: [
          TopoDaFolha(
            centro: TituloDaFolha(
              widget.ehEntrada ? 'Categoria de entrada' : 'Categoria de gasto',
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 20),
                TextField(
                  controller: _nome,
                  autofocus: true,
                  maxLength: 30,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _criar(),
                  style: letra(context, 15),
                  decoration: decorarCampo(
                    cores,
                    'Nome, como Pets ou Academia',
                  ).copyWith(errorText: _erro),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final MapEntry(key: chave, value: (icone, cor))
                        in iconesDisponiveis.entries)
                      Toque(
                        aoTocar: () => setState(() => _icone = chave),
                        rotulo: 'Ícone $chave',
                        marcado: chave == _icone,
                        raio: 24,
                        escala: 0.88,
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: cor.withValues(alpha: 0.16),
                            border: Border.all(
                              width: 2.5,
                              color: chave == _icone
                                  ? cor
                                  : cor.withValues(alpha: 0),
                            ),
                          ),
                          child: Icon(icone, color: cor, size: 22),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                BotaoPrincipal('Criar categoria', aoTocar: _criar),
                if (minhas.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text(
                    'Suas categorias',
                    style: letra(context, 13, suave: true),
                  ),
                  for (final c in minhas)
                    Row(
                      children: [
                        IconeCategoria(c.nome, tamanho: 36),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            c.nome,
                            style: letra(context, 15, peso: 700),
                          ),
                        ),
                        Toque(
                          aoTocar: () => setState(
                            () => widget.carteira.apagarCategoria(c),
                          ),
                          rotulo: 'Tirar categoria ${c.nome}',
                          child: SizedBox.square(
                            dimension: 48,
                            child: Icon(
                              Icons.close_rounded,
                              size: 20,
                              color: cores.tintaSuave,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

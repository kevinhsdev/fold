// =====================================================================
// folha_limite.dart: quanto a pessoa quer gastar por mês numa categoria.
// =====================================================================

import 'package:material_ui/material_ui.dart';
import 'componentes.dart';
import 'teclado.dart';
import 'tema.dart';
import 'transacao.dart' show formatarDinheiro;

// O que a folha devolve; centavos null tira o limite.
typedef Limite = ({String categoria, int? centavos});

class FolhaLimite extends StatefulWidget {
  final Map<String, int> limites;
  final List<String> categorias;
  final String? categoria; // null para escolher uma nova
  final int? Function(String categoria) costume; // gasto médio por mês
  const FolhaLimite({
    super.key,
    required this.limites,
    required this.categorias,
    this.categoria,
    required this.costume,
  });

  @override
  State<FolhaLimite> createState() => _FolhaLimiteState();
}

class _FolhaLimiteState extends State<FolhaLimite> with DigitaValor {
  late final _livres = widget.categorias
      .where((c) => !widget.limites.containsKey(c))
      .toList();
  late String _categoria = widget.categoria ?? _livres.first;

  @override
  void initState() {
    super.initState();
    centavos = widget.limites[widget.categoria] ?? 0;
  }

  void _salvar() {
    if (centavos == 0) return recusar();
    Navigator.pop<Limite>(context, (categoria: _categoria, centavos: centavos));
  }

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    return Focus(
      autofocus: true,
      onKeyEvent: tecla,
      child: Folha(
        rodape: BotaoPrincipal('Salvar limite', aoTocar: _salvar),
        child: Column(
          children: [
            TopoDaFolha(
              centro: Text(
                'Limite por mês',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: cores.tinta,
                ),
              ),
              acao: widget.categoria == null
                  ? null
                  : BotaoRedondo(
                      Icons.delete_rounded,
                      'Tirar limite',
                      () => Navigator.pop<Limite>(context, (
                        categoria: _categoria,
                        centavos: null,
                      )),
                      cor: cores.gasto,
                    ),
            ),
            const SizedBox(height: 20),
            ValorGrande(centavos: centavos, erros: erros),
            if (widget.costume(_categoria) case final media? when media > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'Você costuma gastar ${formatarDinheiro(media)} por mês',
                  textAlign: TextAlign.center,
                  style: letra(context, 14, suave: true),
                ),
              ),
            const SizedBox(height: 12),
            ChipsDeCategoria(
              opcoes: widget.categoria == null ? _livres : [_categoria],
              atual: _categoria,
              aoMudar: (nome) => setState(() => _categoria = nome),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Teclado(
                aoDigitar: digitar,
                aoVoltar: voltar,
                aoLimpar: () => voltar(tudo: true),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

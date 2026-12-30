// =====================================================================
// folha_privacidade.dart: a política de privacidade, dentro do app. O texto
// mora em docs/PRIVACIDADE.md, um lugar só, e abre sem internet.
// =====================================================================

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'componentes.dart';

const textoDaPrivacidade = 'docs/PRIVACIDADE.md';
const nomeDaPrivacidade = 'Como o Fold cuida dos seus dados';

class FolhaPrivacidade extends StatefulWidget {
  const FolhaPrivacidade({super.key});

  @override
  State<FolhaPrivacidade> createState() => _FolhaPrivacidadeState();
}

class _FolhaPrivacidadeState extends State<FolhaPrivacidade> {
  late final _texto = rootBundle.loadString(textoDaPrivacidade);

  // Só o que o arquivo usa: título, item de lista e parágrafo.
  Widget _parte(BuildContext context, String linha) {
    if (linha.startsWith('#')) {
      return Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 6),
        child: Semantics(
          header: true,
          child: Text(
            linha.replaceFirst(RegExp(r'^#+ '), ''),
            style: letra(context, linha.startsWith('# ') ? 20 : 16, peso: 800),
          ),
        ),
      );
    }
    final item = linha.startsWith('- ');
    final texto = Text(
      (item ? linha.substring(2) : linha).replaceAll('**', ''),
      style: letra(context, 15, peso: 500).copyWith(height: 1.5),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: item
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                  child: Text('•  ', style: letra(context, 15, peso: 800)),
                ),
                Expanded(child: texto),
              ],
            )
          : texto,
    );
  }

  @override
  Widget build(BuildContext context) => Folha(
    child: Column(
      children: [
        const TopoDaFolha(centro: TituloDaFolha('Privacidade')),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: FutureBuilder(
            future: _texto,
            builder: (context, foto) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final linha in (foto.data ?? '').split(RegExp(r'\r?\n')))
                  if (linha.trim().isNotEmpty) _parte(context, linha),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

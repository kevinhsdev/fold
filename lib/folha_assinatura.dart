// =====================================================================
// folha_assinatura.dart: quanto uma assinatura custa por ano, o que ela já
// cobrou, e o que fazer com ela.
// =====================================================================

import 'package:material_ui/material_ui.dart';
import 'assinaturas.dart';
import 'carteira.dart';
import 'componentes.dart';
import 'tema.dart';
import 'transacao.dart';

class FolhaAssinatura extends StatelessWidget {
  final Carteira carteira;
  final Assinatura assinatura;
  final VoidCallback aoIgnorar;
  const FolhaAssinatura(
    this.carteira,
    this.assinatura, {
    super.key,
    required this.aoIgnorar,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final a = assinatura;
    final aumento = a.aumento;
    return Folha(
      child: Column(
        children: [
          TopoDaFolha(centro: TituloDaFolha(a.ultima.descricao)),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Custa por ano',
                  textAlign: TextAlign.center,
                  style: letra(context, 14, suave: true),
                ),
                Text(
                  formatarDinheiro(a.porAno),
                  textAlign: TextAlign.center,
                  style: letra(context, 36, peso: 800),
                ),
                if (aumento != null)
                  Text(
                    'Subiu ${formatarDinheiro(aumento.quanto)} em ${nomeDoMes(aumento.mes)}: são ${formatarDinheiro(aumento.quanto * 12)} a mais por ano',
                    textAlign: TextAlign.center,
                    style: letra(context, 14, cor: cores.gasto),
                  ),
                const SizedBox(height: 16),
                for (final t in a.cobrancas.take(6))
                  LinhaDeItem(
                    icone: IconeCategoria(t.categoria, tamanho: 40),
                    titulo:
                        nomeDoMes(t.data)[0].toUpperCase() +
                        nomeDoMes(t.data).substring(1),
                    detalhe: 'Dia ${t.data.day}',
                    valor: formatarDinheiro(t.centavos),
                  ),
                const SizedBox(height: 16),
                if (!a.cadastrada) ...[
                  BotaoPrincipal(
                    'Lembrar todo mês',
                    aoTocar: () {
                      carteira.guardarFixa(a.paraFixa());
                      Navigator.pop(context);
                    },
                  ),
                  const SizedBox(height: 8),
                ],
                BotaoPrincipal(
                  'Não é assinatura',
                  discreto: true,
                  aoTocar: () {
                    Navigator.pop(context);
                    aoIgnorar();
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

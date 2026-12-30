// =====================================================================
// folha_contador.dart: escolher o período e guardar a planilha do contador.
// =====================================================================

import 'package:material_ui/material_ui.dart';
import 'carteira.dart';
import 'componentes.dart';
import 'contador.dart';
import 'copia.dart' show guardarPlanilha;
import 'folha_copia.dart' show GuardarArquivo;
import 'tema.dart';
import 'transacao.dart';

class FolhaContador extends StatefulWidget {
  final Carteira carteira;
  final GuardarArquivo guardar;
  const FolhaContador(
    this.carteira, {
    super.key,
    this.guardar = guardarPlanilha,
  });

  @override
  State<FolhaContador> createState() => _FolhaContadorState();
}

class _FolhaContadorState extends State<FolhaContador> {
  late final _hoje = relogio();
  late DateTime _de = somarMeses(mesDe(_hoje), -1);
  late DateTime _ate = _de;
  late bool _soNegocio = widget.carteira.temTrabalho;
  String? _aviso, _erro;

  void _escolher(DateTime de, DateTime ate) => setState(() {
    _de = de;
    // Quem puxa um lado para além do outro leva os dois juntos.
    _ate = ate;
    _aviso = _erro = null;
  });

  Future<void> _guardar(String texto) async {
    try {
      final aviso = await widget.guardar(nomeDaPlanilha(_de, _ate), texto);
      if (mounted) {
        setState(() {
          _aviso = aviso;
          _erro = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _erro = 'Não consegui guardar o arquivo. Tente de novo.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final carteira = widget.carteira;
    final panorama = carteira.semExemplos(
      _hoje,
      _soNegocio ? Lado.trabalho : Lado.tudo,
    );
    final n = doPeriodo(panorama, _de, _ate).length;
    final atual = mesDe(_hoje);
    final (passado, ano) = (somarMeses(atual, -1), DateTime(_hoje.year));
    final prontos = [
      ('Mês passado', passado, passado),
      ('Este ano', ano, atual),
      ('Ano passado', DateTime(_hoje.year - 1), DateTime(_hoje.year - 1, 12)),
    ];
    Widget mes(String nome, DateTime m, ValueChanged<DateTime> mudar) => Row(
      children: [
        SizedBox(width: 44, child: Text(nome, style: letra(context, 15))),
        BotaoRedondo(
          Icons.chevron_left_rounded,
          '$nome: mês anterior',
          () => mudar(somarMeses(m, -1)),
        ),
        Expanded(
          child: Text(
            '${nomeDoMes(m)} de ${m.year}',
            textAlign: TextAlign.center,
            style: letra(context, 15, peso: 700),
          ),
        ),
        BotaoRedondo(
          Icons.chevron_right_rounded,
          '$nome: próximo mês',
          () => mudar(somarMeses(m, 1)),
        ),
      ],
    );

    return Folha(
      rodape: BotaoPrincipal(
        'Guardar a planilha',
        aoTocar: () => n == 0
            ? setState(() => _erro = 'Não há lançamentos nesse período.')
            : _guardar(
                planilhaDoContador(
                  panorama,
                  _de,
                  _ate,
                  negocio: carteira.temTrabalho && !_soNegocio
                      ? carteira.nomeDoTrabalho
                      : null,
                ),
              ),
      ),
      child: Column(
        children: [
          const TopoDaFolha(centro: TituloDaFolha('Para o contador')),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Um arquivo que abre no Excel, com data, descrição, categoria e valor de cada lançamento.',
                  textAlign: TextAlign.center,
                  style: letra(
                    context,
                    14,
                    peso: 500,
                    suave: true,
                  ).copyWith(height: 1.45),
                ),
                const SizedBox(height: 16),
                if (carteira.temTrabalho) ...[
                  Alternador(
                    opcoes: ['Só ${carteira.nomeDoTrabalho}', 'Tudo'],
                    atual: _soNegocio ? 0 : 1,
                    aoMudar: (i) => setState(() {
                      _soNegocio = i == 0;
                      _aviso = _erro = null;
                    }),
                  ),
                  const SizedBox(height: 12),
                ],
                Wrap(
                  spacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final (nome, de, ate) in prontos)
                      Pilula(
                        nome,
                        aberta: _de == de && _ate == ate,
                        aoTocar: () => _escolher(de, ate),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                mes('De', _de, (m) => _escolher(m, m.isAfter(_ate) ? m : _ate)),
                mes(
                  'Até',
                  _ate,
                  (m) => _escolher(m.isBefore(_de) ? m : _de, m),
                ),
                const SizedBox(height: 8),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _erro ??
                        _aviso ??
                        (n == 1 ? '1 lançamento' : '$n lançamentos'),
                    textAlign: TextAlign.center,
                    style: letra(
                      context,
                      14,
                      peso: 700,
                      cor: _erro != null
                          ? cores.gasto
                          : _aviso != null
                          ? cores.entrada
                          : null,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Compra no cartão entra no mês em que a fatura vence. Quem abrir o arquivo consegue ler os lançamentos.',
                  textAlign: TextAlign.center,
                  style: letra(
                    context,
                    13,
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
  }
}

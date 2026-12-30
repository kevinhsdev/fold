// =====================================================================
// folha_compras.dart: as compras de uma categoria no mês, ou a busca em tudo
// o que já foi lançado. Fecha devolvendo o lançamento em que se tocou.
// =====================================================================

import 'package:material_ui/material_ui.dart';
import 'carteira.dart';
import 'componentes.dart';
import 'extrato.dart' show simplificar;
import 'transacao.dart';
import 'tema.dart';

// Todas as palavras precisam aparecer, em qualquer ordem e sem acento: no
// nome, na categoria, em quem deve ou no valor.
List<Transacao> buscar(Iterable<Transacao> lista, String texto) {
  final palavras = simplificar(texto).split(' ').where((p) => p.isNotEmpty);
  if (palavras.isEmpty) return const [];
  return [
    for (final t in lista)
      if (simplificar(
            '${t.descricao} ${t.categoria} ${t.devedor ?? ''} '
            '${formatarNumero(t.centavos)}',
          )
          case final tudo when palavras.every(tudo.contains))
        t,
  ]..sort((a, b) => b.data.compareTo(a.data));
}

class FolhaCompras extends StatefulWidget {
  final Carteira carteira;
  final String? categoria; // null: a busca
  final DateTime mes;
  const FolhaCompras(
    this.carteira, {
    super.key,
    this.categoria,
    required this.mes,
  });

  @override
  State<FolhaCompras> createState() => _FolhaComprasState();
}

class _FolhaComprasState extends State<FolhaCompras> {
  static const _maximo = 60;
  final _texto = TextEditingController();
  final _hoje = relogio();
  late final _panorama = widget.carteira.panorama(_hoje);

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final categoria = widget.categoria;
    final achadas = categoria == null
        ? buscar(widget.carteira.lista, _texto.text)
        : ([
            for (final t in _panorama.gastosDoMes(widget.mes))
              if (t.categoria == categoria) t,
          ]..sort((a, b) => b.data.compareTo(a.data)));
    // A conta fixa do futuro ainda não foi lançada: não dá para abrir.
    final lancadas = {for (final t in widget.carteira.todas) t.codigo};

    return Folha(
      child: Column(
        children: [
          TopoDaFolha(centro: TituloDaFolha(categoria ?? 'Buscar')),
          const SizedBox(height: 16),
          if (categoria == null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _texto,
                autofocus: true,
                textInputAction: TextInputAction.search,
                onChanged: (_) => setState(() {}),
                style: letra(context, 16),
                decoration: decorarCampo(cores, 'Mercado, Ana ou 32,50'),
              ),
            )
          else ...[
            Text(
              tituloDoMes(widget.mes, _hoje),
              style: letra(context, 14, suave: true),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  formatarDinheiro(_panorama.gastoDe(categoria, widget.mes)),
                  style: letra(context, 34, peso: 800),
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (achadas.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    child: Text(
                      categoria != null
                          ? 'Nenhuma compra neste mês.'
                          : _texto.text.trim().isEmpty
                          ? 'Escreva o nome, a categoria, a pessoa ou o valor.'
                          : 'Não achei nada com "${_texto.text.trim()}".',
                      textAlign: TextAlign.center,
                      style: letra(context, 14, suave: true),
                    ),
                  ),
                for (final t in achadas.take(_maximo))
                  LinhaDeItem(
                    key: ValueKey(t.codigo),
                    icone: IconeCategoria(t.categoria, tamanho: 40),
                    titulo: t.descricao,
                    detalhe: _detalhe(t),
                    linhasDoDetalhe: 2,
                    valor:
                        '${t.ehEntrada ? '+ ' : ''}${formatarDinheiro(t.centavos)}',
                    corDoValor: t.ehEntrada ? cores.entrada : null,
                    aoTocar: lancadas.contains(t.codigo)
                        ? () => Navigator.pop(context, t)
                        : null,
                  ),
                if (achadas.length > _maximo)
                  Convite(
                    'Mostrei as $_maximo mais novas de ${achadas.length}. Escreva mais uma palavra para achar as outras.',
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _detalhe(Transacao t) {
    final cartao = widget.carteira.cartoes
        .where((c) => c.codigo == t.cartao)
        .firstOrNull;
    return [
      formatarDia(t.data, _hoje),
      if (widget.categoria == null) t.categoria,
      if (t.parcela case final p?) '${p.numero} de ${p.total}',
      if (cartao != null)
        '${cartao.nome}, fatura de ${nomeDoMes(_panorama.mesQuePesa(t))}',
    ].join(' · ');
  }
}

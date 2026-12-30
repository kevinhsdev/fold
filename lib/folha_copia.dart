// =====================================================================
// folha_copia.dart: guardar uma cópia de tudo e trazer de volta. Antes de
// mudar qualquer coisa, mostra o que tem na cópia e o que ela muda aqui.
// =====================================================================

import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'avisos.dart';
import 'carteira.dart';
import 'componentes.dart';
import 'copia.dart';
import 'folha_importar.dart' show EscolherArquivo;
import 'planejamento.dart';
import 'tema.dart';
import 'transacao.dart';

typedef GuardarArquivo = Future<String?> Function(String nome, String texto);

class FolhaCopia extends StatefulWidget {
  final Carteira carteira;
  final Avisos avisos;
  final EscolherArquivo escolher;
  final GuardarArquivo guardar;
  final Copia? copia; // já escolhida, na tela de importar
  const FolhaCopia(
    this.carteira,
    this.avisos, {
    super.key,
    required this.escolher,
    this.guardar = guardarArquivo,
    this.copia,
  });

  @override
  State<FolhaCopia> createState() => _FolhaCopiaState();
}

class _FolhaCopiaState extends State<FolhaCopia> {
  late Copia? _copia = widget.copia;
  String? _aviso, _erro;
  bool _confirmarTroca = false;

  // As preferências que não moram na carteira vão junto.
  Future<String> _texto() async {
    final mapa = widget.carteira.paraCopia(relogio());
    final prefs = await SharedPreferences.getInstance();
    return jsonEncode({
      ...mapa,
      'preferencias': {
        ...mapa['preferencias'] as Map,
        'escuro': ?prefs.getBool('escuro'),
        'lancarSozinho': widget.avisos.sozinho,
      },
    });
  }

  Future<void> _guardar(String nome, String texto) async {
    try {
      final aviso = await widget.guardar(nome, texto);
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

  void _abrir(List<int> bytes) {
    final (:copia, :erro) = lerCopia(bytes);
    setState(() {
      _copia = copia;
      _confirmarTroca = false;
      _aviso = null;
      _erro = copia != null
          ? null
          : erro ?? 'Este arquivo não é uma cópia do Fold.';
    });
  }

  Future<void> _escolher() async {
    final List<int>? bytes;
    try {
      bytes = await widget.escolher();
    } catch (_) {
      if (mounted) setState(() => _erro = 'Não consegui abrir esse arquivo.');
      return;
    }
    if (bytes != null && mounted) _abrir(bytes);
  }

  Future<void> _trazer({required bool trocar}) async {
    final copia = _copia!;
    final carteira = widget.carteira;
    final navegador = Navigator.of(context);
    // Trocar tira coisas daqui: além do "Desfazer", fica uma cópia.
    if (trocar && _confirmarTroca) await carteira.guardarCopiaLocal();
    final (temaDeAntes, sozinhoDeAntes) = (
      modoDoTema.value,
      widget.avisos.sozinho,
    );
    final escuro = copia.preferencias['escuro'];
    if (trocar && escuro is bool) await escolherTema(escuro: escuro);
    if (trocar && copia.preferencias['lancarSozinho'] is bool) {
      widget.avisos.lancarSozinho(copia.preferencias['lancarSozinho'] as bool);
    }
    final volta = carteira.trazerCopia(copia, trocar: trocar);
    if (!mounted) return;
    navegador.pop();
    final avisos = widget.avisos;
    carteira.aoPoderDesfazer?.call('Cópia trazida', () {
      volta();
      if (!trocar) return;
      escolherTema(
        escuro: switch (temaDeAntes) {
          ThemeMode.system => null,
          final t => t == ThemeMode.dark,
        },
      );
      avisos.lancarSozinho(sozinhoDeAntes);
    });
  }

  @override
  Widget build(BuildContext context) => Folha(
    child: Column(
      children: [
        const TopoDaFolha(centro: TituloDaFolha('Cópia de segurança')),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: ListenableBuilder(
            listenable: widget.carteira,
            builder: (context, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _copia == null ? _inicio() : _conferir(_copia!),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _paragrafo(String texto, {Color? cor}) => Text(
    texto,
    textAlign: TextAlign.center,
    style: letra(
      context,
      14,
      peso: cor == null ? 500 : 700,
      suave: cor == null,
      cor: cor,
    ).copyWith(height: 1.45),
  );

  List<Widget> _inicio() {
    final cores = Cores.de(context);
    final carteira = widget.carteira;
    final defeito = carteira.ilegiveis.length;
    final automatica = switch (carteira.copiaLocal) {
      final texto? => lerCopia(utf8.encode(texto)).copia,
      null => null,
    };
    return [
      Text(
        'Seus dados em um arquivo só seu',
        textAlign: TextAlign.center,
        style: letra(context, 20, peso: 800),
      ),
      const SizedBox(height: 8),
      _paragrafo(
        'Leva tudo: lançamentos, cartões, contas, metas, limites, categorias e preferências. Guarde fora deste aparelho. Quem abrir o arquivo consegue ler seus gastos.',
      ),
      Semantics(
        liveRegion: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: _paragrafo(
            _erro ?? _aviso ?? '',
            cor: _erro != null ? cores.gasto : cores.entrada,
          ),
        ),
      ),
      BotaoPrincipal(
        'Guardar uma cópia',
        aoTocar: () async => _guardar(nomeDoArquivo(relogio()), await _texto()),
      ),
      const SizedBox(height: 8),
      BotaoPrincipal('Trazer uma cópia', discreto: true, aoTocar: _escolher),
      if (automatica != null) ...[
        const SizedBox(height: 20),
        _paragrafo(
          'O app guardou sozinho uma cópia em ${_quando(automatica.feitaEm)}, com ${_contar(automatica.lancamentos.length, 'lançamento', 'lançamentos')}.',
        ),
        const SizedBox(height: 8),
        BotaoPrincipal(
          'Ver essa cópia',
          discreto: true,
          aoTocar: () => _abrir(utf8.encode(carteira.copiaLocal!)),
        ),
      ],
      if (defeito > 0) ...[
        const SizedBox(height: 20),
        _paragrafo(
          '${defeito == 1 ? '1 item estava com defeito e não abriu' : '$defeito itens estavam com defeito e não abriram'}. Baixe para não perder e lance de novo à mão.',
        ),
        const SizedBox(height: 8),
        BotaoPrincipal(
          'Baixar o que não abriu',
          discreto: true,
          aoTocar: () => _guardar(
            'fold-com-defeito-${diaIso(relogio())}.json',
            jsonEncode([for (final i in carteira.ilegiveis) jsonDecode(i)]),
          ),
        ),
      ],
    ];
  }

  static String _contar(int n, String um, String varios) =>
      '$n ${n == 1 ? um : varios}';
  static String _quando(DateTime d) =>
      '${d.day} de ${nomeDoMes(d)}, às ${d.hour}h${d.minute.toString().padLeft(2, '0')}';

  List<Widget> _conferir(Copia c) {
    final cores = Cores.de(context);
    final carteira = widget.carteira;
    final (:novos, :iguais, :diferentes, :soAqui) = carteira.comparar(c);
    final contas = c.de<Fixa>().length;
    return [
      Text(
        'Cópia de ${_quando(c.feitaEm)}',
        textAlign: TextAlign.center,
        style: letra(context, 18, peso: 800),
      ),
      const SizedBox(height: 8),
      _paragrafo(
        [
          for (final (n, um, varios) in [
            (c.lancamentos.length, 'lançamento', 'lançamentos'),
            (c.de<CartaoDeCredito>().length, 'cartão', 'cartões'),
            (contas, 'conta fixa', 'contas fixas'),
            (c.de<Meta>().length, 'meta', 'metas'),
            (c.limites.length, 'limite', 'limites'),
            (c.de<CategoriaCriada>().length, 'categoria', 'categorias'),
          ])
            if (n > 0) _contar(n, um, varios),
        ].join(' · '),
      ),
      if (c.comDefeito.isNotEmpty) ...[
        const SizedBox(height: 8),
        _paragrafo(
          c.comDefeito.length == 1
              ? '1 item da cópia está com defeito e vai ficar de fora.'
              : '${c.comDefeito.length} itens da cópia estão com defeito e vão ficar de fora.',
          cor: cores.gasto,
        ),
      ],
      const SizedBox(height: 16),
      if (novos + diferentes + soAqui == 0)
        _paragrafo('Tudo o que está nela já está aqui, igual.')
      else ...[
        if (novos > 0)
          _item('${_contar(novos, 'item entra', 'itens entram')} no app'),
        if (diferentes > 0)
          _item(
            '${_contar(diferentes, 'item está', 'itens estão')} nos dois, mas diferente${diferentes == 1 ? '' : 's'}',
          ),
        if (soAqui > 0)
          _item('${_contar(soAqui, 'item existe', 'itens existem')} só aqui'),
        const SizedBox(height: 16),
        if (novos > 0) ...[
          BotaoPrincipal(
            soAqui + diferentes == 0
                ? 'Trazer tudo'
                : 'Juntar com o que está aqui',
            // App vazio: vem tudo, até o tema. Não há o que perder.
            aoTocar: () => _trazer(trocar: soAqui + diferentes + iguais == 0),
          ),
          if (soAqui + diferentes > 0) ...[
            const SizedBox(height: 6),
            _paragrafo(
              'Juntar só acrescenta: nada do que você anotou aqui sai. O saldo não soma: se o da cópia for outro, o Fold pergunta quanto você tem hoje.',
            ),
          ],
          const SizedBox(height: 8),
        ],
        if (soAqui + diferentes > 0) ...[
          if (_confirmarTroca) ...[
            Semantics(
              liveRegion: true,
              child: _paragrafo(
                '${[if (soAqui > 0) '${_contar(soAqui, 'item sai', 'itens saem')} do app', if (diferentes > 0) '${_contar(diferentes, 'item volta', 'itens voltam')} a ser como na cópia'].join(' e ')}. Toque de novo para confirmar.',
                cor: cores.gasto,
              ),
            ),
            const SizedBox(height: 8),
          ],
          BotaoPrincipal(
            _confirmarTroca ? 'Sim, trocar tudo' : 'Trocar tudo pela cópia',
            discreto: !_confirmarTroca,
            aoTocar: () => _confirmarTroca
                ? _trazer(trocar: true)
                : setState(() => _confirmarTroca = true),
          ),
        ],
      ],
      const SizedBox(height: 8),
      BotaoPrincipal(
        'Voltar',
        discreto: true,
        aoTocar: () => setState(() => _copia = null),
      ),
    ];
  }

  Widget _item(String texto) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Text(
      texto,
      textAlign: TextAlign.center,
      style: letra(context, 15, peso: 700),
    ),
  );
}

// =====================================================================
// avisos.dart: transforma a notificação do banco em lançamento.
// No Android, LeitorDeAvisos.kt guarda os avisos dos bancos, mesmo com o app
// fechado. Aqui o Fold busca, entende o texto e deixa esperando a conferência.
// Tudo acontece no aparelho. O iPhone não deixa um app ler avisos de outro.
//
// Nenhum banco publica como escreve os avisos, e eles mudam sem avisar. Por
// isso a leitura procura pistas (valor, "em", "3x") em vez de frases exatas.
// =====================================================================

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'extrato.dart';
import 'planejamento.dart';
import 'transacao.dart';

// Um gasto (ou Pix recebido) que chegou e ainda não foi lançado.
class Chegada {
  final LinhaDoExtrato linha;
  final String? banco; // chave de bancos.dart
  final int vezes;
  final bool noCartao; // false: saiu da conta (débito, Pix)
  Chegada(this.linha, {this.banco, this.vezes = 1, required this.noCartao});

  // Só dá para saber qual é o cartão se houver um único daquele banco.
  String? cartaoEm(List<CartaoDeCredito> cartoes) {
    if (!noCartao) return null;
    final doBanco = cartoes.where((c) => c.banco == banco).toList();
    return doBanco.length == 1 ? doBanco.single.codigo : null;
  }

  Map<String, dynamic> paraMapa() => {
    'codigo': linha.codigo,
    'descricao': linha.descricao,
    'centavos': linha.centavos,
    'ehEntrada': linha.ehEntrada,
    'data': linha.data.toIso8601String(),
    'banco': banco,
    'vezes': vezes,
    'noCartao': noCartao,
  };

  factory Chegada.deMapa(Map<String, dynamic> m) => Chegada(
    LinhaDoExtrato(
      m['codigo'] as String,
      m['descricao'] as String,
      m['centavos'] as int,
      DateTime.parse(m['data'] as String),
      ehEntrada: m['ehEntrada'] as bool,
    ),
    banco: m['banco'] as String?,
    vezes: m['vezes'] as int,
    noCartao: m['noCartao'] as bool,
  );
}

// ------------------------------ LEITURA ------------------------------

// Pedaço do nome do app -> banco. A mesma lista está em LeitorDeAvisos.kt.
const _apps = {
  'nu.production': 'nubank',
  'itau': 'itau',
  'bradesco': 'bradesco',
  'santander': 'santander',
  'com.bb.': 'bb',
  'caixa': 'caixa',
  'intermedium': 'inter',
  'c6bank': 'c6',
  'mercadopago': 'mercadopago',
  'picpay': 'picpay',
  'uol.ps': 'pagbank',
  'neon': 'neon',
  'btg': 'btg',
  'xp': 'xp',
  'pan': 'pan',
  'sicoob': 'sicoob',
  'sicredi': 'sicredi',
  'votorantim': 'bv',
  'magalu': 'magalu',
  'luiza': 'magalu',
  'renner': 'renner',
  'realize': 'renner',
  'atacadao': 'atacadao',
  'carrefour': 'carrefour',
};

String? bancoDoApp(String app) {
  final nome = '${app.toLowerCase()}.';
  for (final MapEntry(key: pedaco, value: banco) in _apps.entries) {
    // Nome curto só vale inteiro: "pan" não é "companhia".
    final achou = pedaco.length <= 4
        ? nome.split('.').contains(pedaco)
        : nome.contains(pedaco);
    if (achou) return banco;
  }
  return null;
}

final _naoAconteceu = RegExp(
  'negad|recusad|nao (foi )?(aprovad|autorizad|realizad|concluid)|cancelad|'
  'estorn|agendad|fatura|boleto dispon|ganhe|desconto|cashback|oferta|'
  'acima de|a partir de|ate r|parcele|emprestimo|simule|codigo',
);
final _recebeu = RegExp(
  r'(pix|transferencia|deposito|ted) recebid|receb(eu|emos) .{0,20}(pix|transferencia|deposito|ted)|recebeu r\$',
);
final _enviou = RegExp(
  r'(pix|transferencia|ted) (enviad|realizad|efetuad|feit)|enviou .{0,20}(pix|transferencia)|pagamento (realizad|efetuad|aprovad|feit|de r\$)|pagou',
);
final _comprou = RegExp(r'\bcompra\b|\bcomprou\b');

const _dinheiro =
    r'(\d{1,3}(?:\.\d{3})*,\d{2}|\d+,\d{2}|\d{1,3}(?:\.\d{3})+|\d+\.\d{2}(?!\d)|\d+)';
final _valor = RegExp('(?:R\\\$\\s*$_dinheiro|$_dinheiro\\s+reais)');
final _parcelas = RegExp(
  r'\b(?:em\s+)?(\d{1,2})\s*(?:x|vezes|parcelas)\b(?:\s+de\s+(R\$\s*[\d.,]*\d))?',
  caseSensitive: false,
);

int _centavos(String texto) => lerValor(
  RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(texto)
      ? texto.replaceAll('.', '')
      : texto,
)!;

// Devolve null quando o aviso não é de dinheiro que saiu ou entrou.
Chegada? lerAviso(String app, String titulo, String texto, DateTime quando) {
  // Do limite ou do "não reconhece?" em diante, nada é sobre a compra.
  final inteiro = '$titulo\n$texto'.replaceAll('\u00A0', ' ');
  final sobra = RegExp(
    r'(limite|saldo) (dispon|atual|restante)|n[ãa]o (te )?reconhec|n[ãa]o foi voc',
    caseSensitive: false,
  ).firstMatch(inteiro);
  final corpo =
      sobra != null && _valor.hasMatch(inteiro.substring(0, sobra.start))
      ? inteiro.substring(0, sobra.start)
      : inteiro;
  final simples = simplificar(corpo);
  if (_naoAconteceu.hasMatch(simples)) return null;
  final entrou = _recebeu.hasMatch(simples);
  final comprou = !entrou && _comprou.hasMatch(simples);
  if (!entrou && !comprou && !_enviou.hasMatch(simples)) return null;

  // "R$ 300,00 em 3x de R$ 100,00" vale 300; só "3x de R$ 100,00", também.
  final parcelas = comprou ? _parcelas.firstMatch(corpo) : null;
  final vezes = int.parse(parcelas?[1] ?? '1').clamp(1, 24);
  final semParcelas = parcelas == null
      ? corpo
      : corpo.replaceRange(parcelas.start, parcelas.end, ' ');
  final cheio = _valor.firstMatch(semParcelas);
  final daParcela = parcelas?[2] == null
      ? null
      : _valor.firstMatch(parcelas![2]!);
  final int centavos;
  if (cheio != null) {
    centavos = _centavos(cheio[1] ?? cheio[2]!);
  } else if (daParcela != null) {
    centavos = _centavos(daParcela[1]!) * vezes;
  } else {
    return null;
  }
  if (centavos == 0 || centavos > 99999999) return null;

  final banco = bancoDoApp(app);
  final nome = _quem(
    semParcelas,
    comprou
        ? 'em|no|na'
        : entrou
        ? 'de|por'
        : 'para',
  );
  return Chegada(
    LinhaDoExtrato(
      codigoDe('aviso|$app|$titulo|$texto|${quando.millisecondsSinceEpoch}'),
      nome ??
          (entrou
              ? 'Dinheiro recebido'
              : comprou
              ? 'Compra'
              : 'Pagamento'),
      centavos,
      quando,
      ehEntrada: entrou,
    ),
    banco: banco,
    vezes: centavos < vezes ? 1 : vezes,
    noCartao: comprou && !simples.contains('debito'),
  );
}

// O nome da loja ou da pessoa: o que vem depois de "em", "para" ou "de".
String? _quem(String texto, String antes) {
  final trechos = RegExp('(?<=\\s)(?:$antes)\\s+', caseSensitive: false);
  final fim = RegExp(
    r'\n|[,;!?()]|\.(?=\s|$)|\s+(?:para o|no cart|com (?:o|seu) |cart[ãa]o|final \d|dia \d|em \d|[àa]s \d|no valor|no dia|de R\$|foi |aprovad|usando|via |pelo )',
    caseSensitive: false,
  );
  final naoEhNome = RegExp(
    r'^(?:o |a |seu |sua |um |uma )?(?:cr[eé]dito|d[eé]bito|cart[ãa]o|valor|conta|pix|app|\d+[/x]|R\$|\d+ reais|transfer)',
    caseSensitive: false,
  );
  for (final t in trechos.allMatches(texto)) {
    final resto = texto.substring(t.end);
    final corte = fim.firstMatch(resto)?.start ?? resto.length;
    final nome = resto.substring(0, corte).trim();
    if (nome.isEmpty || naoEhNome.hasMatch(nome)) continue;
    return _bonito(nome.length <= 60 ? nome : nome.substring(0, 60).trim());
  }
  return null;
}

// "PADARIA BOM PAO" grita; vira "Padaria Bom Pao".
String _bonito(String nome) => nome != nome.toUpperCase()
    ? nome[0].toUpperCase() + nome.substring(1)
    : nome
          .toLowerCase()
          .split(RegExp(r'\s+'))
          .map((p) => p[0].toUpperCase() + p.substring(1))
          .join(' ');

// ----------------------------- CONFERÊNCIA ---------------------------

class ChegadaConferida {
  final Chegada chegada;
  final ItemParaImportar item;
  String? cartao;
  bool escolhido = false; // a pessoa disse de onde saiu
  ChegadaConferida(this.chegada, this.item, this.cartao);

  bool get semCartao => chegada.noCartao && cartao == null && !escolhido;
  // Dá para lançar sem perguntar nada?
  bool get certa => item.motivo == Motivo.novo && !semCartao;

  List<Transacao> transacoes() {
    final t = item.paraTransacao(cartao);
    return chegada.vezes > 1 && item.fixa == null
        ? parcelar(t, chegada.vezes)
        : [t];
  }
}

// A mesma conferência do extrato: repetidos, contas fixas e categoria.
List<ChegadaConferida> conferirChegadas(
  List<Chegada> chegadas,
  Panorama panorama,
) {
  final porCodigo = {for (final c in chegadas) c.linha.codigo: c};
  final extrato = Extrato([for (final c in chegadas) c.linha], ehCartao: false);
  return [
    for (final item in conferir(extrato, panorama))
      if (porCodigo[item.linha.codigo] case final c?)
        ChegadaConferida(
          c,
          item
            ..trabalho =
                adivinharTrabalho(
                  c.linha.descricao,
                  panorama.lista,
                  ehEntrada: c.linha.ehEntrada,
                  cartao: c.cartaoEm(panorama.cartoes),
                ) ??
                false,
          c.cartaoEm(panorama.cartoes),
        ),
  ];
}

// ------------------------------- CAIXA -------------------------------

// Guarda o que chegou e conversa com o lado Android.
class Avisos extends ChangeNotifier {
  static const _canal = MethodChannel('fold/avisos');

  final List<Chegada> _chegadas = [];
  // O que já passou por aqui, para o aviso repetido não voltar.
  final Map<String, DateTime> _vistos = {};
  bool ativo = false; // a pessoa deu o acesso às notificações?
  bool sozinho = false; // lança sem perguntar
  bool dispensado = false; // tocou em "Agora não"

  List<Chegada> get chegadas => List.unmodifiable(_chegadas);
  bool get disponivel =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> carregar() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final m = jsonDecode(prefs.getString('avisos') ?? '{}') as Map;
      sozinho = m['sozinho'] == true;
      dispensado = m['dispensado'] == true;
      _chegadas.addAll(
        (m['chegadas'] as List? ?? []).cast<Map<String, dynamic>>().map(
          Chegada.deMapa,
        ),
      );
      _vistos.addAll({
        for (final MapEntry(:key, :value)
            in (m['vistos'] as Map? ?? {}).entries)
          key as String: DateTime.parse(value as String),
      });
    } catch (_) {
      // Ilegível: segue sem a caixa. O extrato do banco ainda tem tudo.
    }
    await buscar();
  }

  // Traz o que o Android guardou enquanto o app estava fechado.
  Future<void> buscar() async {
    if (!disponivel) return notifyListeners();
    try {
      ativo = await _canal.invokeMethod<bool>('ativo') ?? false;
      final novos = await _canal.invokeListMethod<Map>('ler') ?? [];
      if (novos.isNotEmpty) {
        for (final n in novos) {
          _receber(
            n['app'] as String,
            n['titulo'] as String,
            n['texto'] as String,
            DateTime.fromMillisecondsSinceEpoch(n['quando'] as int),
          );
        }
        await _salvar();
        // Só esquece lá depois de guardar aqui.
        await _canal.invokeMethod('esquecer', novos.length);
      }
    } on PlatformException {
      ativo = false;
    } on MissingPluginException {
      ativo = false;
    }
    notifyListeners();
  }

  void _receber(String app, String titulo, String texto, DateTime quando) {
    // O banco às vezes repete o mesmo aviso em seguida. Dois cafés iguais no
    // mesmo dia têm mais de dois minutos entre eles.
    final chave = codigoDe('visto|$app|$titulo|$texto');
    final antes = _vistos[chave];
    if (antes != null && quando.difference(antes).inSeconds.abs() <= 120) {
      return;
    }
    final chegada = lerAviso(app, titulo, texto, quando);
    if (chegada == null) return;
    _vistos[chave] = quando;
    while (_vistos.length > 300) {
      _vistos.remove(_vistos.keys.first);
    }
    _chegadas.insert(0, chegada);
  }

  // Lançados ou descartados: saem da espera.
  void tirar(Iterable<String> codigos) {
    final alvos = codigos.toSet();
    _mudar(() => _chegadas.removeWhere((c) => alvos.contains(c.linha.codigo)));
  }

  // Desfazer.
  void devolver(Iterable<Chegada> itens) => _mudar(() {
    _chegadas
      ..addAll(itens)
      ..sort((a, b) => b.linha.data.compareTo(a.linha.data));
  });

  void lancarSozinho(bool v) => _mudar(() => sozinho = v);
  void dispensar() => _mudar(() => dispensado = true);

  // Abre os ajustes do Android: só lá a pessoa pode dar o acesso.
  Future<void> pedirAcesso() => _canal.invokeMethod('pedir');

  void _mudar(VoidCallback mudanca) {
    mudanca();
    notifyListeners();
    _salvar();
  }

  Future<void> _salvar() async {
    final texto = jsonEncode({
      'sozinho': sozinho,
      'dispensado': dispensado,
      'chegadas': [for (final c in _chegadas) c.paraMapa()],
      'vistos': _vistos.map((k, v) => MapEntry(k, v.toIso8601String())),
    });
    await (await SharedPreferences.getInstance()).setString('avisos', texto);
  }
}

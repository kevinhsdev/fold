// =====================================================================
// copia.dart: a cópia de segurança. Um arquivo com TUDO o que está no app:
// lançamentos, cartões, contas fixas, metas, limites, categorias, o nome do
// negócio e as preferências. Também lê, item por item, o que está salvo no
// aparelho: um item com defeito não pode esconder os outros.
// =====================================================================

import 'dart:convert';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'aparelho.dart';
import 'planejamento.dart';
import 'transacao.dart';

// Aumenta quando o formato mudar. O app abre as versões até esta.
const versaoDaCopia = 1;

// Lê o que der. O que não der vai para [comDefeito], do jeito que estava.
List<T> lerItens<T>(
  Object? itens,
  T Function(Map<String, dynamic>) ler,
  void Function(Object? item) comDefeito,
) {
  final lidos = <T>[];
  for (final item in itens is List ? itens : [?itens]) {
    try {
      final lido = ler((item as Map).cast<String, dynamic>());
      _conferir(lido);
      lidos.add(lido);
    } catch (_) {
      comDefeito(item);
    }
  }
  return lidos;
}

// Passa na leitura, mas derrubaria uma tela mais tarde: também é defeito.
void _conferir(Object? item) {
  final (String? codigo, List<int> dias) = switch (item) {
    Transacao t => (t.codigo, const []),
    CartaoDeCredito c => (c.codigo, [c.fechamento, c.vencimento]),
    Fixa f => (f.codigo, [f.dia]),
    Meta m => (m.codigo, const []),
    _ => (null, const []),
  };
  if (codigo != null && !_codigo.hasMatch(codigo) ||
      dias.any((d) => d < 1 || d > 31)) {
    throw const FormatException('item inválido');
  }
}

final _codigo = RegExp(r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$');

class Copia {
  final DateTime feitaEm;
  final List<Transacao> lancamentos;
  final List<Cadastro> cadastros;
  final Map<String, int> limites;
  final String? negocio;
  final Map<String, dynamic> preferencias;
  final List<Object?> comDefeito; // o que não deu para ler
  const Copia({
    required this.feitaEm,
    required this.lancamentos,
    required this.cadastros,
    required this.limites,
    required this.negocio,
    required this.preferencias,
    required this.comDefeito,
  });

  bool get vazia => lancamentos.isEmpty && cadastros.isEmpty && limites.isEmpty;
  List<T> de<T extends Cadastro>() => cadastros.whereType<T>().toList();

  factory Copia.deMapa(Map<String, dynamic> m) {
    final comDefeito = <Object?>[];
    List<T> parte<T>(String nome, T Function(Map<String, dynamic>) ler) =>
        lerItens(m[nome], ler, comDefeito.add);
    final limites = <String, int>{};
    for (final MapEntry(:key, :value) in (m['limites'] as Map? ?? {}).entries) {
      value is int && value > 0
          ? limites['$key'] = value
          : comDefeito.add({'limite': key, 'valor': value});
    }
    return Copia(
      feitaEm: DateTime.parse(m['feitaEm'] as String),
      lancamentos: parte('lancamentos', Transacao.deMapa),
      cadastros: [
        ...parte('cartoes', CartaoDeCredito.deMapa),
        ...parte('fixas', Fixa.deMapa),
        ...parte('metas', Meta.deMapa),
        ...parte('categorias', CategoriaCriada.deMapa),
      ],
      limites: limites,
      negocio: m['negocio'] as String?,
      preferencias: (m['preferencias'] as Map? ?? {}).cast(),
      comDefeito: comDefeito,
    );
  }
}

// Confere o arquivo antes de mexer em qualquer coisa. Os dois null: o arquivo
// é outra coisa, como um extrato.
({Copia? copia, String? erro}) lerCopia(List<int> bytes) {
  const nada = (copia: null, erro: null);
  final String texto;
  try {
    texto = utf8.decode(bytes).replaceFirst('\uFEFF', '').trimLeft();
  } on FormatException {
    return nada;
  }
  if (!texto.startsWith('{') || !texto.contains('"foldCopia"')) return nada;
  try {
    final mapa = jsonDecode(texto) as Map<String, dynamic>;
    if ((mapa['foldCopia'] as int) > versaoDaCopia) {
      return (
        copia: null,
        erro:
            'Esta cópia foi feita por um Fold mais novo. Atualize o app e tente de novo.',
      );
    }
    final copia = Copia.deMapa(mapa);
    return copia.vazia
        ? (copia: null, erro: 'Esta cópia está vazia.')
        : (copia: copia, erro: null);
  } catch (_) {
    return (
      copia: null,
      erro:
          'Este arquivo está incompleto ou estragado. Nada foi mudado. Tente outra cópia.',
    );
  }
}

// ------------------------------ ARQUIVO ------------------------------

String nomeDoArquivo(DateTime dia) => 'fold-copia-${diaIso(dia)}.json';

// O que aconteceu, para dizer à pessoa. Null: ela desistiu.
Future<String?> guardarArquivo(String nome, String texto) =>
    _guardar(nome, texto, 'Cópia', 'application/json', 'json');
Future<String?> guardarPlanilha(String nome, String texto) =>
    _guardar(nome, texto, 'Planilha', 'text/csv', 'csv');

Future<String?> _guardar(
  String nome,
  String texto,
  String oque,
  String tipo,
  String extensao,
) async {
  if (Aparelho.disponivel) {
    return await Aparelho.guardar(nome, texto, tipo) ? '$oque guardada' : null;
  }
  // O iPhone não tem a janela de salvar nesta biblioteca.
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
    await Clipboard.setData(ClipboardData(text: texto));
    return '$oque no copiar e colar. Cole em uma nota ou e-mail seu.';
  }
  final onde = await getSaveLocation(
    suggestedName: nome,
    acceptedTypeGroups: [
      XTypeGroup(label: '$oque do Fold', extensions: [extensao]),
    ],
  );
  if (onde == null) return null;
  await XFile.fromData(
    utf8.encode(texto),
    mimeType: tipo,
    name: nome,
  ).saveTo(onde.path);
  return kIsWeb
      ? '$oque baixada. Ela está na pasta de downloads.'
      : '$oque guardada';
}

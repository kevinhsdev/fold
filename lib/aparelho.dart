// =====================================================================
// aparelho.dart: a ponte com o que só o celular sabe fazer: ouvir a
// pessoa, ler a etiqueta com a câmera e mostrar o "livre hoje" na tela de
// fora (o widget). O outro lado é Aparelho.kt. No computador nada disso
// existe, e os botões somem.
// =====================================================================

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'fala.dart' show Lido;

class Aparelho {
  static const _canal = MethodChannel('fold/aparelho');

  static bool get disponivel =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  // O que a pessoa disse, ou null se ela desistiu. Quem escuta é o serviço de
  // voz do próprio celular, então o Fold nem pede acesso ao microfone.
  static Future<String?> ouvir() => _canal.invokeMethod<String>('ouvir');

  // Os textos da foto, com a altura de cada um. A leitura é feita no celular,
  // e a foto é apagada em seguida.
  static Future<List<Lido>?> lerFoto() async {
    final linhas = await _canal.invokeListMethod<Map>('fotografar');
    return linhas == null
        ? null
        : [
            for (final l in linhas)
              (
                texto: l['texto'] as String,
                altura: (l['altura'] as num).toDouble(),
              ),
          ];
  }

  // O botão tocado no widget: 'lancar', 'simular' ou 'falar'.
  static Future<String?> atalho() async {
    if (!disponivel) return null;
    try {
      return await _canal.invokeMethod<String>('atalho');
    } on MissingPluginException {
      return null;
    }
  }

  static Future<void> mostrar({
    required String valor,
    required String detalhe,
    required DateTime dia,
  }) async {
    if (!disponivel) return;
    try {
      await _canal.invokeMethod('mostrar', {
        'valor': valor,
        'detalhe': detalhe,
        'dia': '${dia.year}-${dia.month}-${dia.day}',
      });
    } on MissingPluginException {
      // Nos testes não há lado Android.
    }
  }
}

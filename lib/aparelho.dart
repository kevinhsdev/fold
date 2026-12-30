// =====================================================================
// aparelho.dart: a ponte com o que só o celular sabe fazer: ouvir a
// pessoa, ler a etiqueta com a câmera, mostrar o "livre hoje" na tela de fora
// (o widget), lembrar das contas e guardar a chave da conta. O outro lado é
// Aparelho.kt. No computador nada disso existe, e os botões somem.
// =====================================================================

import 'dart:convert';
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

  // Abre a janela do Android para escolher onde guardar o arquivo. Devolve
  // false se a pessoa desistiu.
  static Future<bool> guardar(String nome, String texto, String tipo) async =>
      await _canal.invokeMethod<bool>('guardar', {
        'nome': nome,
        'texto': texto,
        'tipo': tipo,
      }) ??
      false;

  // Abre outro app, como o WhatsApp. False: nenhum sabe abrir.
  static Future<bool> abrirLink(String link) => _simOuNao('abrirLink', link);

  // ----------------------------- LEMBRETES -----------------------------

  static Future<bool> podeAvisar() => _simOuNao('podeAvisar');
  // Mostra a pergunta do Android, se ele ainda não perguntou demais.
  static Future<bool> pedirParaAvisar() => _simOuNao('pedirParaAvisar');
  static Future<void> abrirAjustesDeAvisos() =>
      _simOuNao('abrirAjustesDeAvisos');
  // Fica no lugar de tudo o que estava agendado. Vazia: cancela.
  static Future<void> lembrar(List<Map<String, String>> lembretes) =>
      _simOuNao('lembrar', jsonEncode(lembretes));

  // -------------------------- A CHAVE DA CONTA --------------------------
  // Fica cifrada pelo cofre do Android (Keystore), fora da cópia automática
  // do Google. Falhou: devolve false ou null, e quem chamou decide.

  static Future<bool> guardarChave(String? chave) =>
      _simOuNao('guardarChave', chave);
  static Future<String?> lerChave() async {
    if (!disponivel) return null;
    try {
      return await _canal.invokeMethod<String>('lerChave');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static Future<bool> _simOuNao(String pedido, [Object? dado]) async {
    if (!disponivel) return false;
    try {
      return await _canal.invokeMethod<bool>(pedido, dado) ?? false;
    } on MissingPluginException {
      return false; // nos testes não há lado Android
    } on PlatformException {
      return false;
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

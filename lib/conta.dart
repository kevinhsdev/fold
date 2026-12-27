// =====================================================================
// conta.dart: a conta OPCIONAL e a sincronização com a API de Finanças.
// Sem conta (ou sem internet) o app funciona igual: a Carteira guarda tudo
// no aparelho, e a Conta só leva e traz as mudanças quando dá.
// =====================================================================

import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'carteira.dart';

enum EstadoDaConta { fora, enviando, emDia, semConexao, comErro, expirada }

class Conta extends ChangeNotifier {
  final Carteira carteira;
  final String api; // vazio: esta versão do app não oferece conta
  final http.Client _cliente;

  EstadoDaConta estado = EstadoDaConta.fora;
  String? email;
  String? _token;
  Timer? _espera;
  Future<void>? _emAndamento;
  bool _encerrada = false;

  Conta(this.carteira, {required this.api, http.Client? cliente})
    : _cliente = cliente ?? http.Client() {
    // Junta mudanças seguidas num envio só.
    carteira.aoMudar = () => _agendar(const Duration(milliseconds: 800));
  }

  bool get disponivel => api.isNotEmpty;
  bool get conectada => email != null;

  Future<void> carregar() async {
    if (!disponivel) return;
    final prefs = await SharedPreferences.getInstance();
    final salva = prefs.getString('conta');
    if (salva == null) return;
    final mapa = jsonDecode(salva) as Map<String, dynamic>;
    email = mapa['email'] as String;
    _token = mapa['token'] as String?;
    if (_token == null) return _mudar(EstadoDaConta.expirada);
    await sincronizar();
  }

  // Devolve a mensagem de erro, ou null se deu certo. Com nome, cria a conta.
  Future<String?> entrar(String email, String senha, {String? nome}) async {
    // Sessão vencida: só a mesma conta pode receber o que está na fila.
    if (conectada && email.trim().toLowerCase() != this.email) {
      return 'Saia da conta ${this.email} antes de usar outra.';
    }
    return _entrarCom(
      nome == null ? '/autenticacao/login' : '/autenticacao/cadastro',
      email,
      {'nome': ?nome, 'email': email, 'senha': senha},
    );
  }

  Future<String?> _entrarCom(String rota, String email, Object corpo) async {
    final (dados, erro) = await _pedir(rota, corpo);
    if (erro != null) return erro;

    // Quem só renovou a sessão já tem a fila certa; não reenvia tudo.
    if (!conectada) await carteira.conectar();
    this.email = email.trim().toLowerCase();
    _token = (dados as Map)['token'] as String;
    await _guardarSessao();
    await sincronizar();
    return null;
  }

  // Sair limpa este aparelho, então primeiro sobe o que falta. Devolve false
  // se algo ficou para trás; aí só sai se a pessoa insistir.
  Future<bool> sair({bool mesmoAssim = false}) async {
    if (!mesmoAssim) {
      await sincronizar();
      if (carteira.pendentes > 0) return false;
    }
    _token = null; // nada mais sobe a partir daqui
    _espera?.cancel();
    await carteira.desconectar();
    email = null;
    await (await SharedPreferences.getInstance()).remove('conta');
    _mudar(EstadoDaConta.fora);
    return true;
  }

  // Nunca há dois envios ao mesmo tempo: quem chama no meio espera o atual.
  Future<void> sincronizar() {
    if (_token == null) return Future.value();
    return _emAndamento ??= _sincronizar().whenComplete(
      () => _emAndamento = null,
    );
  }

  Future<void> _sincronizar() async {
    _espera?.cancel();
    _mudar(EstadoDaConta.enviando);
    try {
      do {
        final envio = carteira.prepararEnvio();
        final resposta = await _enviar('/sincronizacao', envio.corpo);
        // Fechou o app ou saiu da conta enquanto a resposta vinha.
        if (_encerrada || _token == null) return;
        if (resposta.statusCode >= 500) {
          throw http.ClientException('Servidor fora do ar');
        }
        if (resposta.statusCode == 401) {
          _token = null;
          await _guardarSessao();
          return _mudar(EstadoDaConta.expirada);
        }
        if (resposta.statusCode != 200) {
          return _mudar(EstadoDaConta.comErro);
        }
        carteira.receber(envio, _ler(resposta) as Map<String, dynamic>);
      } while (carteira.pendentes > 0);
      _mudar(EstadoDaConta.emDia);
    } catch (_) {
      if (_token == null) return;
      _mudar(EstadoDaConta.semConexao);
      _agendar(const Duration(seconds: 30));
    }
  }

  // ------------------------ CUIDAR DA CONTA --------------------------
  // Todas devolvem a mensagem de erro, ou null se deu certo.

  Future<String?> pedirCodigo(String email) async =>
      (await _pedir('/autenticacao/senha/codigo', {'email': email})).$2;

  // Com o código do e-mail, cria a senha nova e já entra.
  Future<String?> trocarSenha(String email, String codigo, String senha) =>
      _entrarCom('/autenticacao/senha', email, {
        'email': email,
        'codigo': codigo,
        'senha': senha,
      });

  // Celular perdido: só este aparelho continua conectado.
  Future<String?> sairDosOutros() async {
    final (dados, erro) = await _pedir('/conta/sair-de-todos', const {});
    if (erro != null) return erro;
    _token = (dados as Map)['token'] as String;
    await _guardarSessao();
    return null;
  }

  Future<String?> excluir(String senha) async {
    final (_, erro) = await _pedir('/conta/exclusao', {'senha': senha});
    if (erro == null) await sair(mesmoAssim: true);
    return erro;
  }

  Future<(Object?, String?)> _pedir(String rota, Object corpo) async {
    final http.Response resposta;
    try {
      resposta = await _enviar(rota, corpo);
    } catch (_) {
      return (null, 'Sem conexão com o servidor. Tente de novo.');
    }
    if (resposta.statusCode >= 300) return (null, _explicar(resposta));
    return (resposta.bodyBytes.isEmpty ? null : _ler(resposta), null);
  }

  void _agendar(Duration espera) {
    _espera?.cancel();
    if (_encerrada || _token == null) return;
    _espera = Timer(espera, sincronizar);
  }

  Future<http.Response> _enviar(String rota, Object corpo) => _cliente
      .post(
        Uri.parse('$api$rota'),
        headers: {
          'Content-Type': 'application/json',
          if (_token != null) 'Authorization': 'Bearer $_token',
        },
        body: jsonEncode(corpo),
      )
      // Servidor grátis dorme sem uso e pode passar de 1 minuto para acordar.
      .timeout(const Duration(minutes: 2));

  static Object? _ler(http.Response r) => jsonDecode(utf8.decode(r.bodyBytes));

  // A API explica o erro em português; aqui só escolhe a frase.
  static String _explicar(http.Response resposta) {
    try {
      final erro = _ler(resposta) as Map<String, dynamic>;
      final campos = erro['campos'] as Map<String, dynamic>?;
      if (campos != null && campos.isNotEmpty) {
        final MapEntry(:key, :value) = campos.entries.first;
        return '${key[0].toUpperCase()}${key.substring(1)}: $value.';
      }
      return erro['detail'] as String;
    } catch (_) {
      return 'O servidor não respondeu direito. Tente de novo.';
    }
  }

  // ponytail: o token fica no armazenamento comum do app. Antes de publicar
  // nas lojas, trocar por flutter_secure_storage.
  Future<void> _guardarSessao() async => (await SharedPreferences.getInstance())
      .setString('conta', jsonEncode({'email': email, 'token': _token}));

  void _mudar(EstadoDaConta novo) {
    if (_encerrada) return;
    estado = novo;
    notifyListeners();
  }

  @override
  void dispose() {
    _encerrada = true;
    _espera?.cancel();
    _cliente.close();
    super.dispose();
  }
}

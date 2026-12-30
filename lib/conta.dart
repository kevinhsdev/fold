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
import 'aparelho.dart';
import 'carteira.dart';

enum EstadoDaConta {
  fora,
  enviando,
  emDia,
  semConexao,
  comErro,
  expirada,
  recusado, // um item só: o resto está salvo na conta
  perguntar, // o servidor respondeu sem boa parte do que havia aqui
}

class Conta extends ChangeNotifier {
  final Carteira carteira;
  final String api; // vazio: esta versão do app não oferece conta
  final bool mandaEmail; // o servidor consegue enviar o código da senha?
  final http.Client _cliente;

  EstadoDaConta estado = EstadoDaConta.fora;
  String? email;
  String? _token;
  String? _id; // muda se a conta for apagada e criada de novo
  // A resposta que apagaria muita coisa daqui, à espera da pessoa.
  ({Envio envio, Map<String, dynamic> dados, int somem})? _suspeita;
  int get somem => _suspeita?.somem ?? 0;
  Timer? _espera;
  Future<void>? _emAndamento;
  bool _encerrada = false;
  final Future<void> Function()? aoSair; // o que não mora na carteira

  Conta(
    this.carteira, {
    required this.api,
    this.mandaEmail = false,
    this.aoSair,
    http.Client? cliente,
  }) : _cliente = cliente ?? http.Client() {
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
    // A chave que a 3.2 deixou no armazenamento comum vai para o cofre.
    if (await _lerSessao(salva) && Aparelho.disponivel) await _guardarSessao();
    if (_token == null) return _mudar(EstadoDaConta.expirada);
    await sincronizar();
  }

  // Devolve se a chave ainda estava fora do cofre. Se o cofre não abrir (um
  // celular novo, por exemplo), pede a senha de novo, e os dados ficam aqui.
  Future<bool> _lerSessao(String salva) async {
    final mapa = jsonDecode(salva) as Map<String, dynamic>;
    final solta = mapa['token'] as String?;
    final chave =
        solta ?? (mapa['cofre'] == true ? await Aparelho.lerChave() : null);
    email = mapa['email'] as String;
    _token = chave;
    _id = mapa['id'] as String?;
    return solta != null;
  }

  // A outra aba entrou, saiu ou renovou a sessão. Quem envia é ela.
  Future<void> recarregar() async {
    if (!disponivel) return;
    final prefs = await SharedPreferences.getInstance();
    final salva = prefs.getString('conta');
    final antes = (email, _token);
    if (salva == null) {
      email = _token = _id = _suspeita = null;
      _espera?.cancel();
      if (antes.$1 != null) _mudar(EstadoDaConta.fora);
      return;
    }
    await _lerSessao(salva);
    if (antes == (email, _token)) return;
    _mudar(_token == null ? EstadoDaConta.expirada : EstadoDaConta.emDia);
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
      if (carteira.pendentes > 0 || _suspeita != null) return false;
    }
    _suspeita = _id = null;
    _token = null; // nada mais sobe a partir daqui
    _espera?.cancel();
    await carteira.desconectar();
    // Sem esperar: o Android demorar não pode prender ninguém na conta.
    unawaited(aoSair?.call());
    email = null;
    await (await SharedPreferences.getInstance()).remove('conta');
    await Aparelho.guardarChave(null);
    _mudar(EstadoDaConta.fora);
    return true;
  }

  // Nunca há dois envios ao mesmo tempo: quem chama no meio espera o atual.
  Future<void> sincronizar() {
    // Enquanto ela não responder, nada vai nem vem.
    if (_token == null || _suspeita != null) return Future.value();
    return _emAndamento ??= _sincronizar().whenComplete(
      () => _emAndamento = null,
    );
  }

  Future<void> _sincronizar() async {
    _espera?.cancel();
    _mudar(EstadoDaConta.enviando);
    try {
      // Primeiro vê como está lá, para juntar o que mudou nos dois lados.
      if (carteira.precisaJuntar &&
          !await _subir(carteira.prepararEnvio(so: const {}))) {
        return;
      }
      do {
        if (!await _subir(carteira.prepararEnvio())) return;
      } while (carteira.temParaEnviar);
      _mudar(
        carteira.recusados.isEmpty
            ? EstadoDaConta.emDia
            : EstadoDaConta.recusado,
      );
    } catch (_) {
      if (_token == null) return;
      _mudar(EstadoDaConta.semConexao);
      _agendar(const Duration(seconds: 30));
    }
  }

  // Devolve false se é para parar aqui.
  Future<bool> _subir(Envio envio, [int tentativa = 1]) async {
    final resposta = await _enviar('/sincronizacao', envio.corpo);
    // Fechou o app ou saiu da conta enquanto a resposta vinha.
    if (_encerrada || _token == null) return false;
    switch (resposta.statusCode) {
      case 200:
        return _aplicar(envio, _ler(resposta) as Map<String, dynamic>);
      case 401:
        _token = null;
        await _guardarSessao();
        _mudar(EstadoDaConta.expirada);
        return false;
      // Dois aparelhos gravaram no mesmo instante: é só mandar de novo.
      case 409 when tentativa < 4:
        await Future<void>.delayed(Duration(milliseconds: 300 * tentativa));
        return _subir(envio, tentativa + 1);
      case 400 || 413 || 422 when envio.chaves.isNotEmpty:
        return _isolar(envio, resposta);
      case >= 500:
        throw http.ClientException('Servidor fora do ar');
      default:
        _mudar(EstadoDaConta.comErro);
        _agendar(const Duration(minutes: 5));
        return false;
    }
  }

  // Um item fora das regras derruba o lote inteiro. Divide ao meio até achar
  // qual é: ele fica só neste aparelho, com o motivo, e o resto sobe.
  Future<bool> _isolar(Envio envio, http.Response resposta) async {
    final chaves = envio.chaves;
    if (chaves.length == 1) {
      carteira.recusar(envio, _explicar(resposta));
      return true;
    }
    final meio = chaves.length ~/ 2;
    for (final parte in [chaves.take(meio), chaves.skip(meio)]) {
      final menor = carteira.prepararEnvio(so: parte.toSet());
      if (menor.chaves.isNotEmpty && !await _subir(menor)) return false;
    }
    return true;
  }

  Future<bool> _aplicar(Envio envio, Map<String, dynamic> dados) async {
    // Resposta pela metade não é "a conta está vazia".
    if (dados['lancamentos'] is! List) {
      throw const FormatException('Resposta sem os lançamentos');
    }
    final id = dados['conta'] as String?;
    final somem = carteira.sumiriam(
      dados,
      outraConta: _id != null && id != null && id != _id,
    );
    if (somem > 0) {
      _suspeita = (envio: envio, dados: dados, somem: somem);
      _mudar(EstadoDaConta.perguntar);
      return false;
    }
    await _lembrarConta(id);
    carteira.receber(envio, dados);
    return true;
  }

  Future<void> _lembrarConta(String? id) async {
    if (id == null || id == _id) return;
    _id = id;
    await _guardarSessao();
  }

  // Manter: o que falta lá sobe de novo. Senão, o aparelho fica igual à conta,
  // e o que sai daqui fica numa cópia.
  Future<void> responder({required bool manter}) async {
    final suspeita = _suspeita;
    if (suspeita == null) return;
    final (:envio, :dados, somem: _) = suspeita;
    manter ? carteira.reenviar(dados) : await carteira.guardarCopiaLocal();
    _suspeita = null;
    await _lembrarConta(dados['conta'] as String?);
    carteira.receber(envio, dados);
    await sincronizar();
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
        // "guardar[3].descricao": só o fim interessa à pessoa.
        final campo = key.split('.').last;
        return '${campo[0].toUpperCase()}${campo.substring(1)}: $value.';
      }
      return erro['detail'] as String;
    } catch (_) {
      return 'O servidor não respondeu direito. Tente de novo.';
    }
  }

  // No Android a chave fica no cofre do aparelho, e só sai do lugar antigo
  // depois de o cofre confirmar. Se ele falhar, ou no site, fica onde sempre
  // ficou: melhor do que desconectar a pessoa.
  Future<void> _guardarSessao() async {
    final chave = _token;
    final noCofre = await Aparelho.guardarChave(chave) && chave != null;
    await (await SharedPreferences.getInstance()).setString(
      'conta',
      jsonEncode({
        'email': email,
        'token': noCofre ? null : chave,
        if (noCofre) 'cofre': true,
        'id': ?_id,
      }),
    );
  }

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

// A sincronização contra um servidor de mentira que se comporta como a API:
// guarda por código, apaga por código e devolve tudo o que a conta tem.

import 'dart:convert';
import 'package:controle_gastos/carteira.dart';
import 'package:controle_gastos/conta.dart';
import 'package:controle_gastos/planejamento.dart';
import 'package:controle_gastos/transacao.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Servidor {
  final itens = <String, Map<String, dynamic>>{};
  final limites = <String, Object?>{};
  final recebidos = <Map<String, dynamic>>[];
  int? falhar; // código de erro; 0 é cair DEPOIS de gravar
  bool vencido = false;
  Future<void> Function()? antesDeResponder;

  final categorias = <Object?, Map>{};
  final cadastros = <String, Map<Object?, Map>>{
    'cartoes': {},
    'fixas': {},
    'metas': {},
  };

  late final cliente = MockClient((pedido) async {
    http.Response json(Object corpo, [int codigo = 200]) =>
        http.Response.bytes(utf8.encode(jsonEncode(corpo)), codigo);
    final corpo = jsonDecode(pedido.body) as Map<String, dynamic>;
    if (pedido.url.path.startsWith('/autenticacao')) {
      if (corpo['senha'] != 'segredo123') {
        return json({'detail': 'E-mail ou senha incorretos.'}, 401);
      }
      vencido = false;
      return json({'token': 'abc', 'expiraEm': '2027-01-01T00:00:00Z'});
    }
    if (falhar != null && falhar != 0) return json({}, falhar!);
    if (vencido || pedido.headers['Authorization'] != 'Bearer abc') {
      return json({}, 401);
    }
    recebidos.add(corpo);
    for (final codigo in corpo['apagar'] as List) {
      itens.remove(codigo);
    }
    for (final l in (corpo['guardar'] as List).cast<Map<String, dynamic>>()) {
      itens[l['codigo'] as String] = l;
    }
    for (final l in (corpo['limites'] as List).cast<Map>()) {
      limites[l['categoria'] as String] = l['valor'];
    }
    for (final nome in cadastros.keys) {
      final mudancas = corpo[nome] as Map;
      for (final codigo in mudancas['apagar'] as List) {
        cadastros[nome]!.remove(codigo);
      }
      for (final item in (mudancas['guardar'] as List).cast<Map>()) {
        cadastros[nome]![item['codigo']] = item;
      }
    }
    for (final c in (corpo['categorias'] as List).cast<Map>()) {
      c['icone'] == null
          ? categorias.remove(c['nome'])
          : categorias[c['nome']] = c;
    }
    if (falhar == 0) throw http.ClientException('caiu');
    final resposta = json({
      'lancamentos': itens.values.toList(),
      'categorias': categorias.values.toList(),
      for (final e in cadastros.entries) e.key: e.value.values.toList(),
      'limites': [
        for (final e in limites.entries)
          if (e.value != null) {'categoria': e.key, 'valor': e.value},
      ],
    });
    await antesDeResponder?.call();
    return resposta;
  });
}

Transacao gasto(String nome, {bool exemplo = false}) => Transacao(
  descricao: nome,
  centavos: 1999,
  ehEntrada: false,
  categoria: 'Lazer',
  data: DateTime(2026, 12, 20, 15, 30),
  exemplo: exemplo,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Servidor servidor;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    servidor = Servidor();
  });

  (Carteira, Conta) aparelho() {
    final carteira = Carteira();
    final conta = Conta(
      carteira,
      api: 'http://teste',
      cliente: servidor.cliente,
    );
    addTearDown(conta.dispose);
    return (carteira, conta);
  }

  Future<void> entrar(Conta conta) async =>
      expect(await conta.entrar('Kevin@Teste.com', 'segredo123'), null);

  List<String> nomes(Carteira c) => c.lista.map((t) => t.descricao).toList();

  test('ao entrar, sobe o que já existia, menos os exemplos', () async {
    final (carteira, conta) = aparelho();
    carteira.guardarTodos([gasto('Meu'), gasto('Fictício', exemplo: true)]);
    expect(carteira.pendentes, 0); // sem conta não há fila
    await entrar(conta);
    expect(servidor.itens.values.single['descricao'], 'Meu');
    expect(servidor.itens.values.single['valor'], 19.99);
    expect(servidor.itens.values.single['data'], '2026-12-20');
    expect(nomes(carteira), ['Meu']);
    expect(carteira.lista.single.data.hour, 15); // não perde a ordem do dia
    expect(conta.estado, EstadoDaConta.emDia);
  });

  test('dois aparelhos: criar, editar e apagar chegam no outro', () async {
    final (celular, contaDoCelular) = aparelho();
    final (pc, contaDoPc) = aparelho();
    await entrar(contaDoCelular);
    await entrar(contaDoPc);
    celular.guardarTodos([gasto('Cinema'), gasto('Pizza')]);
    celular.definirLimite('Lazer', 20000);
    await contaDoCelular.sincronizar();
    await contaDoPc.sincronizar();
    expect(nomes(pc)..sort(), ['Cinema', 'Pizza']);
    expect(pc.limites, {'Lazer': 20000});

    pc.apagarTodos(pc.lista.where((t) => t.descricao == 'Pizza'));
    pc.definirLimite('Lazer', null);
    await contaDoPc.sincronizar();
    await contaDoCelular.sincronizar();
    expect(nomes(celular), ['Cinema']);
    expect(celular.limites, isEmpty);
  });

  test('a resposta se perdeu no caminho: reenviar não duplica', () async {
    final (carteira, conta) = aparelho();
    await entrar(conta);
    servidor.falhar = 0;
    carteira.guardarTodos([gasto('Pão')]);
    await conta.sincronizar();
    expect(conta.estado, EstadoDaConta.semConexao);
    expect(carteira.pendentes, 1);
    servidor.falhar = null;
    await conta.sincronizar();
    expect(servidor.itens, hasLength(1));
    expect(nomes(carteira), ['Pão']);
    expect(carteira.pendentes, 0);
  });

  test('o que muda durante o envio não se perde', () async {
    final (carteira, conta) = aparelho();
    await entrar(conta);
    carteira.guardarTodos([gasto('Primeiro')]);
    servidor.antesDeResponder = () async {
      servidor.antesDeResponder = null;
      final t = carteira.lista.single;
      carteira.guardarTodos([
        Transacao(
          id: t.id,
          codigo: t.codigo,
          descricao: 'Corrigido',
          centavos: 500,
          ehEntrada: false,
          categoria: 'Lazer',
          data: t.data,
        ),
        gasto('Segundo'),
      ]);
    };
    await conta.sincronizar();
    expect(nomes(carteira)..sort(), ['Corrigido', 'Segundo']);
    expect(servidor.itens.values.map((i) => i['descricao']).toList()..sort(), [
      'Corrigido',
      'Segundo',
    ]);
  });

  test('a fila sobrevive a fechar o app sem internet', () async {
    final (carteira, conta) = aparelho();
    await entrar(conta);
    servidor.falhar = 503;
    carteira.guardarTodos([gasto('Offline')]);
    await conta.sincronizar();
    await pumpEventQueue();

    servidor.falhar = null;
    final (reaberta, contaReaberta) = aparelho();
    await reaberta.carregar();
    expect(reaberta.pendentes, 1);
    await contaReaberta.carregar();
    expect(contaReaberta.email, 'kevin@teste.com');
    expect(servidor.itens.values.single['descricao'], 'Offline');
    expect(reaberta.pendentes, 0);
  });

  test('sessão vencida guarda a fila e só aceita a mesma conta', () async {
    final (carteira, conta) = aparelho();
    await entrar(conta);
    servidor.vencido = true;
    carteira.guardarTodos([gasto('Espera')]);
    await conta.sincronizar();
    expect(conta.estado, EstadoDaConta.expirada);
    expect(await conta.entrar('outra@teste.com', 'segredo123'), isNotNull);
    expect(servidor.itens, isEmpty);
    await entrar(conta);
    expect(servidor.itens, hasLength(1));
  });

  test('sair só limpa o aparelho com tudo salvo, ou se insistir', () async {
    final (carteira, conta) = aparelho();
    await entrar(conta);
    servidor.falhar = 503;
    carteira.guardarTodos([gasto('Não subiu')]);
    expect(await conta.sair(), false);
    expect(carteira.lista, hasLength(1));
    servidor.falhar = null;
    expect(await conta.sair(), true);
    expect(servidor.itens, hasLength(1));
    expect(carteira.lista, isEmpty);
    expect(conta.conectada, false);
    expect((await SharedPreferences.getInstance()).containsKey('conta'), false);
  });

  test('mostra o erro da API e continua sem conta', () async {
    final (carteira, conta) = aparelho();
    carteira.guardarTodos([gasto('Meu')]);
    expect(
      await conta.entrar('a@b.com', 'errada'),
      'E-mail ou senha incorretos.',
    );
    expect(conta.conectada, false);
    expect(nomes(carteira), ['Meu']);
  });

  test(
    'cartão, conta fixa, meta e categoria chegam no outro aparelho',
    () async {
      final (a, contaA) = aparelho();
      final cartao = CartaoDeCredito(
        nome: 'Roxo',
        fechamento: 3,
        vencimento: 10,
      );
      final meta = Meta(nome: 'Viagem', alvo: 200000);
      a.guardarCartao(cartao); // antes de ter conta: sobe junto
      await entrar(contaA);
      a.guardarMeta(meta);
      a.criarCategoria(CategoriaCriada('Pets', 'pets', ehEntrada: false));
      await contaA.sincronizar();

      final (b, contaB) = aparelho();
      await entrar(contaB);
      expect(b.cartoes.single.nome, 'Roxo');
      expect(b.metas.single.alvo, 200000);
      expect(b.categorias(entrada: false), contains('Pets'));

      a.guardarMeta(meta.com(guardado: 5000));
      a.apagarCartao(cartao);
      a.apagarCategoria(a.categoriasCriadas.single);
      await contaA.sincronizar();
      await contaB.sincronizar();
      expect(b.metas.single.guardado, 5000);
      expect(b.cartoes, isEmpty);
      expect(b.categorias(entrada: false), isNot(contains('Pets')));
      expect(a.pendentes + b.pendentes, 0);
    },
  );

  test('conta automática entra uma vez só, mesmo em dois aparelhos', () async {
    final mes = mesDe(DateTime.now());
    final (a, contaA) = aparelho();
    a.guardarFixa(
      Fixa(
        descricao: 'Internet',
        categoria: 'Moradia',
        centavos: 9900,
        dia: 1,
        ehEntrada: false,
        inicio: somarMeses(mes, -1),
        automatica: true,
      ),
    );
    expect(nomes(a), ['Internet', 'Internet']); // mês passado e este
    await entrar(contaA);
    final (b, contaB) = aparelho();
    await entrar(contaB);
    expect(b.lista, hasLength(2));
    expect(servidor.itens, hasLength(2));

    // Apagar quer dizer "este mês não teve": ela não pode voltar sozinha.
    final deste = b.lista.first;
    b.apagarTodos([deste]);
    await contaB.sincronizar();
    await contaA.sincronizar();
    expect(a.lista, hasLength(1));
    b.restaurar([deste]);
    await contaB.sincronizar();
    await contaA.sincronizar();
    expect(a.lista, hasLength(2));
    expect(a.fixas.single.pulados, isEmpty);
  });

  test('mais de 500 lançamentos vão em lotes', () async {
    final (carteira, conta) = aparelho();
    carteira.guardarTodos([for (var i = 0; i < 1100; i++) gasto('n$i')]);
    await entrar(conta);
    expect(servidor.recebidos.map((r) => (r['guardar'] as List).length), [
      500,
      500,
      100,
    ]);
    expect(servidor.itens, hasLength(1100));
    expect(carteira.lista, hasLength(1100));
  });
}

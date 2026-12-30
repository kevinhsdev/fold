// Etapa 2: nada do que está guardado some calado. Dados inventados; o dia é
// fixo, 29/12/2026.

import 'dart:convert';
import 'package:controle_gastos/abas.dart';
import 'package:controle_gastos/avisos.dart';
import 'package:controle_gastos/carteira.dart';
import 'package:controle_gastos/componentes.dart';
import 'package:controle_gastos/conta.dart';
import 'package:controle_gastos/copia.dart';
import 'package:controle_gastos/extrato.dart';
import 'package:controle_gastos/folha_copia.dart';
import 'package:controle_gastos/planejamento.dart';
import 'package:controle_gastos/plano.dart';
import 'package:controle_gastos/tema.dart';
import 'package:controle_gastos/transacao.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_test.dart' show abrir, ajuste, botao, salvos, tocar;
import 'conta_test.dart' show Servidor;
import 'numeros_certos_test.dart' show cartao, gasto, guardado, hoje;

Future<void> respirar() =>
    Future<void>.delayed(const Duration(milliseconds: 5));

List<String> nomes(Carteira c) =>
    (c.lista.map((t) => t.descricao).toList()..sort());

Fixa fixa(
  String nome,
  int reais, {
  bool automatica = false,
  int dia = 5,
  bool trabalho = false,
}) => Fixa(
  descricao: nome,
  categoria: 'Moradia',
  centavos: reais * 100,
  dia: dia,
  ehEntrada: false,
  inicio: DateTime(2026, 12),
  automatica: automatica,
  trabalho: trabalho,
);

// Uma carteira com um pouco de cada coisa.
Carteira cheia() {
  final azul = cartao('Azul', banco: 'nubank', pagas: {DateTime(2026, 11)});
  final c = Carteira()
    ..guardarCartao(azul)
    ..guardarFixa(fixa('Aluguel', 1200))
    ..guardarFixa(fixa('Sala', 700, trabalho: true))
    ..guardarMeta(Meta(nome: 'Reserva', alvo: 500000, guardado: 12345))
    ..criarCategoria(CategoriaCriada('Costura', 'loja', ehEntrada: false))
    ..separarTrabalho('Ateliê')
    ..definirLimite('Mercado', 80000)
    ..guardarTodos([
      gasto('Mercado', 230),
      gasto('Tênis', 300, cartao: azul.codigo, em: DateTime(2026, 12, 2)),
      gasto('Encomenda', 900, entrada: true, trabalho: true),
      gasto('Saldo inicial', 50, em: DateTime(2026, 11, 30, 12)),
    ])
    ..ignorarAssinatura('streaming')
    ..conhecer('00000000-0000-4000-8000-000000000001');
  return c;
}

List<int> arquivoDe(Carteira c, [Map<String, Object?> troca = const {}]) =>
    utf8.encode(jsonEncode({...c.paraCopia(hoje), ...troca}));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final fonte = FontLoader('Manrope');
    for (final peso in ['Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
      fonte.addFont(rootBundle.load('assets/fonts/Manrope-$peso.ttf'));
    }
    await fonte.load();
  });
  setUp(() {
    relogio = () => hoje;
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() => relogio = DateTime.now);

  group('cópia de segurança (C3)', () {
    test('guardar e trazer num aparelho vazio dá exatamente o mesmo', () {
      final c = cheia();
      final (:copia, :erro) = lerCopia(arquivoDe(c));
      expect(erro, isNull);
      expect(copia!.comDefeito, isEmpty);
      final novo = Carteira()..trazerCopia(copia, trocar: true);
      Map<String, dynamic> semId(Carteira c) {
        final m = jsonDecode(jsonEncode(c.paraCopia(hoje))) as Map;
        final itens = (m['lancamentos'] as List).cast<Map>();
        for (final t in itens) {
          t.remove('id');
        }
        itens.sort((a, b) => '${a['codigo']}'.compareTo('${b['codigo']}'));
        return m.cast();
      }

      expect(semId(novo), semId(c));
      expect(novo.todas, hasLength(c.todas.length));
      expect(novo.comparar(copia), (
        novos: 0,
        iguais: 11,
        diferentes: 0,
        soAqui: 0,
      ));
    });

    test('juntar só acrescenta; trocar tira o resto; os dois desfazem', () {
      final c = cheia();
      final copia = lerCopia(arquivoDe(c)).copia!;
      final outro = Carteira()..guardarTodos([gasto('Só aqui', 10)]);
      final antes = nomes(outro);
      final volta = outro.trazerCopia(copia, trocar: false);
      expect(nomes(outro), contains('Só aqui'));
      expect(outro.todas, hasLength(c.todas.length + 1));
      volta();
      expect(nomes(outro), antes);
      expect(outro.cartoes, isEmpty);
      expect(outro.temTrabalho, isFalse);

      expect(outro.comparar(copia).soAqui, 1);
      final outraVolta = outro.trazerCopia(copia, trocar: true);
      expect(outro.todas.map((t) => t.descricao), isNot(contains('Só aqui')));
      outraVolta();
      expect(nomes(outro), antes);
      expect(outro.metas, isEmpty);
    });

    test('juntar não muda o que está diferente aqui', () {
      final c = cheia();
      final copia = lerCopia(arquivoDe(c)).copia!;
      final mercado = c.todas.firstWhere((t) => t.descricao == 'Mercado');
      c.guardarTodos([
        mercado.com({'centavos': 99900}),
      ]);
      int valor() =>
          c.todas.firstWhere((t) => t.codigo == mercado.codigo).centavos;
      final depois = valor();
      expect(c.comparar(copia).diferentes, depois == 23000 ? 0 : 1);
      c.trazerCopia(copia, trocar: false);
      expect(valor(), depois);
      c.trazerCopia(copia, trocar: true);
      expect(valor(), 23000);
    });

    test('o arquivo é conferido antes de mexer em qualquer coisa', () {
      final bom = arquivoDe(cheia());
      expect(
        lerCopia(bom.sublist(0, bom.length ~/ 2)).erro,
        contains('incompleto'),
      );
      expect(
        lerCopia(arquivoDe(cheia(), {'foldCopia': versaoDaCopia + 1})).erro,
        contains('mais novo'),
      );
      expect(lerCopia(arquivoDe(Carteira())).erro, contains('vazia'));
      expect(lerCopia(utf8.encode('Data;Valor\n01/12/2026;10')), (
        copia: null,
        erro: null,
      ));
    });

    test('um item estragado fica de fora e é contado', () {
      final mapa = cheia().paraCopia(hoje);
      (mapa['lancamentos'] as List).add({'descricao': 'sem data'});
      final copia = lerCopia(utf8.encode(jsonEncode(mapa))).copia!;
      expect(copia.lancamentos, hasLength(4));
      expect(copia.comDefeito, hasLength(1));
    });

    testWidgets('na tela: mostra o que muda e confirma antes de tirar', (
      t,
    ) async {
      final copia = arquivoDe(cheia());
      final carteira = Carteira()..guardarTodos([gasto('Só aqui', 10)]);
      final avisos = Avisos();
      String? salvo;
      await t.pumpWidget(
        MaterialApp(
          theme: criarTema(Brightness.light),
          home: Scaffold(
            body: FolhaCopia(
              carteira,
              avisos,
              escolher: () async => copia,
              guardar: (nome, texto) async {
                salvo = texto;
                return 'Cópia guardada';
              },
            ),
          ),
        ),
      );
      await tocar(t, botao('Guardar uma cópia'));
      expect(find.text('Cópia guardada'), findsOneWidget);
      expect(lerCopia(utf8.encode(salvo!)).copia!.lancamentos, hasLength(1));

      await tocar(t, botao('Trazer uma cópia'));
      expect(find.text('1 item existe só aqui'), findsOneWidget);
      expect(carteira.todas, hasLength(1)); // nada mudou ainda
      await tocar(t, botao('Trocar tudo pela cópia'));
      expect(carteira.todas, hasLength(1)); // falta confirmar
      expect(find.textContaining('1 item sai do app'), findsOneWidget);
      await tocar(t, botao('Sim, trocar tudo'));
      expect(carteira.todas, hasLength(4));
      // E o que saiu ficou numa cópia.
      expect(
        lerCopia(
          utf8.encode(carteira.copiaLocal!),
        ).copia!.lancamentos.single.descricao,
        'Só aqui',
      );
    });

    testWidgets('no app: trazer pela tela de importar, com Desfazer', (
      t,
    ) async {
      addTearDown(() => modoDoTema.value = ThemeMode.system);
      final mapa = cheia().paraCopia(hoje);
      (mapa['preferencias'] as Map)['escuro'] = true;
      final copia = utf8.encode(jsonEncode(mapa));
      await t.idle(); // a de apoio acaba de salvar antes de o app abrir
      await abrir(t, arquivo: copia);
      await ajuste(t, 'Importar extrato ou planilha');
      await tocar(t, botao('Escolher arquivo'));
      expect(find.text('Cópia de segurança'), findsOneWidget);
      expect(modoDoTema.value, isNot(ThemeMode.dark));
      await tocar(t, botao('Trazer tudo'));
      expect(modoDoTema.value, ThemeMode.dark); // as preferências também
      expect(await salvos(), hasLength(4));
      await tocar(t, find.text('Desfazer'));
      expect(await salvos(), isEmpty);
    });
  });

  group('item com defeito (A7)', () {
    test('1 ruim entre 30 bons não esconde os outros', () async {
      final itens = [
        for (var i = 0; i < 30; i++) gasto('Item $i', 10).paraMapa(),
      ];
      SharedPreferences.setMockInitialValues({
        'transacoes': jsonEncode([
          ...itens.take(15),
          {'descricao': 'quebrado', 'data': 'ontem'},
          ...itens.skip(15),
        ]),
      });
      final c = Carteira();
      await c.carregar();
      expect(c.lista, hasLength(30));
      expect(c.ilegiveis.single, contains('quebrado'));
      expect(c.avisarDefeito, isTrue);
      await c.viuDefeito();

      final denovo = Carteira();
      await denovo.carregar();
      expect(denovo.avisarDefeito, isFalse);
      expect(denovo.ilegiveis, hasLength(1)); // ainda dá para baixar
    });

    test('o que a 3.2 separou inteiro volta como cópia', () async {
      SharedPreferences.setMockInitialValues({
        'transacoes_ilegivel': jsonEncode([
          gasto('Bom', 10).paraMapa(),
          {'descricao': 'quebrado'},
        ]),
      });
      final c = Carteira();
      await c.carregar();
      expect(c.avisarDefeito, isTrue);
      final copia = lerCopia(utf8.encode(c.copiaLocal!)).copia!;
      expect(copia.lancamentos.single.descricao, 'Bom');
      expect(copia.comDefeito, hasLength(1));
    });

    test('dados inteiros da 3.2 abrem sem perda', () async {
      final azul = cartao('Azul');
      final antigos = guardado(
        lancamentos: [
          gasto('A', 10),
          gasto('B', 20, cartao: azul.codigo),
        ],
        cartoes: [azul],
        fixas: [fixa('Aluguel', 900)],
        limites: {'Mercado': 5000},
      );
      SharedPreferences.setMockInitialValues(antigos);
      final c = Carteira();
      await c.carregar();
      expect(nomes(c), ['A', 'B']);
      expect(c.cartoes.single.nome, 'Azul');
      expect(c.todasFixas.single.descricao, 'Aluguel');
      expect(c.limites, {'Mercado': 5000});
      expect(c.avisarDefeito, isFalse);
    });
  });

  group('com a conta', () {
    late Servidor servidor;
    setUp(() => servidor = Servidor());

    // Regras que a API de verdade tem e o servidor de mentira não.
    http.Client comRegras({int conflitos = 0}) {
      var faltam = conflitos;
      return MockClient((pedido) async {
        if (pedido.url.path.startsWith('/sincronizacao')) {
          if (faltam-- > 0) return http.Response('{}', 409);
          final corpo = jsonDecode(pedido.body) as Map;
          final ruim =
              (corpo['guardar'] as List).any(
                (l) => (l as Map)['descricao'] == 'RUIM',
              ) ||
              ((corpo['cartoes'] as Map)['guardar'] as List).any(
                (c) =>
                    (c as Map)['nome'] == 'RUIM' ||
                    (c['nome'] as String).length > 40,
              );
          if (ruim) {
            return http.Response(
              '{"campos":{"guardar[0].descricao":"nao pode"}}',
              400,
            );
          }
        }
        final r = http.Request(pedido.method, pedido.url)
          ..headers.addAll(pedido.headers)
          ..bodyBytes = pedido.bodyBytes;
        return http.Response.fromStream(await servidor.cliente.send(r));
      });
    }

    (Carteira, Conta) aparelho([http.Client? cliente]) {
      final carteira = Carteira();
      final conta = Conta(
        carteira,
        api: 'http://teste',
        cliente: cliente ?? servidor.cliente,
      );
      addTearDown(conta.dispose);
      return (carteira, conta);
    }

    Future<void> entrar(Conta conta) async =>
        expect(await conta.entrar('ana@teste.com', 'segredo123'), isNull);

    test('servidor vazio: pergunta; manter sobe tudo de novo (C4)', () async {
      final (c, conta) = aparelho();
      c.guardarTodos([gasto('A', 1), gasto('B', 2)]);
      c.guardarCartao(cartao('Azul'));
      await entrar(conta);
      servidor.itens.clear();
      servidor.cadastros['cartoes']!.clear();
      await conta.sincronizar();
      expect(conta.estado, EstadoDaConta.perguntar);
      expect(conta.somem, 3);
      expect(nomes(c), ['A', 'B']);
      expect(await conta.sair(), isFalse); // sair apagaria daqui

      await conta.responder(manter: true);
      expect(conta.estado, EstadoDaConta.emDia);
      expect(servidor.itens, hasLength(2));
      expect(servidor.cadastros['cartoes'], hasLength(1));
      expect(nomes(c), ['A', 'B']);
    });

    test('servidor vazio: se ela apagou mesmo, sai, com cópia (C4)', () async {
      final (c, conta) = aparelho();
      c.guardarTodos([gasto('A', 1), gasto('B', 2)]);
      await entrar(conta);
      servidor.itens.clear();
      await conta.sincronizar();
      await conta.responder(manter: false);
      expect(c.lista, isEmpty);
      final copia = lerCopia(utf8.encode(c.copiaLocal!)).copia!;
      expect(copia.lancamentos, hasLength(2));
    });

    test('apagar um só no outro aparelho não pergunta', () async {
      final (c, conta) = aparelho();
      c.guardarTodos([gasto('A', 1), gasto('B', 2), gasto('C', 3)]);
      await entrar(conta);
      servidor.itens.removeWhere((_, l) => l['descricao'] == 'A');
      await conta.sincronizar();
      expect(conta.estado, EstadoDaConta.emDia);
      expect(nomes(c), ['B', 'C']);
    });

    test('resposta sem a lista não é conta vazia (C4)', () async {
      var quebrada = false;
      final (c, conta) = aparelho(
        MockClient((p) async {
          if (quebrada) return http.Response('{}', 200);
          final r = http.Request(p.method, p.url)
            ..headers.addAll(p.headers)
            ..bodyBytes = p.bodyBytes;
          return http.Response.fromStream(await servidor.cliente.send(r));
        }),
      );
      c.guardarTodos([gasto('A', 1)]);
      await entrar(conta);
      quebrada = true;
      await conta.sincronizar();
      expect(nomes(c), ['A']);
      expect(conta.estado, isNot(EstadoDaConta.emDia));
    });

    test('um item recusado não trava os outros (A5)', () async {
      final (c, conta) = aparelho(comRegras());
      c.guardarTodos([
        for (var i = 0; i < 9; i++) gasto('Bom $i', 1),
        gasto('RUIM', 1),
      ]);
      await entrar(conta);
      expect(servidor.itens, hasLength(9));
      expect(conta.estado, EstadoDaConta.recusado);
      expect(c.recusados.single.nome, 'RUIM');
      expect(c.recusados.single.motivo, contains('nao pode'));
      expect(c.lista, hasLength(10));

      // Corrigiu: sobe sozinho.
      final ruim = c.lista.firstWhere((t) => t.descricao == 'RUIM');
      c.guardarTodos([
        Transacao(
          codigo: ruim.codigo,
          descricao: 'Consertado',
          centavos: 100,
          ehEntrada: false,
          categoria: 'Outros',
          data: hoje,
        ),
      ]);
      await conta.sincronizar();
      expect(servidor.itens, hasLength(10));
      expect(conta.estado, EstadoDaConta.emDia);
    });

    test('a compra de um cartão recusado não perde o cartão (A5)', () async {
      final (c, conta) = aparelho(comRegras());
      final ruim = cartao('RUIM');
      c.guardarCartao(ruim);
      c.guardarTodos([gasto('Compra', 5, cartao: ruim.codigo), gasto('A', 1)]);
      await entrar(conta);
      expect(
        c.lista.firstWhere((t) => t.descricao == 'Compra').cartao,
        ruim.codigo,
      );
      expect(c.cartoes, hasLength(1));
      expect(servidor.itens.values.map((l) => l['descricao']), ['A']);
    });

    test('nome de cartão com 60 letras sobe com 40 (A5)', () async {
      final (c, conta) = aparelho(comRegras());
      c.guardarCartao(cartao('x' * 60));
      await entrar(conta);
      expect(conta.estado, EstadoDaConta.emDia);
      expect(
        servidor.cadastros['cartoes']!.values.single['nome'],
        hasLength(40),
      );
    });

    test('409 é tentado de novo sozinho (A5)', () async {
      final (c, conta) = aparelho(comRegras(conflitos: 2));
      c.guardarTodos([gasto('A', 1)]);
      await entrar(conta);
      expect(conta.estado, EstadoDaConta.emDia);
      expect(servidor.itens, hasLength(1));
    });

    test(
      'pagar a fatura num e mudar o limite no outro: ficam os dois (M8)',
      () async {
        final (a, contaA) = aparelho();
        final azul = cartao('Azul');
        a.guardarCartao(azul);
        await entrar(contaA);
        final (b, contaB) = aparelho();
        await entrar(contaB);

        a.guardarCartao(a.cartoes.single.comPagas({DateTime(2026, 12)}));
        b.guardarCartao(
          CartaoDeCredito.deMapa({
            ...b.cartoes.single.paraMapa(),
            'limite': 900,
          }),
        );
        await contaA.sincronizar();
        await contaB.sincronizar();
        await contaA.sincronizar();
        for (final c in [a, b]) {
          expect(c.cartoes.single.pagas, {DateTime(2026, 12)});
          expect(c.cartoes.single.limite, 90000);
        }
      },
    );

    test('automática sem internet entra e não duplica (M9)', () async {
      final (a, contaA) = aparelho();
      await entrar(contaA);
      a.guardarFixa(fixa('Luz', 100, automatica: true, dia: 28));
      servidor.falhar = 500;
      a.lancarAutomaticas(hoje);
      expect(nomes(a), ['Luz']);
      await contaA.sincronizar();
      expect(nomes(a), ['Luz']);
      servidor.falhar = null;
      await contaA.sincronizar();
      expect(servidor.itens, hasLength(1));

      // No outro, o valor mudou. O que já está na conta vale.
      final codigo = servidor.itens.keys.single;
      servidor.itens[codigo] = {...servidor.itens[codigo]!, 'valor': 77.0};
      final (b, contaB) = aparelho();
      await entrar(contaB);
      expect(b.lista.single.centavos, 7700);
      await contaA.sincronizar();
      expect(a.lista.single.centavos, 7700);
    });

    test('sem o campo do negócio na API, o nome daqui fica (M10)', () async {
      final (c, conta) = aparelho();
      c.separarTrabalho('Ateliê');
      await entrar(conta);
      await conta.sincronizar();
      expect(c.nomeDoTrabalho, 'Ateliê');
      expect(servidor.recebidos.any((r) => r['negocio'] == 'Ateliê'), isTrue);
    });

    test('com o campo na API, o nome chega no outro (M10)', () async {
      String? nome;
      http.Client nova() => MockClient((p) async {
        final corpo = jsonDecode(p.body) as Map;
        if (corpo['negocio'] case final String n) nome = n;
        final r = http.Request(p.method, p.url)
          ..headers.addAll(p.headers)
          ..bodyBytes = p.bodyBytes;
        final resposta = await http.Response.fromStream(
          await servidor.cliente.send(r),
        );
        if (!p.url.path.startsWith('/sincronizacao')) return resposta;
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              ...jsonDecode(utf8.decode(resposta.bodyBytes)) as Map,
              'negocio': nome,
            }),
          ),
          200,
        );
      });
      final (a, contaA) = aparelho(nova());
      a.separarTrabalho('Ateliê');
      await entrar(contaA);
      final (b, contaB) = aparelho(nova());
      await entrar(contaB);
      expect(b.nomeDoTrabalho, 'Ateliê');
    });
  });

  group('duas abas (A6)', () {
    test('a aba parada não apaga o que a outra lançou', () async {
      final a = Carteira(), b = Carteira();
      await a.carregar();
      await b.carregar();
      a.guardarTodos([gasto('Da aba A', 1)]);
      await respirar();
      await b.recarregar(); // o navegador avisa que a outra gravou
      b.guardarTodos([gasto('Da aba B', 2)]);
      await respirar();
      await a.recarregar();
      expect(nomes(a), ['Da aba A', 'Da aba B']);
      expect(nomes(b), nomes(a));
      ouvirOutrasAbas(() {}); // fora da web não faz nada
    });
  });

  group('planilha (A9)', () {
    test('a conta do banco com o mesmo nome não sai', () {
      final plano = Plano([], [], [], {'conta de luz'});
      final doBanco = gasto(
        'Conta de luz',
        150,
        codigo: csvDoBanco().linhas.single.codigo,
      );
      final daPlanilha = gasto(
        'Conta de luz',
        140,
        codigo: codigoDe('plano|Conta de luz|2026-12-01|1'),
      );
      expect(plano.trouxe(doBanco), isFalse);
      expect(plano.trouxe(daPlanilha), isTrue);
      final c = Carteira()..guardarTodos([doBanco, daPlanilha]);
      c.aplicarPlano(plano, hoje);
      expect(c.lista.single.codigo, doBanco.codigo);
    });
  });

  group('desfazer (G10, M5, M6)', () {
    test('cada coisa apagada volta', () {
      final c = cheia();
      VoidCallback? volta;
      c.aoPoderDesfazer = (_, v) => volta = v;
      String foto() => jsonEncode(c.paraCopia(hoje));
      void prova(String nome, VoidCallback mudar) {
        final antes = foto();
        volta = null;
        mudar();
        expect(foto(), isNot(antes), reason: '$nome não mudou nada');
        expect(volta, isNotNull, reason: '$nome sem Desfazer');
        volta!();
        final (iguais, resto) = (
          jsonDecode(foto()) as Map,
          jsonDecode(antes) as Map,
        );
        for (final parte in resto.keys) {
          final (a, b) = (iguais[parte], resto[parte]);
          a is List
              ? expect(a, unorderedEquals(b as List), reason: '$nome: $parte')
              : expect(a, b, reason: '$nome: $parte');
        }
      }

      prova('meta', () => c.apagarMeta(c.metas.single));
      prova('conta fixa', () => c.apagarFixa(c.todasFixas.first));
      prova('limite', () => c.definirLimite('Mercado', null));
      prova('limite mudado', () => c.definirLimite('Mercado', 100));
      prova('cartão', () => c.apagarCartao(c.cartoes.single));
      prova(
        'não teve este mês',
        () => c.pularFixa(c.todasFixas.first, DateTime(2026, 12)),
      );
      final anual = Meta(
        nome: 'IPTU',
        alvo: 60000,
        guardado: 60000,
        prazo: DateTime(2027, 1),
        anual: true,
      );
      c.guardarMeta(anual);
      prova('conta do ano', () => c.pagarAnual(anual, 60000, 'Moradia', hoje));
      // A categoria usa o mesmo desfazer, dentro da folha dela.
      final antes = c.categoriasCriadas.length;
      final v = c.desfazivel(
        () => c.apagarCategoria(c.categoriasCriadas.single),
      );
      expect(c.categoriasCriadas, hasLength(antes - 1));
      v();
      expect(c.categoriasCriadas, hasLength(antes));
    });

    test('desfazer a importação devolve o que ela tinha trocado (M5)', () {
      final c = Carteira();
      final antigo = gasto('Mercado', 10);
      c.guardarTodos([antigo]);
      final volta = c.desfazivel(
        () => c.guardarTodos([
          gasto('Mercado', 99, codigo: antigo.codigo),
          gasto('Novo', 1),
        ]),
      );
      volta();
      expect(c.lista.single.centavos, 1000);
    });

    testWidgets('apagar a meta mostra o aviso com Desfazer', (t) async {
      await abrir(
        t,
        salvo: {
          'metas': jsonEncode([
            Meta(nome: 'Reserva', alvo: 500000, guardado: 100).paraMapa(),
          ]),
        },
      );
      await tocar(t, botao('Metas'));
      final reserva = find.byWidgetPredicate(
        (w) => w is Toque && w.rotulo.startsWith('Meta Reserva'),
      );
      await tocar(t, reserva);
      if (botao('Apagar meta').evaluate().isEmpty) {
        await tocar(t, botao('Editar meta'));
      }
      await tocar(t, botao('Apagar meta'));
      expect(reserva, findsNothing);
      await t.tap(find.text('Desfazer'));
      await t.pumpAndSettle();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('metas'), contains('Reserva'));
    });
  });
}

Extrato csvDoBanco() => lerExtrato(
  utf8.encode('Data;Descrição;Valor\n10/12/2026;Conta de luz;-150,00\n'),
)!;

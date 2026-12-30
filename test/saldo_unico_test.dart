// Um "Saldo inicial" só, de cada lado, por qualquer caminho. Cada aparelho cria
// o dele: juntos, dobravam o dinheiro. O dia é fixo, 29/12/2026.

import 'dart:convert';
import 'dart:ui' show Size;
import 'package:controle_gastos/carteira.dart';
import 'package:controle_gastos/conta.dart';
import 'package:controle_gastos/copia.dart';
import 'package:controle_gastos/transacao.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_test.dart' show abrir, achar, botao, tocar;
import 'conta_test.dart' show Servidor;
import 'numeros_certos_test.dart' show gasto, guardado, hoje;

const casa = Lado.pessoal, negocio = Lado.trabalho;

int saldo(Carteira c, [Lado l = casa]) => c.panorama(hoje, l).saldoHoje;
List<Transacao> acertos(Carteira c) =>
    c.todas.where((t) => t.descricao == nomeDoAcerto).toList();

Carteira com(int reais, [List<Transacao> lista = const []]) => Carteira()
  ..guardarTodos(lista)
  ..acertarSaldo(reais * 100, hoje, casa);

Copia copiaDe(Carteira c) =>
    lerCopia(utf8.encode(jsonEncode(c.paraCopia(hoje)))).copia!;

// Como a 3.2 soma: tudo o que está na conta, sem saber de saldo em dobro.
int somaNaConta(Servidor s) => s.itens.values.fold(
  0,
  (soma, l) =>
      soma +
      (l['tipo'] == 'RECEITA' ? 1 : -1) * ((l['valor'] as num) * 100).round(),
);
int acertosNaConta(Servidor s) =>
    s.itens.values.where((l) => l['descricao'] == nomeDoAcerto).length;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Servidor servidor;
  setUp(() {
    relogio = () => hoje;
    SharedPreferences.setMockInitialValues({});
    servidor = Servidor();
  });
  tearDown(() => relogio = DateTime.now);

  (Carteira, Conta) ligar(Carteira c) {
    final conta = Conta(c, api: 'http://teste', cliente: servidor.cliente);
    addTearDown(conta.dispose);
    return (c, conta);
  }

  Future<void> entrar(Conta c) async =>
      expect(await c.entrar('ana@teste.com', 'segredo123'), null);

  Future<Carteira> reabrir() async {
    await Future<void>.delayed(const Duration(milliseconds: 5));
    final c = Carteira();
    await c.carregar();
    return c;
  }

  group('juntar uma cópia', () {
    test('os dois dizem o mesmo: continua um só, sem perguntar', () {
      // 1.000 aqui, sem nada; 1.000 na cópia, com história.
      final c = com(1000);
      final copia = copiaDe(com(1000, [gasto('Mercado', 200)]));
      final volta = c.trazerCopia(copia, trocar: false);
      expect(saldo(c), 100000);
      expect(acertos(c), hasLength(1));
      expect(c.saldosEmDuvida(hoje), isEmpty);
      volta();
      expect((saldo(c), c.todas.length), (100000, 1));
    });

    test(
      'valores diferentes: pergunta, usa o menor e não apaga nada',
      () async {
        final copia = copiaDe(com(700, [gasto('Mercado', 200)]));
        await Future<void>.delayed(const Duration(milliseconds: 5));
        final c = com(1000)..trazerCopia(copia, trocar: false);
        expect(c.saldosEmDuvida(hoje), {
          casa: [100000, 70000],
        });
        expect((saldo(c), acertos(c).length), (70000, 1));
        // Fechar o app não responde por ela.
        final outra = await reabrir();
        expect(outra.saldosEmDuvida(hoje), {
          casa: [100000, 70000],
        });
        // Um gasto novo sai dos dois.
        outra.guardarTodos([gasto('Pão', 10)]);
        expect(outra.saldosEmDuvida(hoje)[casa], [99000, 69000]);
        outra.acertarSaldo(99000, hoje, casa);
        expect((saldo(outra), acertos(outra).length), (99000, 1));
        expect(outra.saldosEmDuvida(hoje), isEmpty);
        expect((await reabrir()).saldosEmDuvida(hoje), isEmpty);
      },
    );

    test('só um lado sabia o saldo: ele não muda', () {
      final c = com(1000)
        ..trazerCopia(
          copiaDe(Carteira()..guardarTodos([gasto('Mercado', 200)])),
          trocar: false,
        );
      expect((saldo(c), acertos(c).length), (100000, 1));
    });

    test('dizer "zero" também é dizer', () {
      final c = com(0)..trazerCopia(copiaDe(com(1000)), trocar: false);
      expect(c.saldosEmDuvida(hoje)[casa], [100000, 0]);
      expect(saldo(c), 0);
    });

    test('a casa e o negócio não se misturam', () {
      Carteira dois(int daCasa, int doNegocio) => Carteira()
        ..separarTrabalho('Ateliê')
        ..acertarSaldo(daCasa * 100, hoje, casa)
        ..acertarSaldo(doNegocio * 100, hoje, negocio);
      final c = dois(1000, 500)
        ..trazerCopia(copiaDe(dois(1000, 300)), trocar: false);
      expect(c.saldosEmDuvida(hoje), {
        negocio: [50000, 30000],
      });
      expect((saldo(c), saldo(c, negocio)), (100000, 30000));
      c.acertarSaldo(50000, hoje, negocio);
      expect((saldo(c), saldo(c, negocio)), (100000, 50000));
      expect(acertos(c), hasLength(2)); // um de cada lado
    });

    test('responder e depois desfazer a cópia mantém o que ela disse', () {
      final c = com(1000);
      final volta = c.trazerCopia(
        copiaDe(com(700, [gasto('Mercado', 200)])),
        trocar: false,
      );
      c.acertarSaldo(80000, hoje, casa);
      volta();
      expect((saldo(c), acertos(c).length), (80000, 1));
      expect(c.saldosEmDuvida(hoje), isEmpty);
    });

    test('a cópia feita na dúvida leva a dúvida', () {
      final c = com(1000)..trazerCopia(copiaDe(com(700)), trocar: false);
      final nova = Carteira()..trazerCopia(copiaDe(c), trocar: true);
      expect(nova.saldosEmDuvida(hoje)[casa], [100000, 70000]);
      expect(acertos(nova), hasLength(1));
    });
  });

  group('entrar na conta', () {
    // A conta já tem história e saldo, feitos noutro aparelho.
    Future<(Carteira, Conta)> contaCom(int reais) async {
      final (c, conta) = ligar(com(reais, [gasto('Mercado', 200)]));
      await entrar(conta);
      SharedPreferences.setMockInitialValues({});
      return (c, conta);
    }

    test('o mesmo saldo nos dois: um só, aqui e na conta', () async {
      await contaCom(1000);
      final (novo, conta) = ligar(com(1000));
      await entrar(conta);
      expect((saldo(novo), acertos(novo).length), (100000, 1));
      expect(novo.saldosEmDuvida(hoje), isEmpty);
      expect((somaNaConta(servidor), acertosNaConta(servidor)), (100000, 1));
      expect(novo.pendentes, 0);
    });

    test('diferentes: pergunta, e a conta só muda com a resposta', () async {
      final (velho, contaVelha) = await contaCom(1000);
      final (novo, conta) = ligar(com(400));
      final antes = servidor.recebidos.length;
      await entrar(conta);
      expect(novo.saldosEmDuvida(hoje)[casa], [100000, 40000]);
      expect((saldo(novo), acertos(novo).length), (40000, 1));
      // Nem por um instante a conta teve dois: a 3.2 somaria.
      for (final r in servidor.recebidos.skip(antes)) {
        expect(jsonEncode(r['guardar']), isNot(contains(nomeDoAcerto)));
      }
      expect((somaNaConta(servidor), acertosNaConta(servidor)), (100000, 1));

      novo.acertarSaldo(40000, hoje, casa);
      await conta.sincronizar();
      expect((somaNaConta(servidor), acertosNaConta(servidor)), (40000, 1));
      expect(novo.pendentes, 0);
      await contaVelha.sincronizar();
      expect((saldo(velho), acertos(velho).length), (40000, 1));
      expect(velho.saldosEmDuvida(hoje), isEmpty);
    });

    test('a conta muda enquanto falta responder aqui: mostra o novo', () async {
      final (velho, contaVelha) = await contaCom(1000);
      final (novo, conta) = ligar(com(400));
      await entrar(conta);
      velho.acertarSaldo(90000, hoje, casa);
      await contaVelha.sincronizar();
      await conta.sincronizar();
      expect(novo.saldosEmDuvida(hoje)[casa], [90000, 40000]);
      expect((saldo(novo), acertos(novo).length), (40000, 1));
    });

    test('a resposta dada lá não é desfeita pelo saldo preso aqui', () async {
      // Os dois têm o mesmo "Saldo inicial", que veio de uma cópia. A conta
      // tem outro.
      await contaCom(1000);
      final (a, contaA) = ligar(com(400));
      final (b, contaB) = ligar(
        Carteira()..trazerCopia(copiaDe(a), trocar: true),
      );
      await entrar(contaA);
      await entrar(contaB);
      a.acertarSaldo(77700, hoje, casa);
      for (final c in [contaA, contaB, contaA]) {
        await c.sincronizar();
      }
      expect((saldo(a), somaNaConta(servidor)), (77700, 77700));
      expect(b.saldosEmDuvida(hoje)[casa], [77700, 40000]);
    });

    test('só este aparelho sabia o saldo: vale o que ela disse', () async {
      final (_, primeira) = ligar(
        Carteira()..guardarTodos([gasto('Mercado', 200)]),
      );
      await entrar(primeira);
      SharedPreferences.setMockInitialValues({});
      final (novo, conta) = ligar(com(1000));
      await entrar(conta);
      expect(saldo(novo), 100000);
      expect((somaNaConta(servidor), acertosNaConta(servidor)), (100000, 1));
    });

    test('disse "zero" antes de entrar: também pergunta', () async {
      await contaCom(1000);
      final (novo, conta) = ligar(com(0));
      await entrar(conta);
      expect(novo.saldosEmDuvida(hoje)[casa], [100000, 0]);
    });

    test('mudar o saldo num aparelho não vira dúvida no outro', () async {
      final (velho, contaVelha) = await contaCom(0);
      final (novo, conta) = ligar(Carteira());
      await entrar(conta);
      for (final certo in [90000, 0, 50000]) {
        novo.acertarSaldo(certo, hoje, casa);
        await conta.sincronizar();
        await contaVelha.sincronizar();
        expect(velho.saldosEmDuvida(hoje), isEmpty);
        expect((saldo(velho), saldo(novo)), (certo, certo));
      }
    });
  });

  group('com um aparelho na 3.2, que manda o saldo dele sem olhar', () {
    void aVelhaManda(List<Transacao> itens) {
      for (final t in itens) {
        servidor.itens[t.codigo] =
            jsonDecode(jsonEncode(t.paraApi())) as Map<String, dynamic>;
      }
    }

    test('valores diferentes: pergunta com os dois', () async {
      final (c, conta) = ligar(com(1000, [gasto('Mercado', 200)]));
      await entrar(conta);
      aVelhaManda(com(700, [gasto('Pão', 10)]).todas);
      await conta.sincronizar();
      expect(c.saldosEmDuvida(hoje)[casa], [100000, 70000]);
      expect((saldo(c), acertos(c).length), (70000, 1));
      expect(acertosNaConta(servidor), 2); // nada sai calado
      c.acertarSaldo(70000, hoje, casa);
      await conta.sincronizar();
      expect((somaNaConta(servidor), acertosNaConta(servidor)), (70000, 1));
    });

    test('o mesmo valor: arruma a conta sozinho', () async {
      final (c, conta) = ligar(com(1000, [gasto('Mercado', 200)]));
      await entrar(conta);
      aVelhaManda(com(1000).todas);
      await conta.sincronizar();
      await conta.sincronizar();
      expect(c.saldosEmDuvida(hoje), isEmpty);
      expect(saldo(c), 100000);
      expect((somaNaConta(servidor), acertosNaConta(servidor)), (100000, 1));
    });

    test('a resposta dada noutro aparelho tira a pergunta daqui', () async {
      final (c, conta) = ligar(com(1000));
      await entrar(conta);
      SharedPreferences.setMockInitialValues({});
      final (outro, contaDoOutro) = ligar(Carteira());
      await entrar(contaDoOutro);
      aVelhaManda(com(700).todas);
      await conta.sincronizar();
      await contaDoOutro.sincronizar();
      expect(outro.saldosEmDuvida(hoje), isNotEmpty);
      c.acertarSaldo(70000, hoje, casa);
      await conta.sincronizar();
      await contaDoOutro.sincronizar();
      expect(outro.saldosEmDuvida(hoje), isEmpty);
      expect(saldo(outro), 70000);
    });
  });

  group('quem já ficou com o saldo dobrado', () {
    final dobrado = guardado(
      lancamentos: [
        gasto(nomeDoAcerto, 1000, entrada: true, em: DateTime(2026, 11, 30)),
        gasto(nomeDoAcerto, 700, entrada: true, em: DateTime(2026, 10, 31)),
        gasto('Mercado', 200),
      ],
    );

    test('é reconhecido ao abrir, e nada sai da lista calado', () async {
      SharedPreferences.setMockInitialValues(dobrado);
      final c = Carteira();
      await c.carregar();
      expect(c.saldosEmDuvida(hoje)[casa], [80000, 50000]);
      expect((saldo(c), acertos(c).length), (50000, 1));
      final guardados = c.paraCopia(hoje)['lancamentos'] as List;
      expect(guardados, hasLength(3));
      c.acertarSaldo(80000, hoje, casa);
      expect(saldo(c), 80000);
      expect(c.paraCopia(hoje)['lancamentos'], hasLength(2));
    });

    test('dois iguais também se pergunta: ela via o dobro', () async {
      SharedPreferences.setMockInitialValues(
        guardado(
          lancamentos: [
            for (var i = 0; i < 2; i++)
              gasto(nomeDoAcerto, 1000, entrada: true),
          ],
        ),
      );
      final c = Carteira();
      await c.carregar();
      expect(c.saldosEmDuvida(hoje)[casa], [100000]);
      expect(saldo(c), 100000);
    });

    testWidgets('o Início pergunta, e um toque resolve', (t) async {
      await abrir(t, salvo: dobrado);
      await achar(t, find.text('Quanto você tem hoje?'));
      expect(botao('Tenho R\$ 800,00'), findsOneWidget);
      expect(botao('Tenho R\$ 500,00'), findsOneWidget);
      expect(find.textContaining('O banco diz'), findsNothing);
      await tocar(t, botao('Tenho R\$ 800,00'));
      expect(find.text('Quanto você tem hoje?'), findsNothing);
      final salva = Carteira();
      await salva.carregar();
      expect((saldo(salva), salva.saldosEmDuvida(hoje).length), (80000, 0));
      await tocar(t, find.text('Desfazer'));
      await achar(t, find.text('Quanto você tem hoje?'));
      await tocar(t, botao('Outro valor: acertar o saldo'));
      expect(find.text('Acertar o saldo'), findsOneWidget);
    });
  });

  testWidgets('a pergunta cabe com letra grande e tela estreita', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await abrir(
      t,
      tela: const Size(320, 568),
      salvo: {
        ...guardado(
          lancamentos: [
            gasto(nomeDoAcerto, 1000000, entrada: true),
            gasto(nomeDoAcerto, 700, entrada: true),
          ],
        ),
        'nomeDoTrabalho': 'Consultório da família',
      },
    );
    expect(botao('Tenho R\$ 1.000.000,00'), findsOneWidget);
    expect(find.text('Quanto você tem hoje nas contas pessoais?'), findsOne);
    expect(t.takeException(), isNull);
  });

  test('desfazer o apagado depois de informar outro não soma os dois', () {
    final c = com(1000);
    final velho = acertos(c);
    c
      ..apagarTodos(velho)
      ..acertarSaldo(70000, hoje, casa)
      ..restaurar(velho);
    expect(c.saldosEmDuvida(hoje)[casa], [100000, 70000]);
    expect((saldo(c), acertos(c).length), (70000, 1));
  });

  test('na dúvida, apagar ou editar o que ela vê também responde', () {
    Carteira naDuvida() =>
        com(1000)..trazerCopia(copiaDe(com(700)), trocar: false);
    final a = naDuvida();
    final volta = a.desfazivel(() => a.apagarTodos(acertos(a)));
    expect((saldo(a), a.saldosEmDuvida(hoje).length), (0, 0));
    volta();
    expect(a.saldosEmDuvida(hoje)[casa], [100000, 70000]);
    final b = naDuvida();
    b.guardarTodos([
      acertos(b).single.com({'centavos': 80000}),
    ]);
    expect((saldo(b), b.saldosEmDuvida(hoje).length), (80000, 0));
  });

  test('desfazer fora de ordem não deixa a pergunta sem o saldo', () {
    final outro = com(330);
    final c = Carteira();
    final volta = c.trazerCopia(copiaDe(outro), trocar: false);
    c.acertarSaldo(43000, hoje, casa);
    outro.guardarTodos([gasto('Mercado', 18)]);
    c.trazerCopia(copiaDe(outro), trocar: false);
    expect(c.saldosEmDuvida(hoje)[casa], [43000, 31200]);
    volta();
    expect(saldo(c), c.saldosEmDuvida(hoje)[casa]?.last ?? 43000);
    expect(acertos(c), hasLength(1));
  });

  test('importar o passado na dúvida não muda nem responde', () {
    final c = com(1000)..trazerCopia(copiaDe(com(700)), trocar: false);
    c.manterSaldo(
      hoje,
      () => c.guardarTodos([gasto('Luz', 90, em: DateTime(2026, 11, 3))]),
    );
    expect(c.saldosEmDuvida(hoje)[casa], [100000, 70000]);
    expect(saldo(c), 70000);
  });
}

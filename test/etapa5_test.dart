// Etapa 5: lembretes, conferência do saldo, cobrança, planilha do contador,
// chave no cofre e o que passa entre aparelhos. A data é fixa.

import 'dart:convert';
import 'dart:io';
import 'package:controle_gastos/carteira.dart';
import 'package:controle_gastos/conta.dart';
import 'package:controle_gastos/contador.dart';
import 'package:controle_gastos/copia.dart';
import 'package:controle_gastos/folha_cobrar.dart';
import 'package:controle_gastos/folha_privacidade.dart';
import 'package:controle_gastos/lembretes.dart';
import 'package:controle_gastos/planejamento.dart';
import 'package:controle_gastos/transacao.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_test.dart' show abrir, achar, ajuste, botao, item, linhaQue, tocar;
import 'telas_test.dart' show gasto, guardado;

final hoje = DateTime(2026, 6, 15, 12); // uma segunda-feira
DateTime dia(int mes, int dia) => DateTime(2026, mes, dia);

Fixa fixa(
  String nome,
  int dia, {
  bool automatica = false,
  bool entrada = false,
  String categoria = 'Moradia',
  bool trabalho = false,
  String? cartao,
  DateTime? inicio,
}) => Fixa(
  descricao: nome,
  categoria: categoria,
  centavos: 12345,
  dia: dia,
  ehEntrada: entrada,
  inicio: inicio ?? DateTime(2026, 6),
  automatica: automatica,
  trabalho: trabalho,
  cartao: cartao,
);

Panorama panorama({
  List<Transacao> lista = const [],
  List<Fixa> fixas = const [],
  List<CartaoDeCredito> cartoes = const [],
  DateTime? agora,
}) =>
    Panorama(lista: lista, fixas: fixas, cartoes: cartoes, hoje: agora ?? hoje);

List<String> frasesDe(Panorama p) => [
  for (final l in lembretesDe(p))
    for (final f in l.frases) '${l.dia.day}/${l.dia.month} $f',
];

final roxo = CartaoDeCredito(nome: 'Roxo', fechamento: 20, vencimento: 27);

const canal = MethodChannel('fold/aparelho');

// O lado Android de mentira. Guarda o que foi pedido.
class Celular {
  bool permite = true, abre = true, cofreFunciona = true;
  String? cofre;
  final agendados = <List>[];
  final links = <String>[];
  Celular(WidgetTester? t) {
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockMethodCallHandler(canal, (c) async {
      switch (c.method) {
        case 'podeAvisar' || 'pedirParaAvisar':
          pedidos.add(c.method);
          return permite;
        case 'lembrar':
          agendados.add(jsonDecode(c.arguments as String) as List);
          return true;
        case 'abrirLink':
          links.add(c.arguments as String);
          return abre;
        case 'guardarChave':
          if (!cofreFunciona) return false;
          cofre = c.arguments as String?;
          return true;
        case 'lerChave':
          return cofreFunciona ? cofre : null;
      }
      return null;
    });
    addTearDown(() => m.setMockMethodCallHandler(canal, null));
  }
  final pedidos = <String>[];
}

Future<void> passarUmSegundo(WidgetTester t) async {
  await t.pump(const Duration(seconds: 1));
  await t.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    relogio = () => hoje;
  });
  tearDown(() => relogio = DateTime.now);

  group('o que lembrar', () {
    test('conta fixa: na véspera e no dia, sem valor', () {
      final f = frasesDe(panorama(fixas: [fixa('Luz', 20)]));
      expect(f.take(2), ['19/6 Luz vence amanhã', '20/6 Luz vence hoje']);
      expect(f, contains('20/7 Luz vence hoje'));
      expect(f.join(), isNot(matches(RegExp(r'R\$|123|,'))));
    });

    test('paga, automática, entrada e retirada não lembram', () {
      final luz = fixa('Luz', 20);
      final f = frasesDe(
        panorama(
          lista: [luz.em(DateTime(2026, 6))],
          fixas: [
            luz,
            fixa('Streaming', 20, automatica: true),
            fixa('Salário', 20, entrada: true),
            fixa(
              'Retirada',
              20,
              categoria: categoriaDaRetirada,
              trabalho: true,
            ),
          ],
        ),
      );
      expect(f, ['19/7 Luz vence amanhã', '20/7 Luz vence hoje']);
    });

    test('a manhã de hoje só vale antes das 9h', () {
      final fixas = [fixa('Luz', 15)];
      expect(frasesDe(panorama(fixas: fixas)).first, '14/7 Luz vence amanhã');
      expect(
        frasesDe(
          panorama(fixas: fixas, agora: DateTime(2026, 6, 15, 8, 59)),
        ).first,
        '15/6 Luz vence hoje',
      );
    });

    test('a atrasada de outro mês não volta como lembrete', () {
      final f = frasesDe(
        panorama(fixas: [fixa('Água', 10, inicio: DateTime(2026, 5))]),
      );
      expect(f.first, '9/7 Água vence amanhã');
    });

    test('fatura: no dia em que fecha, na véspera e no vencimento', () {
      final compra = gasto('Tênis', 200, cartao: roxo.codigo);
      expect(frasesDe(panorama(lista: [compra], cartoes: [roxo])), [
        '20/6 Fatura Roxo fechou',
        '26/6 Fatura Roxo vence amanhã',
        '27/6 Fatura Roxo vence hoje',
      ]);
      expect(
        frasesDe(
          panorama(
            lista: [compra],
            cartoes: [
              roxo.comPagas({DateTime(2026, 6)}),
            ],
          ),
        ),
        isEmpty,
      );
    });

    test('duas coisas no mesmo dia viram um aviso só', () {
      final l = lembretesDe(
        panorama(fixas: [fixa('Luz', 20), fixa('Água', 21)]),
      );
      expect(l[1].dia, dia(6, 20));
      expect(l[1].frases, ['Luz vence hoje', 'Água vence amanhã']);
    });

    test('Pix contestado: 10, 3 e 1 dia antes do fim do prazo', () {
      final pix = Transacao(
        descricao: 'Loja falsa',
        centavos: 9900,
        ehEntrada: false,
        categoria: 'Outros',
        data: DateTime(2026, 4, 10, 18),
        detalhes: const Detalhes(golpe: true),
      );
      // 10 de abril + 80 dias = 29 de junho.
      expect(frasesDe(panorama(lista: [pix])), [
        '19/6 Faltam 10 dias para contestar no banco: Loja falsa',
        '26/6 Faltam 3 dias para contestar no banco: Loja falsa',
        '28/6 Último dia para contestar no banco: Loja falsa',
      ]);
      // Compra no cartão não tem esse prazo; Pix comum não se contesta.
      expect(
        frasesDe(
          panorama(
            lista: [
              pix.com({'cartao': roxo.codigo}),
              gasto('Pão', 5),
            ],
          ),
        ),
        isEmpty,
      );
    });

    test('os exemplos não viram lembrete', () {
      final c = Carteira()..adicionarExemplos(hoje);
      expect(lembretesDe(c.tudo(hoje)), isNotEmpty);
      expect(lembretesDe(c.semExemplos(hoje)), isEmpty);
    });
  });

  testWidgets('ligar pede a permissão, e pagar tira o lembrete', (t) async {
    final celular = Celular(t);
    await abrir(
      t,
      salvo: {
        'fixas': jsonEncode([fixa('Luz', 20).paraMapa()]),
      },
    );
    await passarUmSegundo(t);
    expect(celular.pedidos, isEmpty, reason: 'só pergunta quando ela liga');
    expect(celular.agendados.last, isEmpty);

    await tocar(t, botao('Ajustes'));
    await tocar(t, botao('Ligar os lembretes'));
    await passarUmSegundo(t);
    expect(celular.pedidos, ['pedirParaAvisar']);
    expect(celular.agendados.last.first, {
      'dia': '2026-06-19',
      'texto': 'Luz vence amanhã',
    });

    await tocar(t, botao('Fechar').first);
    await tocar(t, find.text('Contas'));
    await tocar(t, botao('Marcar Luz como pago'));
    await passarUmSegundo(t);
    expect((celular.agendados.last.first as Map)['dia'], '2026-07-19');

    await tocar(t, find.text('Início'));
    await tocar(t, botao('Ajustes'));
    await tocar(t, botao('Desligar os lembretes'));
    await passarUmSegundo(t);
    expect(celular.agendados.last, isEmpty);
  });

  testWidgets('o Android não deixou: a linha diz e leva aos ajustes', (
    t,
  ) async {
    Celular(t).permite = false;
    await abrir(t);
    await tocar(t, botao('Ajustes'));
    await tocar(t, botao('Ligar os lembretes'));
    expect(
      find.text('O Android não deixa o Fold avisar. Toque para liberar'),
      findsOneWidget,
    );
  });

  testWidgets('no site e no computador não há lembrete nem promessa', (
    t,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    await abrir(t);
    await tocar(t, botao('Ajustes'));
    expect(botao('Ligar os lembretes'), findsNothing);
    await tocar(t, botao('Fechar').first);
    await tocar(t, find.text('Contas'));
    expect(find.textContaining('lembrar você'), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  group('conferir o saldo', () {
    test('no máximo uma vez por semana, e só para quem disse quanto tem', () {
      final c = Carteira()..guardarTodos([gasto('Pão', 5)]);
      expect(c.conferenciaDeHoje(hoje), isNull);
      c.acertarSaldo(100000, hoje, Lado.pessoal);
      expect(c.conferenciaDeHoje(hoje), Lado.pessoal);
      c.conferirSaldo(hoje, Lado.pessoal);
      expect(c.conferidoEm(Lado.pessoal), dia(6, 15));
      expect(c.conferenciaDeHoje(dia(6, 21)), isNull);
      expect(c.conferenciaDeHoje(dia(6, 22)), Lado.pessoal);
      // "Agora não" também espera uma semana, e não conta como conferido.
      c.adiarConferencia(dia(6, 22), Lado.pessoal);
      expect(c.conferenciaDeHoje(dia(6, 28)), isNull);
      expect(c.conferenciaDeHoje(dia(6, 29)), Lado.pessoal);
      expect(c.conferidoEm(Lado.pessoal), dia(6, 15));
    });

    test('cada lado tem a sua conferência', () {
      final c = Carteira()
        ..separarTrabalho('Ateliê')
        ..acertarSaldo(100000, hoje, Lado.pessoal)
        ..acertarSaldo(50000, hoje, Lado.trabalho)
        ..conferirSaldo(hoje, Lado.pessoal);
      expect(c.conferenciaDeHoje(hoje), isNull);
      c.verLado(Lado.trabalho);
      expect(c.conferenciaDeHoje(hoje), Lado.trabalho);
    });

    test('a data sobrevive ao fechar e vai na cópia', () async {
      final c = Carteira();
      await c.carregar();
      c
        ..guardarTodos([gasto('Pão', 5)])
        ..conferirSaldo(hoje, Lado.pessoal);
      await pumpEventQueue();
      final outra = Carteira();
      await outra.carregar();
      expect(outra.conferidoEm(Lado.pessoal), dia(6, 15));

      final copia = lerCopia(utf8.encode(jsonEncode(c.paraCopia(hoje)))).copia!;
      final nova = Carteira()..trazerCopia(copia, trocar: false);
      expect(nova.conferidoEm(Lado.pessoal), dia(6, 15));
    });

    test('importar o passado não finge que ela conferiu', () {
      final c = Carteira()..acertarSaldo(100000, hoje, Lado.pessoal);
      c.manterSaldo(hoje, () => c.guardarTodos([gasto('Pão', 5)]));
      expect(c.conferidoEm(Lado.pessoal), isNull);
    });
  });

  testWidgets('"Sim" some por uma semana; "É outro" abre o acerto', (t) async {
    await abrir(
      t,
      salvo: {
        ...guardado([gasto('Venda', 500, entrada: true), gasto('Pão', 20)]),
        'saldosDitos': ['pessoal'],
      },
    );
    await achar(t, find.textContaining('hoje?'));
    expect(find.text('O banco diz R\$ 480,00 hoje?'), findsOneWidget);
    expect(find.text('Você ainda não conferiu por aqui.'), findsOneWidget);
    await tocar(t, botao('É outro: acertar o saldo'));
    expect(find.text('Acertar o saldo'), findsOneWidget);
    await tocar(t, botao('Fechar').first);
    await tocar(t, botao('Sim, o saldo é R\$ 480,00'));
    expect(find.textContaining('O banco diz'), findsNothing);

    await t.pumpWidget(const SizedBox());
    relogio = () => DateTime(2026, 6, 23, 12);
    final prefs = await SharedPreferences.getInstance();
    await abrir(t, salvo: {for (final k in prefs.getKeys()) k: prefs.get(k)!});
    await achar(t, find.textContaining('O banco diz'));
    expect(find.text('Conferido em 15 de junho.'), findsOneWidget);
  });

  group('cobrar', () {
    final ingresso = gasto('Show & jantar', 80).com({'devedor': 'Ana'});
    test('a mensagem diz o quê, quando e quanto', () {
      expect(
        mensagemDeCobranca('Ana', [ingresso]),
        'Oi, Ana! Tudo bem? Passando para lembrar de R\$ 80,00 (Show & jantar, 10/6). Quando puder, me manda? Obrigado(a)!',
      );
      final varios = mensagemDeCobranca('Ana', [
        ingresso,
        ...parcelar(gasto('Tênis', 90), 3).take(1),
      ]);
      expect(varios, contains('• Tênis, parcela 1 de 3, 10/6: R\$ 30,00'));
      expect(varios, contains('Total: R\$ 110,00.'));
    });

    test('o endereço leva acento, "&" e quebra de linha inteiros', () {
      const texto = 'Olá & tchau\n100% certo + ação?';
      final link = linkDoWhatsApp(texto);
      expect(link, startsWith('https://wa.me/?text='));
      expect(Uri.parse(link).queryParameters, {'text': texto});
    });

    testWidgets('abre o WhatsApp com o que ela escreveu', (t) async {
      final celular = Celular(t);
      await abrir(t, salvo: guardado([ingresso]));
      await tocar(t, find.text('Contas'));
      await t.scrollUntilVisible(item('Ana'), 300);
      await tocar(t, item('Ana'));
      await tocar(t, botao('Cobrar'));
      await t.enterText(find.byType(EditableText), 'Oi! E o show?');
      expect(celular.links, isEmpty, reason: 'nada vai sozinho');
      await tocar(t, botao('Abrir o WhatsApp'));
      expect(celular.links, [linkDoWhatsApp('Oi! E o show?')]);
      expect(find.byType(FolhaCobrar), findsNothing);
    });

    testWidgets('sem WhatsApp, a mensagem fica copiada', (t) async {
      Celular(t).abre = false;
      String? copiado;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (c) async {
          if (c.method == 'Clipboard.setData') {
            copiado = (c.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      await abrir(t, salvo: guardado([ingresso]));
      await tocar(t, find.text('Contas'));
      await t.scrollUntilVisible(item('Ana'), 300);
      await tocar(t, item('Ana'));
      await tocar(t, botao('Cobrar'));
      await tocar(t, botao('Abrir o WhatsApp'));
      expect(find.textContaining('A mensagem foi copiada'), findsOneWidget);
      expect(copiado, startsWith('Oi, Ana!'));
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    });
  });

  group('planilha para o contador', () {
    final maio = DateTime(2026, 5), junho = DateTime(2026, 6);
    test('sai do jeito que o Excel daqui lê', () {
      final p = panorama(
        lista: [
          gasto('Pão "francês"; quente', 1234).com({'centavos': 123456}),
          gasto('Tênis', 200, cartao: roxo.codigo),
          gasto('Devolução', 50, cartao: roxo.codigo, entrada: true),
          gasto('Venda', 90, entrada: true, dia: 2),
          gasto('Antigo', 1, meses: 2),
        ],
        cartoes: [roxo],
      );
      final texto = planilhaDoContador(p, maio, junho);
      // O sinal que faz o Excel ler os acentos.
      expect(utf8.encode(texto).take(3), [0xEF, 0xBB, 0xBF]);
      final linhas = texto.substring(1).split('\r\n');
      expect(linhas.first, startsWith('"Data";"Descrição";"Categoria"'));
      expect(
        linhas[1],
        '"02/06/2026";"Venda";"Alimentação";"Entrada";"90,00";"Conta ou dinheiro";"";"06/2026"',
      );
      expect(texto, contains('"Pão ""francês""; quente"'));
      expect(texto, contains('"1234,56"'));
      expect(texto, contains('"Estorno";"50,00";"Cartão Roxo"'));
      expect(texto, isNot(contains('Antigo')));
      expect(linhas.last, isEmpty);
      expect(linhas, hasLength(6));
    });

    test('texto não vira fórmula', () {
      for (final perigoso in [
        '=1+1',
        '+55 11',
        '-2+3',
        '@SOMA(A1)',
        '\t=1',
        '\r=1',
        ' =1',
        '＝1+1',
        '＠x',
      ]) {
        expect(textoSeguro(perigoso), startsWith("'"), reason: perigoso);
      }
      expect(textoSeguro('Mercado = perto'), 'Mercado = perto');
      expect(textoSeguro('Duas\nlinhas'), 'Duas linhas');
    });

    test('compra no cartão entra no mês da fatura; saldo inicial, não', () {
      final c = Carteira()
        ..guardarCartao(roxo)
        ..guardarTodos([gasto('Tênis', 200, cartao: roxo.codigo, dia: 25)])
        ..acertarSaldo(100000, hoje, Lado.pessoal);
      final p = c.semExemplos(hoje);
      expect(doPeriodo(p, junho, junho), isEmpty);
      final julho = DateTime(2026, 7);
      expect(doPeriodo(p, julho, julho).single.$2.descricao, 'Tênis');
    });

    test('só o negócio, ou tudo com a coluna que separa', () {
      final c = Carteira()
        ..separarTrabalho('=Ateliê')
        ..guardarTodos([
          gasto('Tecido', 60).com({'trabalho': true}),
          gasto('Pão', 5),
          gasto('Número de exemplo', 5, exemplo: true),
        ]);
      final so = planilhaDoContador(
        c.semExemplos(hoje, Lado.trabalho),
        junho,
        junho,
      );
      expect(so, contains('Tecido'));
      expect(so, isNot(contains('Pão')));
      final tudo = planilhaDoContador(
        c.semExemplos(hoje),
        junho,
        junho,
        negocio: c.nomeDoTrabalho,
      );
      expect(tudo, contains('"De quem"'));
      expect(tudo, contains('"Pessoal"'));
      expect(tudo, contains('"\'=Ateliê"'));
      expect(tudo, isNot(contains('exemplo')));
    });

    testWidgets('escolhe o período e guarda', (t) async {
      final guardados = <Map>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (
        c,
      ) async {
        if (c.method != 'guardar') return null;
        guardados.add(c.arguments as Map);
        return true;
      });
      addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          canal,
          null,
        ),
      );
      await abrir(t, salvo: guardado([gasto('Pão', 5)]));
      await ajuste(t, 'Planilha para o contador');
      expect(find.text('0 lançamentos'), findsOneWidget);
      await tocar(t, botao('Guardar a planilha'));
      expect(find.text('Não há lançamentos nesse período.'), findsOneWidget);
      await tocar(t, botao('Este ano'));
      await tocar(t, botao('Guardar a planilha'));
      expect(find.text('Planilha guardada'), findsOneWidget);
      expect(guardados.single['nome'], 'fold-contador-2026-01-a-2026-06.csv');
      expect(guardados.single['tipo'], 'text/csv');
    });
  });

  group('a chave da conta', () {
    final cliente = MockClient(
      (p) async => http.Response(
        '{"lancamentos": []}',
        p.headers['Authorization'] == 'Bearer abc' ? 200 : 401,
      ),
    );
    Future<Conta> ligar() async {
      final carteira = Carteira();
      await carteira.carregar();
      final conta = Conta(carteira, api: 'http://teste', cliente: cliente);
      addTearDown(conta.dispose);
      await conta.carregar();
      return conta;
    }

    Future<Map> sessao() async =>
        jsonDecode((await SharedPreferences.getInstance()).getString('conta')!)
            as Map;
    void comSessaoDa32() => SharedPreferences.setMockInitialValues({
      'conta': '{"email": "lia@teste.com", "token": "abc"}',
      ...guardado([gasto('Pão', 5)]),
    });

    test('a da 3.2 vai para o cofre, e ninguém é desconectado', () async {
      final celular = Celular(null);
      comSessaoDa32();
      expect((await ligar()).estado, EstadoDaConta.emDia);
      expect(celular.cofre, 'abc');
      expect((await sessao())['token'], isNull);
      expect((await ligar()).estado, EstadoDaConta.emDia, reason: 'reabriu');
    });

    test('cofre com defeito: continua como estava', () async {
      Celular(null).cofreFunciona = false;
      comSessaoDa32();
      expect((await ligar()).estado, EstadoDaConta.emDia);
      expect((await sessao())['token'], 'abc');
    });

    test('celular novo, sem a chave: pede a senha e guarda os dados', () async {
      Celular(null);
      SharedPreferences.setMockInitialValues({
        'conta': '{"email": "lia@teste.com", "token": null, "cofre": true}',
        ...guardado([gasto('Pão', 5)]),
      });
      final conta = await ligar();
      expect(conta.estado, EstadoDaConta.expirada);
      expect(conta.carteira.todas.single.descricao, 'Pão');
      expect((await sessao())['cofre'], isTrue, reason: 'tenta de novo depois');
    });

    test('sair apaga a chave', () async {
      final celular = Celular(null);
      comSessaoDa32();
      final conta = await ligar();
      await conta.sair(mesmoAssim: true);
      expect(celular.cofre, isNull);
    });
  });

  group('nome e gasto por mês entre aparelhos', () {
    // A API nova guarda os dois; a que está no ar hoje nem conhece os campos.
    (Conta, Map<String, Object?>) contaCom({required bool nova}) {
      final la = <String, Object?>{'nome': null, 'gastoPorMes': null};
      final conta = Conta(
        Carteira(),
        api: 'http://teste',
        cliente: MockClient((p) async {
          final corpo = jsonDecode(p.body) as Map;
          for (final campo in la.keys) {
            la[campo] = corpo[campo] ?? la[campo];
          }
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({'token': 'abc', 'lancamentos': [], if (nova) ...la}),
            ),
            200,
          );
        }),
      );
      addTearDown(conta.dispose);
      return (conta, la);
    }

    test('sobem ao entrar e descem no outro aparelho', () async {
      final (conta, la) = contaCom(nova: true);
      conta.carteira
        ..chamar('Lia')
        ..informarGasto(150050);
      await conta.entrar('lia@teste.com', 'segredo123');
      expect(la, {'nome': 'Lia', 'gastoPorMes': 1500.5});
      expect(conta.carteira.pendentes, 0);

      final outra = Carteira();
      await outra.conectar();
      outra.receber(outra.prepararEnvio(), {'lancamentos': [], ...la});
      expect(outra.nomeDaPessoa, 'Lia');
      expect(outra.gastoPorMes, 150050);
      // Tirou lá: some aqui também.
      outra.receber(outra.prepararEnvio(), {
        'lancamentos': [],
        'nome': '',
        'gastoPorMes': 0,
      });
      expect(outra.nomeDaPessoa, isEmpty);
      expect(outra.gastoPorMes, isNull);
    });

    test('com a API de hoje, nada se perde nem trava', () async {
      final (conta, _) = contaCom(nova: false);
      conta.carteira
        ..chamar('Lia')
        ..informarGasto(150000);
      await conta.entrar('lia@teste.com', 'segredo123');
      expect(conta.estado, EstadoDaConta.emDia);
      expect(conta.carteira.nomeDaPessoa, 'Lia');
      expect(conta.carteira.gastoPorMes, 150000);
      // Depois que a API for atualizada, ela ainda não sabe: o app conta.
      final vazio = {'lancamentos': [], 'nome': null, 'gastoPorMes': null};
      conta.carteira.receber(conta.carteira.prepararEnvio(), vazio);
      final corpo = conta.carteira.prepararEnvio().corpo;
      expect(corpo['nome'], 'Lia');
      expect(corpo['gastoPorMes'], 1500);
    });

    test('o que mudou aqui e ainda não subiu continua valendo', () async {
      final c = Carteira();
      await c.conectar();
      final velho = c.prepararEnvio();
      c.chamar('Bia');
      c.receber(velho, {'lancamentos': [], 'nome': 'Lia', 'gastoPorMes': null});
      expect(c.nomeDaPessoa, 'Bia');
    });
  });

  testWidgets('sem e-mail ligado, a orientação é honesta', (t) async {
    await abrir(
      t,
      cliente: MockClient((_) async => http.Response('{}', 500)),
      mandaEmail: false,
    );
    await ajuste(t, 'Entrar ou criar conta');
    expect(find.textContaining('Guarde bem a senha'), findsOneWidget);
    await tocar(t, botao(nomeDaPrivacidade));
    expect(find.text('Política de privacidade do Fold'), findsOneWidget);
    await tocar(t, botao('Fechar').last);
    await tocar(t, botao('Já tenho'));
    expect(botao('Esqueci a senha'), findsNothing);
    await tocar(t, botao('Não lembro a senha'));
    expect(find.textContaining('por e-mail'), findsOneWidget);
    expect(botao('Enviar código'), findsNothing);
  });

  testWidgets('antes de pedir as notificações, explica e mostra a política', (
    t,
  ) async {
    final pedidos = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('fold/avisos'),
      (c) async {
        pedidos.add(c.method);
        return switch (c.method) {
          'ativo' => false,
          'ler' => <Map>[],
          _ => null,
        };
      },
    );
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('fold/avisos'),
        null,
      ),
    );
    await abrir(t, salvo: guardado([gasto('Pão', 5)]));
    await tocar(t, linhaQue('Anotar gastos sozinho'));
    expect(find.text('Antes de dar o acesso'), findsOneWidget);
    expect(botao(nomeDaPrivacidade), findsOneWidget);
    expect(pedidos, isNot(contains('pedir')));
    await tocar(t, botao('Dar acesso'));
    expect(pedidos, contains('pedir'));
  });

  test('o aviso das marcas está no app e no README', () {
    expect(
      File('README.md').readAsStringSync(),
      allOf(contains('não tem vínculo'), contains('licença MIT não cobre')),
    );
  });
}

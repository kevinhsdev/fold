// Os números que a auditoria de 29/12/2026 provou errados. Cada teste nasceu
// falhando na versão 3.2. O dia é fixo: 29/12, quando faltam 3 para virar o mês.

import 'dart:convert';
import 'package:controle_gastos/avisos.dart';
import 'package:controle_gastos/carteira.dart';
import 'package:controle_gastos/extrato.dart';
import 'package:controle_gastos/fala.dart';
import 'package:controle_gastos/folha_falar.dart';
import 'package:controle_gastos/graficos.dart';
import 'package:controle_gastos/planejamento.dart';
import 'package:controle_gastos/descobertas.dart';
import 'package:controle_gastos/simulador.dart';
import 'package:controle_gastos/transacao.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_test.dart' show abrir, achar, ajuste, botao, digitar, salvos, tocar;

final hoje = DateTime(2026, 12, 29, 12);
final dez = DateTime(2026, 12), jan = DateTime(2027);

Transacao gasto(
  String nome,
  int reais, {
  DateTime? em,
  bool entrada = false,
  bool trabalho = false,
  String? cartao,
  String? codigo,
  String categoria = 'Outros',
}) => Transacao(
  codigo: codigo,
  descricao: nome,
  centavos: reais * 100,
  ehEntrada: entrada,
  categoria: categoria,
  data: em ?? hoje,
  cartao: cartao,
  trabalho: trabalho,
);

CartaoDeCredito cartao(
  String nome, {
  int fecha = 3,
  int vence = 10,
  Set<DateTime> pagas = const {},
  String? banco,
}) => CartaoDeCredito(
  nome: nome,
  fechamento: fecha,
  vencimento: vence,
  pagas: pagas,
  banco: banco,
);

Map<String, Object> guardado({
  List<Transacao> lancamentos = const [],
  List<Cadastro> cartoes = const [],
  List<Cadastro> fixas = const [],
  Map<String, int> limites = const {},
}) => {
  'transacoes': jsonEncode([for (final t in lancamentos) t.paraMapa()]),
  'cartoes': jsonEncode([for (final c in cartoes) c.paraMapa()]),
  'fixas': jsonEncode([for (final f in fixas) f.paraMapa()]),
  'limites': jsonEncode(limites),
};

Extrato? csv(String texto) => lerExtrato(utf8.encode(texto));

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

  group('exemplos (C1)', () {
    test('a conta fixa de exemplo não vira gasto real', () {
      final c = Carteira()..adicionarExemplos(DateTime(2026, 12, 5));
      c.lancarAutomaticas(hoje);
      expect(c.todas.where((t) => !t.exemplo), isEmpty);
      c.limparExemplos();
      expect(c.todas, isEmpty);
    });

    test('criar conta com exemplos na tela não leva nada deles', () async {
      final c = Carteira()..adicionarExemplos(hoje);
      c.guardarTodos([gasto('Pão', 10)]);
      await c.conectar();
      c.lancarAutomaticas(hoje);
      expect(c.todas.map((t) => t.descricao), ['Pão']);
      expect([...c.cartoes, ...c.fixas, ...c.metas], isEmpty);
    });
  });

  group('valor escrito (A4, M4)', () {
    test('uma regra só para qualquer jeito de escrever', () {
      for (final (texto, centavos) in [
        (r'R$ 1.500', 150000),
        ('1.500', 150000),
        ('-1.500', -150000),
        ('12.000', 1200000),
        ('1.234.567', 123456700),
        ('1.500,00', 150000),
        ('1,500.00', 150000),
        ('-32.5', -3250),
        ('15.50', 1550),
        ('(150,00)', -15000),
        ('150,00-', -15000),
        ('150,00 D', -15000),
        ('150,00 C', 15000),
        (r'− R$ 10,00', -1000),
        ('abc', null),
        ('', null),
      ]) {
        expect(lerValor(texto), centavos, reason: texto);
      }
    });

    test('consumo de 1.200 kWh continua 1.200 depois de editar', () {
      expect(lerValor(formatarMedida(120000)), 120000);
    });

    test('ponto decimal do OFX não é milhar', () {
      final e = lerExtrato(
        utf8.encode(
          '<OFX><STMTTRN><DTPOSTED>20261205<TRNAMT>-12.500<MEMO>Pão</STMTTRN></OFX>',
        ),
      )!;
      expect(e.linhas.single.centavos, 1250);
    });
  });

  group('frase (A3)', () {
    test('entende o total, e não a parcela nem a quantidade', () {
      (String, int, int, bool) ler(String s) {
        final f = lerFrase(s, hoje)!;
        return (f.descricao, f.centavos, f.vezes, f.ehEntrada);
      }

      expect(ler('tênis em 3x de 100'), ('Tênis', 30000, 3, false));
      expect(ler('geladeira 12x de 250'), ('Geladeira', 300000, 12, false));
      expect(ler('sofá 10 vezes de R\$ 1.500'), ('Sofá', 1500000, 10, false));
      expect(ler('tênis 300 em 3x de 100'), ('Tênis', 30000, 3, false));
      expect(ler('comprei 2 pizzas por 60'), ('2 pizzas', 6000, 1, false));
      expect(ler('uber 99 23,50'), ('Uber 99', 2350, 1, false));
      expect(ler('paguei o salário da funcionária 1200'), (
        'Salário da funcionária',
        120000,
        1,
        false,
      ));
      expect(ler('salário 1200').$4, isTrue);
    });

    test('dia e mês por extenso', () {
      (String, DateTime) ler(String s) {
        final f = lerFrase(s, hoje)!;
        return (f.descricao, soDia(f.data));
      }

      expect(ler('mercado 80 dia 5 de janeiro'), (
        'Mercado',
        DateTime(2027, 1, 5),
      ));
      expect(ler('mercado 80 dia 5 de novembro'), (
        'Mercado',
        DateTime(2026, 11, 5),
      ));
      expect(ler('presente 50 25 de dezembro').$2, DateTime(2026, 12, 25));
    });

    test('o simulador pergunta sobre o preço inteiro', () {
      final s = Simulador(
        Panorama(lista: [], fixas: [], cartoes: [], hoje: hoje),
        const [],
      );
      final p = entender('posso comprar tv em 10x de 200?', s, [], hoje);
      expect((p as Comprar).centavos, 200000);
      expect(p.vezes, 10);
    });

    test('a fala, o aviso do banco e a etiqueta fazem a mesma conta', () {
      expect(lerFrase('tênis 3x de R\$ 1.100', hoje)!.centavos, 330000);
      expect(
        lerAviso(
          'com.itau',
          'Compra aprovada',
          r'Compra em 3x de R$ 1.100 em LOJA',
          hoje,
        )!.linha.centavos,
        330000,
      );
      expect(
        lerEtiqueta([(texto: r'3x de R$ 1.100,00', altura: 10)])!.centavos,
        330000,
      );
    });
  });

  group('fatura em CSV (C2)', () {
    test('compra positiva é gasto, com ou sem coluna de nome conhecido', () {
      for (final texto in [
        'Data,Lançamento,Categoria,Tipo,Valor\n'
            '05/12/2026,"MERCADO X",COMPRAS,"Compra à vista","R\$ 120,50"\n'
            '06/12/2026,"POSTO Y",TRANSPORTE,"Compra à vista","R\$ 80,00"\n',
        'Data de Compra;Nome no Cartão;Final do Cartão;Categoria;Descrição;'
            'Parcela;Valor (em US\$);Cotação (em R\$);Valor (em R\$)\n'
            '05/12/2026;FULANO;1234;Mercado;MERCADO X;Única;0;0;120,50\n',
      ]) {
        final e = csv(texto)!;
        expect(e.ehCartao, isTrue);
        expect(e.linhas.first.centavos, 12050);
        expect(e.linhas.every((l) => !l.ehEntrada), isTrue);
      }
    });

    test('a coluna D/C diz o lado', () {
      final e = csv(
        'Data;Histórico;Valor;D/C\n05/12/2026;ALUGUEL;1.500,00;D\n'
        '06/12/2026;PIX ANA;200,00;C\n',
      )!;
      expect(e.linhas.map((l) => l.ehEntrada), [false, true]);
    });
  });

  testWidgets('atrasada e vencendo hoje aparecem no Início em 29/12 (A1)', (
    t,
  ) async {
    Fixa conta(String nome, int dia) => Fixa(
      descricao: nome,
      categoria: 'Moradia',
      centavos: 10000,
      dia: dia,
      ehEntrada: false,
      inicio: dez,
    );
    await abrir(
      t,
      salvo: guardado(
        lancamentos: [gasto('Renda', 900, entrada: true)],
        fixas: [conta('Aluguel', 10), conta('Luz', 29), conta('Gás', 1)],
      ),
    );
    expect(find.text('Tem conta atrasada'), findsOneWidget);
    // Aluguel e gás de dezembro, a luz de hoje e o gás de 1º de janeiro.
    expect(find.text('4 contas para pagar'), findsOneWidget);
  });

  testWidgets('saldo negativo do negócio aparece negativo (M1)', (t) async {
    await abrir(
      t,
      salvo: {
        ...guardado(
          lancamentos: [
            gasto('Consulta', 100, entrada: true, trabalho: true),
            gasto('Material', 600, trabalho: true),
          ],
        ),
        'nomeDoTrabalho': 'Consultório',
        'lado': 'trabalho',
      },
    );
    expect(find.text('− R\$'), findsOneWidget);
  });

  testWidgets('sem palpite, a categoria é Outros (G9)', (t) async {
    await abrir(t);
    await tocar(t, botao('Novo lançamento'));
    await digitar(t, '5000');
    await t.enterText(find.byType(EditableText), 'Presente da Bia');
    await tocar(t, botao('Cartão'));
    await tocar(t, botao('Dinheiro, Pix ou débito'));
    await tocar(t, botao('Salvar'));
    expect((await salvos()).single['categoria'], 'Outros');
  });

  testWidgets('o saldo informado não é dinheiro que entrou (G5)', (t) async {
    final c = Carteira()
      ..guardarTodos([gasto('Pão', 10, em: DateTime(2026, 12, 5))])
      ..acertarSaldo(500000, hoje, Lado.pessoal);
    final acerto = c.todas.firstWhere((x) => x.descricao == nomeDoAcerto);
    expect(c.panorama(hoje).movimento(mesDe(acerto.data)).entrou, 0);
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(),
          child: BarrasDosMeses(c.panorama(hoje), mes: dez, aoEscolher: (_) {}),
        ),
      ),
    );
    expect(botao('novembro: entrou R\$ 0,00, saiu R\$ 0,00'), findsOneWidget);
  });

  // ------------------------- RESTOS DOS EXEMPLOS ----------------------

  // O que a versão 3.2 deixava para trás: criar conta com os exemplos na
  // tela tirava os lançamentos e guardava os cadastros, que viravam gasto.
  Map<String, Object> restosDa32() {
    final c = Carteira()..adicionarExemplos(hoje);
    final streaming = c.fixas.firstWhere((f) => f.descricao == 'Streaming');
    return guardado(
      lancamentos: [
        gasto('Mercado', 80),
        streaming.em(dez),
        streaming.em(DateTime(2026, 11)),
      ],
      cartoes: c.cartoes,
      fixas: c.fixas,
    )..['metas'] = jsonEncode([for (final m in c.metas) m.paraMapa()]);
  }

  group('exemplos que viraram gasto na 3.2 (C1)', () {
    Future<Carteira> abrirCom(Map<String, Object> salvo) async {
      SharedPreferences.setMockInitialValues(salvo);
      final c = Carteira();
      await c.carregar();
      return c;
    }

    test('intactos saem sozinhos, com ou sem conta', () async {
      for (final conta in [false, true]) {
        final c = await abrirCom({
          ...restosDa32(),
          if (conta) 'conta': '{"email":"a@b.c","token":"t"}',
        });
        expect(c.todas.map((t) => t.descricao), ['Mercado']);
        expect([...c.cartoes, ...c.fixas, ...c.metas], isEmpty);
        expect(c.restosDeExemplo, isEmpty);
        // Na conta, também saem do servidor.
        expect(c.pendentes, conta ? greaterThan(0) : 0);
      }
    });

    test('compra de verdade no Roxinho não some: o app pergunta', () async {
      final salvo = restosDa32();
      final roxinho = (jsonDecode(salvo['cartoes']! as String) as List).single;
      final minha = gasto(
        'Tênis',
        200,
        cartao: (roxinho as Map)['codigo'] as String,
      );
      salvo['transacoes'] = jsonEncode([
        ...jsonDecode(salvo['transacoes']! as String) as List,
        minha.paraMapa(),
      ]);
      var c = await abrirCom(salvo);
      expect(
        c.todas.map((t) => t.descricao),
        unorderedEquals(['Mercado', 'Tênis']),
      );
      expect(c.cartoes.single.nome, 'Roxinho');
      expect(c.restosDeExemplo, ['Cartão Roxinho']);

      c.ficarComRestos();
      expect(c.restosDeExemplo, isEmpty);
      expect(c.todas.where((t) => t.cartao != null), hasLength(1));

      // Se ela disser que não usa, sai só o cartão. A compra fica.
      c = await abrirCom(salvo);
      c.tirarRestos();
      expect(c.cartoes, isEmpty);
      expect(
        c.todas.map((t) => t.descricao),
        unorderedEquals(['Mercado', 'Tênis']),
      );
    });

    test('o que a pessoa mudou não some sozinho', () async {
      final c = Carteira()..adicionarExemplos(hoje);
      final luz = c.fixas.firstWhere((f) => f.descricao == 'Conta de luz');
      final minha = luz.em(dez).com({'centavos': 18790});
      final d = await abrirCom(guardado(lancamentos: [minha]));
      expect(d.todas, hasLength(1));
      expect(d.restosDeExemplo.single, contains('R\$ 187,90'));
    });

    test('dados da 3.2 abrem inteiros', () async {
      final nubank = cartao('Nubank', pagas: {dez});
      final salvo = guardado(
        lancamentos: [
          gasto('Pão', 10),
          gasto('Tênis', 200, cartao: nubank.codigo),
        ],
        cartoes: [nubank],
        limites: {'Alimentação': 50000},
      );
      final c = await abrirCom(salvo);
      expect(
        jsonEncode(
          [for (final t in c.todas) t.paraMapa()]
            ..sort((a, b) => '$a'.compareTo('$b')),
        ),
        jsonEncode(
          (jsonDecode(salvo['transacoes']! as String) as List).cast<Map>()
            ..sort((a, b) => '$a'.compareTo('$b')),
        ),
      );
      expect(jsonEncode([c.cartoes.single.paraMapa()]), salvo['cartoes']);
      expect(c.limites, {'Alimentação': 50000});
    });
  });

  testWidgets('"Isto é seu?" tira só depois de perguntar (C1)', (t) async {
    final c = Carteira()..adicionarExemplos(hoje);
    final luz = c.fixas.firstWhere((f) => f.descricao == 'Conta de luz');
    await t.idle(); // a carteira de apoio termina de salvar
    await abrir(
      t,
      salvo: guardado(
        lancamentos: [
          gasto('Pão', 10),
          luz.em(dez).com({'centavos': 18790}),
        ],
      ),
    );
    await achar(t, find.text('Isto é seu?'));
    expect(find.text('Isto é seu?'), findsOneWidget);
    await tocar(t, botao('Tirar exemplos'));
    expect((await salvos()).single['descricao'], 'Pão');
    expect(find.text('Isto é seu?'), findsNothing);
  });

  // ----------------------------- IMPORTAR -----------------------------

  group('conferência do extrato', () {
    Panorama com(List<Transacao> lista) =>
        Panorama(lista: lista, fixas: [], cartoes: [], hoje: hoje);

    test('importar de novo conserta o que a 3.2 leu errado', () {
      const texto =
          'Data,Lançamento,Categoria,Tipo,Valor\n'
          '05/12/2026,"MERCADO X",COMPRAS,"Compra à vista","R\$ 120,50"\n';
      final e = csv(texto)!;
      // Como a 3.2 guardou: a mesma linha, como dinheiro que entrou.
      final errado = Transacao(
        codigo: e.linhas.single.codigo,
        descricao: 'MERCADO X',
        centavos: 12050,
        ehEntrada: true,
        categoria: 'Outros',
        data: DateTime(2026, 12, 5, 12),
        devedor: 'Ana',
      );
      final item = conferir(e, com([errado])).single;
      expect((item.motivo, item.marcado), (Motivo.corrigir, true));
      final certo = item.paraTransacao();
      expect(certo.codigo, errado.codigo);
      expect((certo.ehEntrada, certo.centavos), (false, 12050));
      expect((certo.categoria, certo.devedor), ('Alimentação', 'Ana'));
      // Consertado, ou mudado à mão: não volta a oferecer.
      expect(conferir(e, com([certo])), isEmpty);
      expect(
        conferir(
          e,
          com([
            errado.com({'centavos': 9900}),
          ]),
        ),
        isEmpty,
      );
    });

    test('"1.500" que entrou como 1,50 também', () {
      final e = csv('Data;Descrição;Valor\n05/12/2026;ALUGUEL;-1.500\n')!;
      final errado = Transacao(
        codigo: e.linhas.single.codigo,
        descricao: 'ALUGUEL',
        centavos: 150,
        ehEntrada: false,
        categoria: 'Moradia',
        data: DateTime(2026, 12, 5, 12),
      );
      final item = conferir(e, com([errado])).single;
      expect(item.motivo, Motivo.corrigir);
      expect(item.paraTransacao().centavos, 150000);
    });

    test('linha que não deu para ler é contada, e total não', () {
      final e = csv(
        'Data;Descrição;Valor\n05/12/2026;PÃO;-10,00\n'
        '06/12/2026;CAFÉ;dez reais\n31/02/2026;BAR;-5,00\n;TOTAL;-15,00\n',
      )!;
      expect(e.linhas, hasLength(1));
      expect(e.naoLidas, [
        '06/12/2026 · CAFÉ · dez reais',
        '31/02/2026 · BAR · -5,00',
      ]);
    });
  });

  Future<void> importar(WidgetTester t) async {
    await ajuste(t, 'Importar extrato ou planilha');
    await tocar(t, botao('Escolher arquivo'));
  }

  testWidgets('arquivo sem sinal: só importa depois de dizer o lado (C2)', (
    t,
  ) async {
    await abrir(
      t,
      extrato:
          'Data;Descrição;Valor\n05/12/2026;MERCADO X;120,50\n06/12/2026;CAFÉ;xx\n',
    );
    await importar(t);
    expect(
      find.textContaining('não diz se o dinheiro saiu ou entrou'),
      findsOneWidget,
    );
    expect(find.textContaining('1 linha não foi lida'), findsOneWidget);
    await tocar(t, botao('Importar'));
    expect(find.text('Escolha uma opção para importar'), findsOneWidget);
    await tocar(t, botao('Saiu, é gasto'));
    await tocar(t, botao('Importar'));
    final feito = (await salvos()).single;
    expect((feito['ehEntrada'], feito['centavos']), (false, 12050));
  });

  testWidgets('fatura com dois cartões exige dizer qual (C2)', (t) async {
    await abrir(
      t,
      salvo: guardado(
        lancamentos: [gasto('Pão', 10)],
        cartoes: [cartao('Roxo'), cartao('Azul')],
      ),
      extrato: 'date,title,amount\n2026-12-05,Uber,25.90\n',
    );
    await importar(t);
    await tocar(t, botao('Importar'));
    expect(find.text('Escolha uma opção para salvar'), findsOneWidget);
    await tocar(t, botao('Azul'));
    await tocar(t, botao('Importar'));
    final uber = (await salvos()).firstWhere((x) => x['descricao'] == 'Uber');
    expect(uber['ehEntrada'], isFalse);
    expect(uber['cartao'], isNotNull);
  });

  testWidgets('importar mantém o saldo informado e pergunta (G1, M3)', (
    t,
  ) async {
    final c = Carteira()
      ..guardarTodos([gasto('Pão', 10)])
      ..acertarSaldo(500000, hoje, Lado.pessoal);
    await t.idle();
    await abrir(
      t,
      salvo: guardado(lancamentos: c.todas),
      extrato:
          'Data,Valor,Identificador,Descrição\n05/11/2026,-1000.00,a1,Aluguel\n'
          '06/11/2026,-200.00,a2,Mercado\n',
    );
    final antes = await salvos();
    await importar(t);
    await tocar(t, botao('Importar'));
    expect(find.text('Seu saldo mudou?'), findsOneWidget);
    expect(find.text('R\$ 5.000,00'), findsWidgets);
    await tocar(t, botao('Sim, continua'));
    expect(await salvos(), hasLength(4));

    // Desfazer leva embora o importado e o ajuste do saldo.
    await t.tap(find.text('Desfazer'));
    await t.pumpAndSettle();
    String ordem(List l) => ([for (final x in l) jsonEncode(x)]..sort()).join();
    expect(ordem(await salvos()), ordem(antes));
  });

  testWidgets('salário vencido: pergunta se já caiu (A8)', (t) async {
    final salario = Fixa(
      descricao: 'Salário',
      categoria: 'Salário',
      centavos: 300000,
      dia: 5,
      ehEntrada: true,
      inicio: dez,
    );
    for (final (resposta, guardados) in [('Já caiu', 3), ('Ainda não', 2)]) {
      await t.pumpWidget(const SizedBox());
      await abrir(
        t,
        salvo: guardado(lancamentos: [gasto('Pão', 10)], fixas: [salario]),
      );
      await tocar(t, botao('Informar quanto você tem no banco'));
      await digitar(t, '400000');
      await tocar(t, botao('Acertar saldo'));
      expect(find.text('Já caiu na conta?'), findsOneWidget);
      await tocar(t, botao(resposta));
      expect(await salvos(), hasLength(guardados));
      expect(find.text('Saldo total  R\$ 4.000,00'), findsOneWidget);
    }
  });

  // ------------------------------ CARTÃO ------------------------------

  testWidgets('falar com cartão cadastrado pergunta de onde saiu (A2)', (
    t,
  ) async {
    final roxo = cartao('Roxo'), azul = cartao('Azul');
    await abrir(
      t,
      salvo: guardado(
        lancamentos: [gasto('Renda', 900, entrada: true)],
        cartoes: [roxo, azul],
        limites: {'Alimentação': 5000},
      ),
    );
    Future<void> dizer(String texto) async {
      await tocar(t, botao('Falar'));
      await t.enterText(find.byType(EditableText), texto);
      await t.testTextInput.receiveAction(TextInputAction.send);
      await t.pumpAndSettle();
    }

    await dizer('gastei 60 na padaria');
    expect(find.text('De onde saiu esse dinheiro?'), findsOneWidget);
    expect(await salvos(), hasLength(1));
    await tocar(t, botao('Azul'));
    expect(
      (await salvos()).firstWhere((x) => x['descricao'] == 'Padaria')['cartao'],
      azul.codigo,
    );
    // O aviso do limite vem depois do "Desfazer".
    await t.pump(const Duration(seconds: 6));
    await t.pumpAndSettle();
    expect(find.text('Alimentação passou do limite'), findsOneWidget);

    // Quem já disse não é perguntado.
    await dizer('gastei 7 no bar no pix');
    expect(find.byType(FolhaFalar), findsNothing);
    expect((await salvos()).any((x) => x['descricao'] == 'Bar'), isTrue);

    // Mais de um valor possível: mostra os dois.
    await dizer('academia 2 meses 180 pix');
    expect(find.text('Qual destes é o valor?'), findsOneWidget);
    await tocar(t, botao('R\$ 180,00'));
    expect((await salvos()).any((x) => x['centavos'] == 18000), isTrue);
  });

  test('aviso do banco no crédito sem saber o cartão não é certo (M7)', () {
    final chegou = lerAviso(
      'com.nu.production',
      'Compra no crédito aprovada',
      r'Compra de R$ 60,00 APROVADA em PADARIA',
      hoje,
    )!;
    final p = Panorama(
      lista: [],
      fixas: [],
      cartoes: [
        cartao('Roxo', banco: 'nubank'),
        cartao('Ultra', banco: 'nubank'),
      ],
      hoje: hoje,
    );
    final c = conferirChegadas([chegou], p).single;
    expect((c.certa, c.semCartao), (false, true));
  });

  testWidgets('cartão novo exige o dia em que vence e sugere o resto (G7)', (
    t,
  ) async {
    await abrir(t);
    await tocar(t, botao('Cartões'));
    await tocar(t, botao('Novo cartão'));
    await tocar(t, botao('Itaú'));
    await tocar(t, botao('Salvar'));
    expect(find.textContaining('para salvar'), findsOneWidget);
    expect(Carteira().cartoes, isEmpty);
    await tocar(t, botao('5'));
    expect(botao('Fecha dia 28'), findsOneWidget);
    expect(find.textContaining('Sugeri fechar 7 dias antes'), findsOneWidget);
    await tocar(t, botao('Salvar'));
    final p = await SharedPreferences.getInstance();
    final c = (jsonDecode(p.getString('cartoes')!) as List).single as Map;
    expect((c['vencimento'], c['fechamento']), (5, 28));
  });

  test('mudar os dias do cartão não reabre fatura paga (M2)', () {
    final antes = cartao('Roxo', pagas: {DateTime(2026, 11), dez});
    final compras = [
      gasto('Renda', 10000, entrada: true, em: DateTime(2026, 10, 1)),
      gasto('A', 200, em: DateTime(2026, 10, 20), cartao: antes.codigo),
      gasto('B', 400, em: DateTime(2026, 11, 20), cartao: antes.codigo),
      gasto('C', 300, em: DateTime(2026, 12, 20), cartao: antes.codigo),
    ];
    Panorama com(CartaoDeCredito c) =>
        Panorama(lista: compras, fixas: [], cartoes: [c], hoje: hoje);
    expect(com(antes).saldoHoje, 940000);
    for (final (fecha, vence) in [(20, 28), (25, 5), (16, 10)]) {
      final depois = antes.comDias(fechamento: fecha, vencimento: vence);
      final p = com(depois);
      expect(p.saldoHoje, 940000, reason: '$fecha/$vence');
      expect(p.usado(depois), 30000);
      expect(p.compromissos(dez).where((c) => c.atrasado(hoje)), isEmpty);
      // Vai e volta do aparelho sem perder os dias antigos.
      final lido = CartaoDeCredito.deMapa(
        jsonDecode(jsonEncode(depois.paraMapa())) as Map<String, dynamic>,
      );
      expect(com(lido).saldoHoje, 940000);
    }
  });

  test(
    'o estorno do golpe volta para a fatura, com todas as parcelas (M11)',
    () {
      final roxo = cartao('Roxo');
      final c = Carteira()..guardarCartao(roxo);
      final compra = parcelar(gasto('Golpe', 300, cartao: roxo.codigo), 3);
      c.guardarTodos(compra);
      final volta = devolver(compra.first, c.tudo(hoje));
      expect(volta, hasLength(3));
      c.guardarTodos(volta);
      final p = c.panorama(hoje);
      expect(p.faturas().every((f) => f.total == 0), isTrue);
      expect(p.usado(roxo), 0);
      expect(p.saldoHoje, 0);
    },
  );
}

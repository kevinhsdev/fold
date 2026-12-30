// Os achados da revisão independente de 29/12/2026. Cada teste nasceu
// falhando. O "Saldo inicial" em dobro tem um arquivo só dele, e os números
// falados estão em fala_test.dart.

import 'dart:convert';
import 'dart:io' show File;
import 'package:controle_gastos/avisos.dart';
import 'package:controle_gastos/carteira.dart';
import 'package:controle_gastos/conta.dart';
import 'package:controle_gastos/copia.dart';
import 'package:controle_gastos/extrato.dart';
import 'package:controle_gastos/planejamento.dart';
import 'package:controle_gastos/planilha.dart';
import 'package:controle_gastos/plano.dart';
import 'package:controle_gastos/tema.dart';
import 'package:controle_gastos/transacao.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_test.dart' show abrir, ajuste, botao, linhaQue, tocar;
import 'conta_test.dart' show Servidor;
import 'numeros_certos_test.dart' show dez, gasto, guardado, hoje, jan;

Fixa conta(
  String nome,
  int reais,
  int dia, {
  bool automatica = false,
  bool entrada = false,
  DateTime? inicio,
}) => Fixa(
  descricao: nome,
  categoria: 'Moradia',
  centavos: reais * 100,
  dia: dia,
  ehEntrada: entrada,
  automatica: automatica,
  inicio: inicio ?? DateTime(2026, 10),
);

LinhaDoExtrato linha(String nome, int reais, DateTime dia) => LinhaDoExtrato(
  codigoDe('$nome|$dia'),
  nome,
  reais * 100,
  dia,
  ehEntrada: false,
);

Panorama com(
  List<Fixa> fixas, {
  List<Transacao> lista = const [],
  DateTime? em,
}) => Panorama(
  lista: lista,
  fixas: fixas,
  cartoes: const [],
  hoje: em ?? DateTime(2027, 1, 3, 12),
);

List<ItemParaImportar> conferido(List<LinhaDoExtrato> linhas, Panorama p) =>
    conferir(Extrato(linhas, ehCartao: false), p);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Servidor servidor;
  setUp(() {
    relogio = () => hoje;
    SharedPreferences.setMockInitialValues({});
    servidor = Servidor();
  });
  tearDown(() => relogio = DateTime.now);

  (Carteira, Conta) aparelho() {
    final c = Carteira();
    final conta = Conta(c, api: 'http://teste', cliente: servidor.cliente);
    addTearDown(conta.dispose);
    return (c, conta);
  }

  Future<void> entrar(Conta c) async =>
      expect(await c.entrar('ana@teste.com', 'segredo123'), null);

  // -------------------------------------------------------------------
  group('conta fixa mexida antes de sincronizar (achado 4)', () {
    // A conta vence dia 28. Ontem, sem internet, ela entrou sozinha.
    Future<(Carteira, Conta)> lancadaSemInternet() async {
      final (c, conta) = aparelho();
      relogio = () => DateTime(2026, 12, 27, 12);
      await entrar(conta);
      c.guardarFixa(
        Fixa(
          descricao: 'Internet',
          categoria: 'Moradia',
          centavos: 9900,
          dia: 28,
          ehEntrada: false,
          automatica: true,
          inicio: dez,
        ),
      );
      await conta.sincronizar();
      relogio = () => hoje;
      c.lancarAutomaticas(hoje);
      expect(c.todas.single.centavos, 9900);
      expect(servidor.itens, isEmpty);
      return (c, conta);
    }

    test('apagar a conta não leva o que já foi lançado', () async {
      final (c, conta) = await lancadaSemInternet();
      c.apagarFixa(c.fixas.single);
      await conta.sincronizar();
      expect(c.todas.single.centavos, 9900);
      expect(servidor.itens.values.single['valor'], 99.0);
      expect(c.pendentes, 0);
    });

    test('mudar o valor ou deixar de ser automática também não', () async {
      for (final troca in [
        {'valor': 120.0},
        {'automatica': false},
        {'inicio': '2027-01-01'},
      ]) {
        servidor = Servidor();
        final (c, conta) = await lancadaSemInternet();
        c.guardarFixa(Fixa.deMapa({...c.fixas.single.paraMapa(), ...troca}));
        await conta.sincronizar();
        expect(c.todas.single.centavos, 9900, reason: '$troca');
        expect(servidor.itens.values.single['valor'], 99.0, reason: '$troca');
      }
    });

    test('nem fechando o app no meio', () async {
      final (c, _) = await lancadaSemInternet();
      c.apagarFixa(c.fixas.single);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      final (outra, conta) = aparelho();
      await outra.carregar();
      await conta.carregar();
      await conta.sincronizar();
      expect(outra.todas.single.centavos, 9900);
      expect(servidor.itens, hasLength(1));
    });

    test('sem mexer na conta, o outro aparelho continua mandando', () async {
      final (c, conta) = await lancadaSemInternet();
      final fixa = servidor.cadastros['fixas']!.values.single;
      fixa['valor'] = 120.0;
      await conta.sincronizar();
      expect(c.todas.single.centavos, 12000);
    });

    test('o que o outro aparelho apagou não volta', () async {
      final (c, conta) = await lancadaSemInternet();
      await conta.sincronizar();
      expect(servidor.itens, hasLength(1));
      servidor.itens.clear(); // apagado lá
      c.apagarFixa(c.fixas.single);
      await conta.sincronizar();
      expect(c.todas, isEmpty);
    });
  });

  // -------------------------------------------------------------------
  group('conta paga do outro lado da virada do mês (achado 5)', () {
    final aluguel = conta('Aluguel', 1000, 30);

    test('do fim do mês, paga no começo do outro, até na virada do ano', () {
      for (final (vence, pago) in [
        (dez, DateTime(2027, 1, 3, 12)),
        (DateTime(2026, 11), DateTime(2026, 12, 2, 12)),
      ]) {
        final p = com([conta('Aluguel', 1000, 30, inicio: vence)], em: pago);
        final i = conferido([linha('PIX IMOBILIARIA', 1000, pago)], p).single;
        expect((i.fixa?.descricao, i.marcado), ('Aluguel', true));
        final t = i.paraTransacao();
        expect(t.data, pago); // o dinheiro saiu no dia em que saiu
        final depois = com(p.fixas, lista: [t], em: pago);
        bool paga(DateTime m) => depois.compromissos(m).single.pago;
        expect((paga(vence), paga(mesDe(pago))), (true, false));
      }
    });

    test('do começo do mês, paga no fim do anterior', () {
      final luz = conta('Luz', 200, 2, inicio: jan);
      final dia = DateTime(2026, 12, 30, 12);
      final i = conferido([
        linha('ENEL', 200, dia),
      ], com([luz], em: dia)).single;
      expect(i.fixa?.descricao, 'Luz');
      expect(i.paraTransacao().codigo, luz.codigoEm(jan));
    });

    test('mais de 7 dias não é ela', () {
      final p = com([conta('Aluguel', 1000, 26, inicio: dez)]);
      ItemParaImportar em(int dia) =>
          conferido([linha('PIX', 1000, DateTime(2027, 1, dia, 23))], p).single;
      expect(em(2).fixa, isNotNull);
      expect(em(3).fixa, isNull);
    });

    test('a de dezembro já paga: janeiro não ganha baixa à toa', () {
      final p = com([aluguel], lista: [aluguel.em(dez)]);
      final i = conferido([
        linha('PIX', 1000, DateTime(2027, 1, 3, 12)),
      ], p).single;
      expect(i.fixa, isNull);
      expect(i.candidatas, isEmpty);
    });

    test('duas contas possíveis: pergunta, e só marca depois', () {
      final condominio = conta('Condomínio', 1000, 2, inicio: jan);
      final p = com([aluguel, condominio]);
      final i = conferido([
        linha('PIX ENVIADO', 1000, DateTime(2027, 1, 3, 12)),
      ], p).single;
      expect(i.candidatas.map((c) => (c.fixa.descricao, c.mes)), [
        ('Aluguel', dez),
        ('Condomínio', jan),
      ]);
      expect((i.fixa, i.faltaConta, i.marcado), (null, true, false));
      i.escolherConta(i.candidatas.last);
      expect((i.faltaConta, i.marcado), (false, true));
      expect(i.paraTransacao().codigo, condominio.codigoEm(jan));
      i.escolherConta(null); // "Nenhuma"
      expect((i.faltaConta, i.paraTransacao().codigo), (false, i.linha.codigo));
    });

    test('o nome no extrato desfaz a dúvida', () {
      final p = com([aluguel, conta('Condomínio', 1000, 2, inicio: jan)]);
      final i = conferido([
        linha('PAGTO CONDOMINIO JARDIM', 1000, DateTime(2027, 1, 3, 12)),
      ], p).single;
      expect((i.fixa?.descricao, i.faltaConta), ('Condomínio', false));
    });

    test('o aviso do banco com dúvida não entra sozinho', () {
      final c = Chegada(
        linha('Pix para Ana', 1000, DateTime(2027, 1, 3, 12)),
        noCartao: false,
      );
      ChegadaConferida de(List<Fixa> fixas) =>
          conferirChegadas([c], com(fixas)).single;
      expect(de([aluguel]).certa, true);
      expect(
        de([aluguel, conta('Condomínio', 1000, 2, inicio: jan)]).certa,
        false,
      );
    });

    testWidgets('na tela de importar, ela diz qual conta foi', (t) async {
      relogio = () => DateTime(2027, 1, 3, 12);
      await abrir(
        t,
        salvo: guardado(
          lancamentos: [gasto('Pão', 5)],
          fixas: [
            aluguel,
            conta('Condomínio', 1000, 2, inicio: jan),
          ],
        ),
        extrato:
            'Data,Valor,Identificador,Descrição\n'
            '03/01/2027,-1000.00,x1,Pix enviado\n',
      );
      await ajuste(t, 'Importar extrato ou planilha');
      await tocar(t, botao('Escolher arquivo'));
      expect(find.textContaining('Qual conta?'), findsOneWidget);
      expect(find.text('Nenhum marcado'), findsOneWidget);
      await tocar(t, find.text('Pix enviado'));
      await tocar(t, botao('Aluguel de dezembro'));
      expect(find.textContaining('Dá baixa em Aluguel'), findsOneWidget);
      await tocar(t, botao('Importar'));
      final c = Carteira();
      await c.carregar();
      expect(c.todas.map((x) => x.codigo), contains(aluguel.codigoEm(dez)));
    });
  });

  // -------------------------------------------------------------------
  test('a volta da conta não vira diferença na cópia (achado 6)', () async {
    final (c, conta) = aparelho();
    c.guardarTodos([
      gasto('Pão', 5, em: DateTime(2026, 12, 29, 8, 31), trabalho: true),
    ]);
    final copia = lerCopia(utf8.encode(jsonEncode(c.paraCopia(hoje)))).copia!;
    await entrar(conta);
    // A API guarda só o dia: noutro aparelho, a hora é outra.
    SharedPreferences.setMockInitialValues({});
    final (outro, contaDoOutro) = aparelho();
    await entrar(contaDoOutro);
    expect(outro.comparar(copia), (
      novos: 0,
      iguais: 1,
      diferentes: 0,
      soAqui: 0,
    ));
    outro.guardarTodos([
      outro.todas.single.com({
        'data': DateTime(2026, 12, 28).toIso8601String(),
      }),
    ]);
    expect(outro.comparar(copia).diferentes, 1); // outro dia é diferença
  });

  // -------------------------------------------------------------------
  group('sair da conta leva os avisos do banco (achado 7)', () {
    late List<Map<String, Object>> fila;
    final canais =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const canal = MethodChannel('fold/avisos');
    Map<String, Object> aviso(String loja) => {
      'app': 'com.nu.production',
      'titulo': 'Compra aprovada',
      'texto': 'Compra de R\$ 10,00 em $loja no débito',
      'quando': hoje.millisecondsSinceEpoch,
    };
    setUp(() {
      fila = [aviso('Bar')];
      canais.setMockMethodCallHandler(canal, (c) async {
        if (c.method == 'esquecer') fila = fila.sublist(c.arguments as int);
        return switch (c.method) {
          'ativo' => true,
          'ler' => [...fila],
          _ => null,
        };
      });
    });
    tearDown(() => canais.setMockMethodCallHandler(canal, null));

    test('os daqui e os que o Android ainda guardava', () async {
      final avisos = Avisos();
      await avisos.carregar();
      avisos.lancarSozinho(true);
      expect(avisos.chegadas, hasLength(1));
      fila = [aviso('Café')];
      await avisos.esvaziar();
      expect([...avisos.chegadas, ...fila], isEmpty);
      expect(avisos.sozinho, false); // é uma escolha de quem saiu
      final outra = Avisos();
      await outra.carregar();
      expect(outra.chegadas, isEmpty);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('avisos'), isNot(contains('Bar')));
    });

    testWidgets('pela tela', (t) async {
      final (c, contaDela) = aparelho();
      c.guardarTodos([gasto('Pão', 5)]);
      await t.runAsync(() => entrar(contaDela));
      final prefs = await SharedPreferences.getInstance();
      final salvo = {for (final k in prefs.getKeys()) k: prefs.get(k)!};
      await abrir(t, salvo: salvo, cliente: servidor.cliente);
      expect(find.textContaining('Bar'), findsWidgets);
      await tocar(t, botao('Ajustes'));
      await tocar(t, linhaQue('Conta: '));
      await tocar(t, botao('Sair da conta'));
      expect(find.textContaining('Bar'), findsNothing);
      expect(
        (await SharedPreferences.getInstance()).getString('avisos'),
        isNot(contains('Bar')),
      );
    });
  });

  // -------------------------------------------------------------------
  group('desfazer a troca pela cópia devolve tudo (achado 8)', () {
    test('a conferência, o nome e o lado', () {
      final c = Carteira()
        ..chamar('Ana')
        ..separarTrabalho('Ateliê')
        ..verLado(Lado.trabalho)
        ..acertarSaldo(100000, hoje, Lado.pessoal)
        ..conferirSaldo(hoje, Lado.pessoal)
        ..adiarConferencia(hoje, Lado.trabalho);
      final antes = jsonEncode(c.paraCopia(hoje));
      final outra = Carteira()
        ..chamar('Bia')
        ..guardarTodos([gasto('Pão', 5)]);
      final copia = lerCopia(
        utf8.encode(jsonEncode(outra.paraCopia(hoje))),
      ).copia!;
      final volta = c.trazerCopia(copia, trocar: true);
      expect((c.conferidoEm(Lado.pessoal), c.temTrabalho), (null, false));
      volta();
      expect(jsonEncode(c.paraCopia(hoje)), antes);
      expect(c.lado, Lado.trabalho);
      expect(c.conferenciaDeHoje(hoje), null);
    });

    testWidgets('e o tema e "Lançar sem perguntar"', (t) async {
      addTearDown(() => modoDoTema.value = ThemeMode.system);
      final outra = Carteira()..guardarTodos([gasto('Pão', 5)]);
      final mapa = outra.paraCopia(hoje);
      (mapa['preferencias'] as Map)
        ..['escuro'] = true
        ..['lancarSozinho'] = true;
      await t.idle();
      await abrir(
        t,
        salvo: guardado(lancamentos: [gasto('Café', 7)]),
        arquivo: utf8.encode(jsonEncode(mapa)),
      );
      final tema = modoDoTema.value;
      await ajuste(t, 'Importar extrato ou planilha');
      await tocar(t, botao('Escolher arquivo'));
      await tocar(t, botao('Trocar tudo pela cópia'));
      await tocar(t, botao('Sim, trocar tudo'));
      expect(modoDoTema.value, ThemeMode.dark);
      await tocar(t, find.text('Desfazer'));
      expect(modoDoTema.value, tema);
      final prefs = await SharedPreferences.getInstance();
      expect(jsonDecode(prefs.getString('avisos')!)['sozinho'], false);
    });
  });

  // -------------------------------------------------------------------
  // Não olha se o contato já foi preenchido: só se as duas travas existem, e
  // antes de compilar.
  test('sem contato na política, não publica o site nem gera o app', () {
    final site = File('.github/workflows/deploy.yml').readAsStringSync();
    final trava = site.indexOf("grep -n -F '[preencher' docs/PRIVACIDADE.md");
    expect(trava, isPositive);
    expect(trava, lessThan(site.indexOf('flutter build web')));
    final app = File('android/app/build.gradle.kts').readAsStringSync();
    final chama = app.indexOf('faltaNaPolitica()?.let');
    expect(chama, greaterThan(app.indexOf('taskGraph.whenReady')));
    expect(app, contains('"[preencher" !in politica.readText()'));
  });

  // -------------------------------------------------------------------
  group('planilha que a 3.2 leu errado, importada de novo', () {
    // Os códigos abaixo são os que a 3.2 dava: o valor que ELA leu.
    Transacao da32(String aba, String nome, String dia, int leu) => Transacao(
      codigo: codigoDe('planilha|$aba||$dia|$leu|$nome|1'),
      descricao: nome,
      centavos: leu.abs(),
      ehEntrada: leu > 0,
      categoria: 'Outros',
      data: DateTime.parse('${dia}T12:00:00'),
    );
    List<ItemParaImportar> denovo(String texto, List<Transacao> lista) =>
        conferir(
          lerPlanilha(utf8.encode(texto), hoje).single.extrato,
          com(const [], lista: lista, em: hoje),
        );

    test('lista: "1.500" virou 1,50 e agora conserta, sem somar', () {
      const texto =
          'Data;Descrição;Valor\n05/12/2026;ALUGUEL;1.500\n'
          '06/12/2026;PÃO;10,00\n';
      final itens = denovo(texto, [
        da32('Planilha', 'ALUGUEL', '2026-12-05', -150),
        da32('Planilha', 'PÃO', '2026-12-06', -1000),
      ]);
      expect(itens.single.motivo, Motivo.corrigir);
      expect(itens.single.paraTransacao().centavos, 150000);
    });

    test('um mês por coluna também', () {
      const texto = 'Conta;nov/2026;dez/2026\nAluguel;1.500;1.500\n';
      final itens = denovo(texto, [
        da32('Planilha', 'Aluguel', '2026-11-01', -150),
        da32('Planilha', 'Aluguel', '2026-12-01', -150),
      ]);
      expect(itens.map((i) => i.motivo), [Motivo.corrigir, Motivo.corrigir]);
    });

    test('um "(150,00)" novo não troca o código dos outros', () {
      // A 3.2 pulava o valor entre parênteses e lia os demais como gasto.
      // Agora ele é um negativo, e o sinal passa a dizer o lado.
      const texto =
          'Data;Descrição;Valor\n05/12/2026;VENDA;200,00\n'
          '06/12/2026;TAXA;(150,00)\n';
      final itens = denovo(texto, [
        da32('Planilha', 'VENDA', '2026-12-05', -20000),
      ]);
      expect(
        {for (final i in itens) i.linha.descricao: i.motivo},
        {'VENDA': Motivo.corrigir, 'TAXA': Motivo.novo},
      );
    });

    test('a do ano inteiro troca o que entrou errado', () {
      const texto =
          'Conta;nov/2026;dez/2026\nCARTÕES;;\nNubank;300,00;400,00\n'
          'CONTAS;;\nAluguel;1.500;1.500\n';
      final plano = lerPlano(utf8.encode(texto), hoje)!;
      final velha = da32('Planilha', 'Aluguel', '2026-12-01', -150);
      expect(plano.trouxe(velha), true);
      final c = Carteira()..guardarTodos([velha]);
      c.aplicarPlano(plano, hoje);
      expect(
        c.todas.where((t) => t.descricao == 'Aluguel').map((t) => t.centavos),
        [150000], // novembro; o de dezembro fica a pagar
      );
      expect(c.todasFixas.single.centavos, 150000);
    });

    test('CSV do banco com dólar e real: a 3.2 lia a primeira coluna', () {
      const texto =
          'Data,Descrição,Valor (em US\$),Valor (em R\$)\n'
          '05/12/2026,LOJA,"10,00","55,00"\n';
      final e = lerExtrato(utf8.encode(texto))!;
      expect(e.linhas.single.codigo, codigoDe('||2026-12-05|1000|LOJA|1'));
      expect(e.linhas.single.centavos, 5500);
    });
  });
}

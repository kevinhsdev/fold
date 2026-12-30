// Cada coisa que vem de fora vai para o seu lugar: o que já aconteceu, o que
// ainda vai vencer e o que volta todo mês. Os números são inventados.

import 'dart:convert';
import 'package:controle_gastos/carteira.dart';
import 'package:controle_gastos/extrato.dart';
import 'package:controle_gastos/organizar.dart';
import 'package:controle_gastos/planejamento.dart';
import 'package:controle_gastos/planilha.dart';
import 'package:controle_gastos/plano.dart';
import 'package:controle_gastos/transacao.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_test.dart' show abrir, botao, tocar, ajuste, salvos, semCartao;

final hoje = DateTime(2026, 12, 30, 10);
final nov = DateTime(2026, 11), dez = DateTime(2026, 12);
final jan = DateTime(2027), fev = DateTime(2027, 2), mar = DateTime(2027, 3);

Panorama com({
  List<Transacao> lista = const [],
  List<Fixa> fixas = const [],
  DateTime? em,
}) => Panorama(lista: lista, fixas: fixas, cartoes: const [], hoje: em ?? hoje);
Panorama ver(Carteira c, [DateTime? em]) => c.tudo(em ?? hoje);

List<ItemParaImportar> banco(String csv, [Panorama? p]) {
  p ??= com();
  final itens = conferir(lerExtrato(utf8.encode(csv))!, p);
  marcarTodoMes(itens, p);
  return itens;
}

List<ItemParaImportar> banco_(Carteira c, String csv) => banco(csv, ver(c));

List<ItemParaImportar> anotada(String csv, [Panorama? p]) {
  p ??= com();
  final itens = conferir(lerPlanilha(utf8.encode(csv), hoje).single.extrato, p);
  marcarTodoMes(itens, p);
  return itens;
}

const doAno = '''
Item;Dia;nov/26;dez/26;jan/27;fev/27;mar/27
ENTRADAS;;;;;;
Salário;5;3000;3000;3000;3000;3000
CARTÕES DE CRÉDITO;;;;;;
Nubank;18;500;400;300;;
CONTAS;;;;;;
Empréstimo;28;700;700;700;700;
Luz;10;100;120;130;120;110
Dentista;12;;;300;;
''';
Plano plano([String texto = doAno]) => lerPlano(utf8.encode(texto), hoje)!;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    relogio = () => hoje;
  });
  tearDown(() => relogio = DateTime.now);

  group('planilha do ano', () {
    test('o empréstimo fica a pagar, e não como gasto', () {
      final c = Carteira()..aplicarPlano(plano(), hoje);
      final gastos = c.todas.where((t) => t.descricao == 'Empréstimo');
      expect(gastos.map((t) => mesDe(t.data)), [nov]); // só o que já passou
      Compromisso em(DateTime m) =>
          ver(c).compromissos(m).firstWhere((x) => x.titulo == 'Empréstimo');
      expect((em(dez).pago, em(dez).centavos), (false, 70000));
      expect((em(jan).pago, em(jan).vencimento.day), (false, 28));
      // Passou o dia e ninguém marcou: continua a pagar.
      final depois = ver(c, DateTime(2027, 2, 3)).compromissos(fev);
      expect(depois.where((x) => x.titulo == 'Empréstimo'), hasLength(3));
    });

    test('salário e contas viram contas fixas; dívida tem fim', () {
      final c = Carteira()..aplicarPlano(plano(), hoje);
      Fixa de(String nome) =>
          c.todasFixas.firstWhere((f) => f.descricao == nome);
      expect((de('Salário').ehEntrada, de('Salário').fim), (true, null));
      expect(de('Salário').dia, 5);
      expect(de('Empréstimo').fim, fev);
      expect((de('Dentista').umaVez, de('Dentista').inicio), (true, jan));
    });

    test('valor que muda: cada mês com o seu, e o total bate', () {
      final p = plano();
      final c = Carteira()..aplicarPlano(p, hoje);
      final previstos = ver(c).previstos(mar);
      int luz(DateTime m) => previstos
          .singleWhere((t) => t.descricao == 'Luz' && mesDe(t.data) == m)
          .centavos;
      expect([dez, jan, fev, mar].map(luz), [12000, 13000, 12000, 11000]);
      for (final m in [jan, fev, mar]) {
        final fora = doMes(previstos, m);
        expect(
          somar(fora, entrada: false) +
              ver(c)
                  .faturas()
                  .where((f) => f.mes == m)
                  .fold<int>(0, (s, f) => s + f.total),
          p.total(m).sai,
          reason: '$m',
        );
        expect(somar(fora, entrada: true), p.total(m).entra);
      }
    });

    test('marcar o que já foi pago, e trazer de novo sem perder nem somar', () {
      final p = plano();
      final c = Carteira()..prepararPlano(p, hoje);
      p.contas.firstWhere((x) => x.nome == 'Luz').pago = true;
      c.aplicarPlano(p, hoje);
      bool paga(DateTime m, [DateTime? em]) => ver(
        c,
        em,
      ).compromissos(m).firstWhere((x) => x.titulo == 'Luz' && x.mes == m).pago;
      expect(paga(dez), true);
      final (n, f) = (c.todas.length, c.todasFixas.length);
      c.aplicarPlano(plano(), hoje);
      expect((c.todas.length, c.todasFixas.length), (n, f));
      expect(paga(dez), true);
      // A planilha mudou o valor de janeiro: dezembro continua pago.
      c.aplicarPlano(plano(doAno.replaceFirst('130', '999')), hoje);
      expect(paga(dez), true);
      expect(paga(jan), false);
      expect(c.todas.length, n);
    });

    test('trazida em fevereiro: o que ela pagou não entra duas vezes', () {
      final c = Carteira()..aplicarPlano(plano(), hoje);
      final luz = c.todasFixas.firstWhere(
        (f) => f.descricao == 'Luz' && f.valeEm(jan),
      );
      c.guardarTodos([luz.em(jan)]);
      final depois = DateTime(2027, 2, 15);
      c.aplicarPlano(lerPlano(utf8.encode(doAno), depois)!, depois);
      final deJan = c.todas.where(
        (t) => mesDe(t.data) == jan && t.cartao == null,
      );
      expect(deJan.map((t) => t.descricao), ['Luz']);
      // O empréstimo de janeiro ela não marcou: ainda está em aberto.
      expect(
        ver(c, depois)
            .compromissos(fev)
            .where((x) => x.titulo == 'Empréstimo' && x.mes == jan),
        hasLength(1),
      );
    });

    test('o que a 3.2 lançou como gasto vira a pagar, e dá para desfazer', () {
      final p = plano();
      final antigas = p.lancamentos; // era assim que a 3.2 guardava
      final c = Carteira()..guardarTodos(antigas);
      final volta = c.aplicarPlano(p, hoje);
      expect(
        c.todas.where((t) => t.cartao == null && !mesDe(t.data).isBefore(dez)),
        isEmpty,
      );
      volta();
      expect(c.todas, hasLength(antigas.length));
      expect(c.todasFixas, isEmpty);
    });

    test('o salário que ela já cadastrou não vira dois', () {
      final meu = Fixa(
        descricao: 'Salário',
        categoria: 'Salário',
        centavos: 310000,
        dia: 6,
        ehEntrada: true,
        inicio: dez,
      );
      final c = Carteira()
        ..guardarFixa(meu)
        ..aplicarPlano(plano(), hoje);
      expect(c.todasFixas.where((f) => f.ehEntrada).single.codigo, meu.codigo);
    });

    test('sem cartão nenhum também vale; a lista com data, não', () {
      final semCartao = doAno.replaceAll(RegExp('CART.*\n|Nubank.*\n'), '');
      expect(lerPlano(utf8.encode(semCartao), hoje), isNull);
      final p = lerPlano(utf8.encode(semCartao), hoje, aba: 'Planilha')!;
      expect(p.contas.map((c) => c.nome), hasLength(4));
      const lista = 'Data;Item;Valor\n01/12/2026;Pão;5\n';
      expect(lerPlano(utf8.encode(lista), hoje, aba: 'Planilha'), isNull);
    });
  });

  group('lista com data', () {
    const texto =
        'Vencimento;Descrição;Valor;Situação\n'
        '10/12/2026;Mercado;200,00;Pago\n'
        '20/12/2026;Empréstimo;500,00;A pagar\n'
        '20/01/2027;Empréstimo;500,00;\n'
        '20/02/2027;Empréstimo;500,00;\n'
        '15/01/2027;Dentista;300,00;\n';

    test('data futura e "a pagar" vão para Contas', () {
      final itens = anotada(texto);
      expect(
        [
          for (final i in itens)
            if (!i.pendente) i.linha.descricao,
        ],
        ['Mercado'],
      );
      final fixas = contasDosItens(itens, hoje);
      final emprestimo = fixas.firstWhere((f) => f.descricao == 'Empréstimo');
      expect((emprestimo.inicio, emprestimo.fim), (dez, fev));
      expect(fixas.firstWhere((f) => f.descricao == 'Dentista').umaVez, true);
    });

    test('importar de novo não repete', () {
      final itens = anotada(texto);
      final p = com(
        lista: [
          for (final i in itens)
            if (!i.pendente) i.paraTransacao(),
        ],
        fixas: contasDosItens(itens, hoje),
      );
      expect(anotada(texto, p), isEmpty);
    });

    test('aba "Contas a pagar" nunca é gasto feito', () {
      final e = Extrato(
        [
          LinhaDoExtrato(
            'a',
            'Loja',
            100,
            DateTime(2026, 12, 1),
            ehEntrada: false,
            pendente: true,
          ),
        ],
        ehCartao: false,
        planilha: true,
      );
      expect(conferir(e, com()).single.pendente, true);
    });
  });

  group('extrato do banco', () {
    const texto =
        'Data,Valor,Identificador,Descrição\n'
        '05/12/2026,3000.00,a1,Salário Empresa\n'
        '10/12/2026,-700.00,a2,Pagamento Empréstimo\n'
        '11/12/2026,2000.00,a3,Crédito de empréstimo\n'
        '12/12/2026,-500.00,a4,Aplicação RDB\n'
        '13/12/2026,120.00,a5,Resgate RDB\n'
        '14/12/2026,-90.00,a6,Mercado Central\n';

    test('salário e parcela do empréstimo vão também para contas fixas', () {
      final itens = banco(texto);
      expect(
        {
          for (final i in itens)
            if (i.todoMes) i.linha.descricao,
        },
        {'Salário Empresa', 'Pagamento Empréstimo'},
      );
      final fixas = contasDosItens(itens, hoje);
      expect(fixas.map((f) => (f.dia, f.inicio)), {(5, jan), (10, jan)});
    });

    test('dinheiro guardado não é gasto nem renda', () {
      final fora = [
        for (final i in banco(texto))
          if (i.motivo == Motivo.guardado) (i.linha.descricao, i.marcado),
      ];
      expect(
        fora,
        unorderedEquals([('Aplicação RDB', false), ('Resgate RDB', false)]),
      );
    });

    test('três meses iguais é todo mês; compra repetida e parcela, não', () {
      const meses =
          'Data,Valor,Identificador,Descrição\n'
          '08/10/2026,-800.00,b1,Pix enviado - MARIA\n'
          '08/11/2026,-800.00,b2,Pix enviado - MARIA\n'
          '08/12/2026,-800.00,b3,Pix enviado - MARIA\n'
          '08/10/2026,-50.00,c1,Loja 1/5\n'
          '08/11/2026,-50.00,c2,Loja 2/5\n'
          '08/12/2026,-50.00,c3,Loja 3/5\n'
          '02/12/2026,-30.00,d1,Padaria\n'
          '09/12/2026,-30.00,d2,Padaria\n';
      final itens = banco(meses).where((i) => i.todoMes).toList();
      expect(itens.single.linha.data, DateTime(2026, 12, 8, 12));
    });

    test('a luz com outro valor dá baixa pela conta de mesmo nome', () {
      final luz = Fixa(
        descricao: 'Luz',
        categoria: 'Moradia',
        centavos: 12000,
        dia: 10,
        ehEntrada: false,
        inicio: dez,
      );
      final i = banco(
        'Data,Valor,Identificador,Descrição\n'
        '11/12/2026,-134.50,a1,Conta de luz\n',
        com(fixas: [luz]),
      ).single;
      expect(i.paraTransacao().codigo, luz.codigoEm(dez));
      expect((i.paraTransacao().centavos, i.todoMes), (13450, false));
    });

    test('colunas "Entrada" e "Saída", sem as linhas de saldo', () {
      final e = lerExtrato(
        utf8.encode(
          'Data Lançamento;Título;Descrição;Entrada(R\$);Saída(R\$)\n'
          '01/12/2026;Saldo;Saldo anterior;900,00;0,00\n'
          '02/12/2026;Pix;Pix recebido de ANA;80,00;0,00\n'
          '03/12/2026;Compra;PADARIA;0,00;12,50\n',
        ),
      )!;
      expect(e.linhas.map((l) => l.comSinal), [8000, -1250]);
    });
  });

  group('planilha e extrato juntos', () {
    const banco =
        'Data,Valor,Identificador,Descrição\n'
        '18/11/2026,3000.00,a1,Salário Empresa\n'
        '12/11/2026,-113.40,a2,Conta de luz\n'
        '30/11/2026,-700.00,a3,Pagamento Banco X\n'
        '18/11/2026,-500.00,a4,Pagamento de fatura\n'
        '20/11/2026,-45.00,a5,Padaria\n'
        '07/12/2026,3000.00,b1,Salário Empresa\n'
        '11/12/2026,-134.50,b2,Conta de luz\n'
        '28/12/2026,-700.00,b3,Pagamento Banco X\n'
        '29/12/2026,-45.00,b4,Padaria\n';
    void extrato(Carteira c) => c.guardarTodos([
      for (final i in banco_(c, banco))
        if (i.marcado) i.paraTransacao(),
    ]);
    // Um salário, uma luz e um empréstimo por mês, e as duas da padaria.
    void confere(Carteira c) {
      final fora = c.todas.where((t) => t.cartao == null);
      expect(
        [
          for (final m in [nov, dez]) doMes(fora.toList(), m).length,
        ],
        [4, 4],
        reason: fora.map((t) => '${t.data} ${t.descricao}').join('\n'),
      );
      expect(
        ver(c)
            .compromissos(dez)
            .where((x) => !x.pago && x.fixa != null)
            .map((x) => x.titulo),
        isEmpty,
      );
    }

    test('a planilha e depois o extrato, e os dois de novo', () {
      final c = Carteira()..aplicarPlano(plano(), hoje);
      extrato(c);
      confere(c);
      extrato(c);
      confere(c);
      c.aplicarPlano(plano(), hoje);
      confere(c);
      extrato(c);
      confere(c);
    });

    test('o extrato e depois a planilha, e os dois de novo', () {
      final c = Carteira()
        ..guardarCartao(plano().cartoes.single); // a fatura já é conhecida
      extrato(c);
      int emDinheiro() => c.todas
          .where((t) => t.cartao == null)
          .fold(0, (s, t) => s + t.comSinal);
      final antes = emDinheiro();
      final volta = c.aplicarPlano(plano(), hoje);
      confere(c);
      extrato(c);
      confere(c);
      expect(emDinheiro(), antes);
      volta();
      expect(c.todasFixas, isEmpty);
    });
  });

  test('frases sobre o que ainda vai acontecer', () {
    DateTime dia(String s) => soDia(lerFrase(s, hoje)!.data);
    expect(dia('pagar dentista 300 dia 12'), DateTime(2027, 1, 12));
    expect(dia('paguei dentista 300 dia 12'), DateTime(2026, 12, 12));
    expect(dia('mercado 50 amanhã'), DateTime(2026, 12, 31));
    final r = lerFrase('vou receber 500 dia 5', hoje)!;
    expect((r.ehEntrada, soDia(r.data)), (true, DateTime(2027, 1, 5)));
  });

  // -------------------------------------------------------------------
  Future<List> fixasSalvas() async {
    final prefs = await SharedPreferences.getInstance();
    return jsonDecode(prefs.getString('fixas') ?? '[]') as List;
  }

  testWidgets('gasto com data de janeiro fica a pagar, e muda de data', (
    t,
  ) async {
    await abrir(t);
    await t.tap(botao('Novo lançamento'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(EditableText).last, 'Dentista');
    await t.pumpAndSettle();
    for (final n in ['3', '0', '0', '0', '0']) {
      await tocar(t, botao(n));
    }
    await semCartao(t);
    await tocar(t, botao('Data: Hoje'));
    await tocar(t, botao('Próximo mês').last);
    await tocar(t, botao('Próximo mês').last);
    await tocar(t, botao('12 de fevereiro'));
    expect(find.text('Deixar a pagar'), findsOneWidget);
    await tocar(t, botao('Salvar'));
    expect(await salvos(), isEmpty);
    final f = (await fixasSalvas()).single as Map;
    expect((f['inicio'], f['fim'], f['dia']), ('2027-02-01', '2027-02-01', 12));

    await tocar(t, botao('Contas'));
    await tocar(t, find.text('Marcadas para uma vez'));
    await tocar(t, find.text('Dentista').last);
    await tocar(t, botao('Data: 12 de fev de 2027'));
    await tocar(t, botao('20 de fevereiro'));
    await tocar(t, botao('Salvar'));
    expect(((await fixasSalvas()).single as Map)['dia'], 20);
  });

  testWidgets('conferir a planilha: marca o que pagou, o resto fica a pagar', (
    t,
  ) async {
    await abrir(t, extrato: doAno);
    await ajuste(t, 'Importar extrato ou planilha');
    await tocar(t, botao('Escolher arquivo'));
    expect(find.text('Isto vai para Contas'), findsOneWidget);
    await tocar(t, botao('Salário: já recebi em dezembro'));
    await tocar(t, botao('Trazer tudo'));
    final deDez = [
      for (final m in (await salvos()))
        if (m['cartao'] == null && '${m['data']}'.startsWith('2026-12'))
          m['descricao'],
    ];
    expect(deDez, ['Salário']);
    expect(await fixasSalvas(), isNotEmpty);
  });

  testWidgets('conferir o extrato: cada coisa debaixo do seu lugar', (t) async {
    await abrir(
      t,
      extrato:
          'Data,Valor,Identificador,Descrição\n'
          '05/12/2026,3000.00,a1,Salário Empresa\n'
          '14/12/2026,-90.00,a6,Mercado Central\n',
    );
    await ajuste(t, 'Importar extrato ou planilha');
    await tocar(t, botao('Escolher arquivo'));
    expect(find.text('Todo mês'), findsOneWidget);
    expect(find.text('Já aconteceu'), findsOneWidget);
    await tocar(t, find.text('Mercado Central'));
    await tocar(t, botao('Ainda vou pagar'));
    expect(find.text('Ainda vai acontecer'), findsOneWidget);
    await tocar(t, botao('Importar'));
    expect(await salvos(), hasLength(1));
    expect(await fixasSalvas(), hasLength(2));
  });
}

// Os textos aqui são exemplos de como os bancos COSTUMAM escrever; nenhum
// banco publica o formato. Ao ver um aviso real diferente, acrescente-o.

import 'package:controle_gastos/avisos.dart';
import 'package:controle_gastos/planejamento.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _quando = DateTime(2026, 12, 26, 14, 30);
Chegada? ler(String titulo, String texto, [String app = 'com.nu.production']) =>
    lerAviso(app, titulo, texto, _quando);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('entende compras, débito e Pix', () {
    void confere(
      Chegada? c,
      String nome,
      int centavos, {
      int vezes = 1,
      bool noCartao = true,
      bool entrada = false,
    }) {
      expect(c, isNotNull, reason: nome);
      expect(
        (c!.linha.descricao, c.linha.centavos, c.vezes),
        (nome, centavos, vezes),
      );
      expect(
        (c.noCartao, c.linha.ehEntrada),
        (noCartao, entrada),
        reason: nome,
      );
    }

    confere(
      ler(
        'Compra no crédito aprovada',
        r'Compra de R$ 52,90 APROVADA em PADARIA BOM PAO para o cartão com final 1234.',
      ),
      'Padaria Bom Pao',
      5290,
    );
    confere(
      ler(
        'Compra aprovada',
        'R\$\u00A0300,00 em Farmácia, em 3x de R\$ 100,00. Limite disponível: R\$ 700,00. Não reconhece? Bloqueie o cartão pelo app.',
      ),
      'Farmácia',
      30000,
      vezes: 3,
    );
    confere(
      ler('Cartão', r'Você comprou em 10x de R$ 50,00 na Loja do Zé.'),
      'Loja do Zé',
      50000,
      vezes: 10,
    );
    confere(
      ler('', r'Compra aprovada no cartão final 1234 de R$ 1.200,00 em LOJA'),
      'Loja',
      120000,
    );
    confere(
      ler(
        '',
        'Compra no crédito aprovada no valor de 2 reais em mercado simpatia',
      ),
      'Mercado simpatia',
      200,
    );
    confere(
      ler('Compra no débito aprovada', r'R$ 18,50 em Padaria São João'),
      'Padaria São João',
      1850,
      noCartao: false,
    );
    confere(
      ler('Pix enviado', r'Você enviou um Pix de R$ 40,00 para Ana Souza.'),
      'Ana Souza',
      4000,
      noCartao: false,
    );
    confere(
      ler('Pix recebido', r'Você recebeu um Pix de R$ 1.000 de Maria Lima.'),
      'Maria Lima',
      100000,
      noCartao: false,
      entrada: true,
    );
    // Sem o nome da loja, o valor ainda serve.
    confere(ler('Compra aprovada', r'Valor: R$ 9,90'), 'Compra', 990);
  });

  test('ignora o que não mexeu no dinheiro', () {
    for (final (titulo, texto) in [
      ('Compra recusada', r'Compra de R$ 50,00 em LOJA recusada'),
      ('Compra não aprovada', r'R$ 50,00 em LOJA'),
      ('Estorno', r'O estorno da compra de R$ 50,00 em LOJA foi feito'),
      ('Sua fatura fechou', r'O valor é R$ 890,00 e vence dia 10'),
      ('Oferta', r'Ganhe R$ 20,00 na próxima compra acima de R$ 100,00'),
      ('Parcele', r'Parcele sua compra de R$ 100,00 em até 12x'),
      ('Pix agendado', r'Pix de R$ 80,00 para Ana'),
      ('Compra aprovada', 'Veja os detalhes no app'),
      ('Bom dia', r'Você tem R$ 200,00 guardados'),
    ]) {
      expect(ler(titulo, texto), isNull, reason: titulo);
    }
  });

  test('reconhece o banco pelo app e o cartão quando só há um', () {
    expect(bancoDoApp('com.itau'), 'itau');
    expect(bancoDoApp('br.com.bb.android'), 'bb');
    expect(bancoDoApp('br.com.companhia'), null);
    final roxo = CartaoDeCredito(
      nome: 'Roxinho',
      banco: 'nubank',
      fechamento: 3,
      vencimento: 10,
    );
    final compra = ler('Compra aprovada', r'R$ 10,00 em Bar')!;
    expect(compra.cartaoEm([roxo]), roxo.codigo);
    expect(
      compra.cartaoEm([
        roxo,
        CartaoDeCredito.deMapa({...roxo.paraMapa(), 'codigo': 'x'}),
      ]),
      null,
    );
    expect(compra.cartaoEm([]), null);
  });

  test('sem saber o cartão, não lança sem perguntar', () {
    final itens = conferirChegadas([
      ler('Compra aprovada', r'R$ 10,00 em Bar')!,
      ler('Pix enviado', r'Pix enviado de R$ 7,00 para Ana')!,
    ], Panorama(lista: [], fixas: [], cartoes: [], hoje: _quando));
    expect(itens.map((i) => i.certa), unorderedEquals([false, true]));
    final compra = itens.firstWhere((i) => i.chegada.noCartao)
      ..escolhido = true;
    expect(compra.certa, true);
  });

  test('busca do Android, não repete e só esquece depois de guardar', () async {
    SharedPreferences.setMockInitialValues({});
    Map aviso(int minuto, [String loja = 'Café']) => {
      'app': 'com.nu.production',
      'titulo': 'Compra aprovada',
      'texto': 'R\$ 5,00 em $loja',
      'quando': _quando.add(Duration(minutes: minuto)).millisecondsSinceEpoch,
    };
    // O mesmo aviso repetido em 1 minuto, e outro café igual 3 horas depois.
    var fila = [aviso(0), aviso(1), aviso(180), aviso(200, 'Bar')];
    final chamadas = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('fold/avisos'), (
          c,
        ) async {
          chamadas.add(c.method);
          if (c.method == 'esquecer') {
            final salvo = (await SharedPreferences.getInstance()).getString(
              'avisos',
            );
            expect(salvo, contains('Bar'));
            fila = fila.sublist(c.arguments as int);
          }
          return switch (c.method) {
            'ativo' => true,
            'ler' => fila,
            _ => null,
          };
        });
    final avisos = Avisos();
    await avisos.carregar();
    expect(avisos.ativo, true);
    expect(avisos.chegadas.map((c) => c.linha.descricao), [
      'Bar',
      'Café',
      'Café',
    ]);
    expect(fila, isEmpty);

    avisos.tirar([avisos.chegadas.first.linha.codigo]);
    fila = [aviso(200, 'Bar')]; // o Android mandou de novo
    await avisos.buscar();
    expect(avisos.chegadas.length, 2);
    await Future<void>.delayed(Duration.zero);

    final outra = Avisos();
    await outra.carregar(); // abriu o app de novo
    expect(outra.chegadas.length, 2);
  });
}

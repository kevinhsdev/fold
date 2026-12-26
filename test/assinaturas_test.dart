import 'package:controle_gastos/assinaturas.dart';
import 'package:controle_gastos/transacao.dart';
import 'package:flutter_test/flutter_test.dart';

final _hoje = DateTime(2026, 12, 26);
List<Transacao> mensal(
  String nome,
  List<int> valores, {
  int dia = 12,
  String categoria = 'Lazer',
  int pular = 0,
}) => [
  for (final (i, v) in valores.indexed)
    Transacao(
      descricao: nome,
      centavos: v,
      ehEntrada: false,
      categoria: categoria,
      data: DateTime(2026, 12 - i - pular, dia),
    ),
];

void main() {
  test('acha o que se repete e deixa o resto de fora', () {
    final lista = [
      ...mensal('Netflix 8841', [4490, 3990]),
      ...mensal('Clube do livro', [5000, 5000, 5000]),
      ...mensal('Mercado', [
        16400,
        14200,
        15500,
        13300,
      ]), // todo mês, outro preço
      ...mensal('Aluguel', [90000, 90000, 90000], categoria: 'Moradia'),
      ...mensal('Revista', [2000, 2000, 2000], pular: 3), // cancelada
      ...mensal('Padaria', [1000, 1000], dia: 3), // pouco para ter certeza
    ];
    final achadas = acharAssinaturas(lista, [], _hoje);
    expect(achadas.map((a) => a.chave), ['clube do livro', 'netflix']);
    final netflix = achadas.last;
    expect(netflix.porAno, 4490 * 12);
    expect(netflix.aumento, (quanto: 500, mes: DateTime(2026, 12)));
    expect(achadas.first.aumento, null);
  });

  test('cadastrar vira conta fixa no mês seguinte, e ignorar esconde', () {
    final lista = mensal('Netflix', [4490, 4490]);
    final fixa = acharAssinaturas(lista, [], _hoje).single.paraFixa();
    expect((fixa.dia, fixa.inicio), (12, DateTime(2027)));
    expect(acharAssinaturas(lista, [fixa], _hoje).single.cadastrada, true);
    expect(acharAssinaturas(lista, [], _hoje, ignoradas: {'netflix'}), isEmpty);
  });
}

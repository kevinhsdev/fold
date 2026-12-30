// Testa as contas e a formatação, sem abrir nenhuma tela.

import 'package:controle_gastos/planejamento.dart';
import 'package:controle_gastos/transacao.dart';
import 'package:flutter_test/flutter_test.dart';

Transacao criar(
  int centavos, {
  bool entrada = false,
  DateTime? data,
  String categoria = 'Outros',
}) => Transacao(
  descricao: 'Teste',
  centavos: centavos,
  ehEntrada: entrada,
  categoria: categoria,
  data: data ?? DateTime(2026, 11, 13),
);

void main() {
  test('soma em centavos não perde precisão', () {
    final lista = [
      criar(10, entrada: true),
      criar(20, entrada: true),
      criar(5),
    ];
    expect(somar(lista, entrada: true), 30); // em double, 0.1 + 0.2 != 0.3
    expect(saldo(lista), 25);
  });

  test('salvar e ler de volta não perde nenhum dado', () {
    final t = criar(1250, entrada: true);
    expect(Transacao.deMapa(t.paraMapa()).paraMapa(), t.paraMapa());
  });

  test('lê os lançamentos salvos pela versão 1.0', () {
    final t = Transacao.deMapa({
      'descricao': 'Almoço',
      'valor': 19.99,
      'ehEntrada': false,
      'categoria': 'Alimentação',
      'data': '2026-11-13T10:30:00.000',
    });
    expect(t.centavos, 1999);
    expect(t.data, DateTime(2026, 11, 13, 10, 30));
  });

  test('cada lançamento tem um id só dele', () {
    expect({for (var i = 0; i < 100; i++) novoId()}.length, 100);
  });

  test('formata dinheiro no padrão brasileiro', () {
    expect(formatarDinheiro(5), 'R\$ 0,05');
    expect(formatarDinheiro(99900), 'R\$ 999,00');
    expect(formatarDinheiro(123450), 'R\$ 1.234,50');
    expect(formatarDinheiro(123456700), 'R\$ 1.234.567,00');
    expect(formatarDinheiro(-5000), '− R\$ 50,00');
  });

  test('datas: hoje, ontem na virada do mês e outro ano', () {
    final hoje = DateTime(2026, 12, 1);
    expect(formatarDia(DateTime(2026, 12, 1, 8), hoje), 'Hoje');
    expect(formatarDia(DateTime(2026, 11, 30), hoje), 'Ontem');
    expect(formatarDia(DateTime(2026, 11, 12), hoje), 'qui, 12 de nov');
    expect(formatarDia(DateTime(2025, 11, 12), hoje), '12 de nov de 2025');
  });

  test('meses: virada de ano e fevereiro', () {
    expect(somarMeses(DateTime(2026), -1), DateTime(2025, 12));
    expect(diasNoMes(DateTime(2028, 2)), 29);
    expect(tituloDoMes(DateTime(2025, 12), DateTime(2026, 1)), 'Dezembro 2025');
  });

  test('gasto acumulado ignora entradas e outros meses', () {
    final mes = DateTime(2026, 11);
    final lista = [
      criar(100, data: DateTime(2026, 11, 1)),
      criar(50, data: DateTime(2026, 11, 3)),
      criar(999, entrada: true, data: DateTime(2026, 11, 2)),
      criar(999, data: DateTime(2026, 10, 2)),
    ];
    final panorama = Panorama(
      lista: lista,
      fixas: const [],
      cartoes: const [],
      hoje: DateTime(2026, 11, 4),
    );
    expect(panorama.acumulado(mes), [100, 100, 150, 150]);
  });

  test('categorias vêm da maior para a menor', () {
    final partes = porCategoria([
      criar(100, categoria: 'Lazer'),
      criar(300, categoria: 'Moradia'),
      criar(150, categoria: 'Lazer'),
      criar(900, categoria: 'Salário', entrada: true),
    ]);
    expect(partes.map((p) => (p.key, p.value)), [
      ('Moradia', 300),
      ('Lazer', 250),
    ]);
  });

  test('parcelas somam o total e respeitam o fim do mês', () {
    expect(dividir(10000, 3), [3334, 3333, 3333]);
    expect(descreverParcelas(10000, 3), '1x de R\$ 33,34 e 2x de R\$ 33,33');
    final compra = parcelar(criar(10000, data: DateTime(2026, 12, 31)), 3);
    expect(compra.map((t) => t.data), [
      DateTime(2026, 12, 31),
      DateTime(2027, 1, 31),
      DateTime(2027, 2, 28),
    ]);
    expect(compra.map((t) => t.parcela!.numero), [1, 2, 3]);
    expect({for (final t in compra) t.codigo}, hasLength(3));
    expect({for (final t in compra) t.parcela!.compra}, hasLength(1));
  });

  test('limite: 80% é perto, exatamente 100% ainda não estourou', () {
    expect(situacaoDoLimite(7999, 10000), Situacao.tranquilo);
    expect(situacaoDoLimite(8000, 10000), Situacao.perto);
    expect(situacaoDoLimite(10000, 10000), Situacao.perto);
    expect(situacaoDoLimite(10001, 10000), Situacao.estourado);
  });

  test('o código é um UUID que a API aceita', () {
    expect(
      novoCodigo(),
      matches(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      ),
    );
  });
}

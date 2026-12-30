// =====================================================================
// assinaturas.dart: acha nos lançamentos o que é cobrado todo mês.
// Só regra, sem tela: mesmo nome, uma vez por mês, quase sempre igual.
// =====================================================================

import 'extrato.dart' show simplificar;
import 'planejamento.dart';
import 'transacao.dart';

class Assinatura {
  final String chave; // o nome sem acento nem números
  final List<Transacao> cobrancas; // da mais nova para a mais antiga
  final bool cadastrada; // já é uma conta fixa
  Assinatura(this.chave, this.cobrancas, {required this.cadastrada});

  Transacao get ultima => cobrancas.first;
  int get porMes => ultima.centavos;
  int get porAno => porMes * 12;

  // O último aumento, se foi nos seis meses mais recentes.
  ({int quanto, DateTime mes})? get aumento {
    for (var i = 0; i < cobrancas.length - 1 && i < 6; i++) {
      final diferenca = cobrancas[i].centavos - cobrancas[i + 1].centavos;
      if (diferenca > 0) {
        return (quanto: diferenca, mes: mesDe(cobrancas[i].data));
      }
      if (diferenca < 0) return null;
    }
    return null;
  }

  // A regra que passa a lembrar dela, a partir do mês seguinte à última.
  Fixa paraFixa() => Fixa(
    descricao: ultima.descricao,
    categoria: ultima.categoria,
    centavos: porMes,
    dia: ultima.data.day,
    ehEntrada: false,
    inicio: somarMeses(mesDe(ultima.data), 1),
    cartao: ultima.cartao,
  );
}

// Serviços conhecidos: duas cobranças já bastam.
const _servicos =
    'netflix spotify youtube disney hbo max prime amazon globoplay deezer '
    'apple icloud google one microsoft office xbox playstation canva adobe '
    'chatgpt openai claude anthropic smartfit gympass wellhub totalpass '
    'crunchyroll paramount telecine audible kindle duolingo dropbox notion '
    'streaming assinatura mensalidade';
final _conhecidos = _servicos.split(' ').toSet();

// Todo mês e sempre igual, mas ninguém "assina": é conta da casa ou dívida.
final _daCasa =
    'aluguel condominio imobiliaria luz energia agua gas iptu ipva '
            'financiamento emprestimo consorcio faculdade escola creche'
        .split(' ')
        .toSet();

String chaveDaAssinatura(String descricao) =>
    simplificar(descricao).replaceAll(RegExp('[^a-z]+'), ' ').trim();

// ponytail: só cobrança mensal. Anual e semanal ficam de fora até alguém ter
// mais de um ano de histórico no app.
List<Assinatura> acharAssinaturas(
  Iterable<Transacao> lista,
  Iterable<Fixa> fixas,
  DateTime hoje, {
  Set<String> ignoradas = const {},
}) {
  final grupos = <String, List<Transacao>>{};
  for (final t in lista) {
    // Aluguel, luz e internet já são contas da casa, não assinaturas.
    if (t.ehEntrada || t.parcela != null || t.categoria == 'Moradia') continue;
    if (t.data.isAfter(hoje)) continue;
    final chave = chaveDaAssinatura(t.descricao);
    if (chave.isEmpty || ignoradas.contains(chave)) continue;
    (grupos[chave] ??= []).add(t);
  }
  final registradas = {
    for (final f in fixas)
      if (f.fim == null || !f.fim!.isBefore(mesDe(hoje)))
        chaveDaAssinatura(f.descricao),
  };
  final achadas = <Assinatura>[];
  for (final MapEntry(key: chave, value: todas) in grupos.entries) {
    todas.sort((a, b) => b.data.compareTo(a.data));
    // Parou de cobrar: não é mais assinatura.
    if (diasAte(todas.first.data, hoje) > 45) continue;
    // Anda para trás enquanto o intervalo for de um mês.
    final seguidas = [todas.first];
    for (final t in todas.skip(1)) {
      final dias = diasAte(t.data, seguidas.last.data);
      if (dias < 25 || dias > 36) break;
      seguidas.add(t);
    }
    final conhecida = chave.split(' ').any(_conhecidos.contains);
    // Pix todo mês para a mesma pessoa é aluguel, mesada: não é assinatura.
    if (!conhecida &&
        (chave.split(' ').any(_daCasa.contains) ||
            nomeCurto(todas.first.descricao) != todas.first.descricao)) {
      continue;
    }
    if (seguidas.length < (conhecida ? 2 : 3)) continue;
    if (!conhecida) {
      // Preço de assinatura quase não muda; mercado do mês, sim.
      var iguais = 0;
      for (var i = 1; i < seguidas.length; i++) {
        if (seguidas[i].centavos == seguidas[i - 1].centavos) iguais++;
      }
      if (iguais * 2 < seguidas.length - 1) continue;
    }
    achadas.add(
      Assinatura(chave, seguidas, cadastrada: registradas.contains(chave)),
    );
  }
  return achadas..sort((a, b) => b.porMes.compareTo(a.porMes));
}

// =====================================================================
// carteira.dart: guarda os lançamentos e salva no aparelho.
// É um ChangeNotifier: quando algo muda, ele avisa e as telas que estão
// "ouvindo" se redesenham.
// =====================================================================

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'transacao.dart';

class Carteira extends ChangeNotifier {
  static const _chave = 'transacoes';

  final List<Transacao> _lista = [];
  bool pronta = false; // já terminou de ler o aparelho?

  List<Transacao> get lista => List.unmodifiable(_lista);
  bool get temExemplos => _lista.any((t) => t.exemplo);

  Future<void> carregar() async {
    final prefs = await SharedPreferences.getInstance();
    final texto = prefs.getString(_chave);
    if (texto != null) {
      try {
        final mapas = (jsonDecode(texto) as List).cast<Map<String, dynamic>>();
        _lista.addAll(mapas.map(Transacao.deMapa).toList());
      } catch (_) {
        // Dados ilegíveis: guarda uma cópia antes que o próximo salvar
        // escreva por cima, e o app abre vazio em vez de travar.
        await prefs.setString('${_chave}_ilegivel', texto);
      }
    }
    _ordenar();
    pronta = true;
    notifyListeners();
  }

  // Cria ou, se o id já existe, substitui.
  void guardar(Transacao t) => _mudar(() {
    _lista.removeWhere((x) => x.id == t.id);
    _lista.add(t);
  });

  void apagar(Transacao t) =>
      _mudar(() => _lista.removeWhere((x) => x.id == t.id));

  // Desfazer: devolve os apagados. A ordem vem da data, então não importa
  // o que mudou na lista nesse meio tempo.
  void restaurar(Iterable<Transacao> apagados) => _mudar(() {
    final ids = _lista.map((t) => t.id).toSet();
    _lista.addAll(apagados.where((t) => !ids.contains(t.id)));
  });

  void limparExemplos() => _mudar(() => _lista.removeWhere((t) => t.exemplo));

  // Seis meses de lançamentos FICTÍCIOS, para ver o app cheio.
  void adicionarExemplos(DateTime hoje) => _mudar(() {
    const modelo = [
      // dia, descrição, categoria, reais, entrada?
      (1, 'Ônibus', 'Transporte', 88, false),
      (2, 'Mercado', 'Alimentação', 164, false),
      (4, 'Farmácia', 'Saúde', 47, false),
      (5, 'Salário', 'Salário', 1850, true),
      (6, 'Conta de luz', 'Moradia', 132, false),
      (8, 'Cinema', 'Lazer', 56, false),
      (10, 'Internet', 'Moradia', 99, false),
      (11, 'Livro de Java', 'Estudos', 74, false),
      (13, 'Almoço', 'Alimentação', 38, false),
      (15, 'Logo para um amigo', 'Freela', 320, true),
      (16, 'Mercado', 'Alimentação', 142, false),
      (18, 'Uber', 'Transporte', 27, false),
      (20, 'Show', 'Lazer', 110, false),
      (22, 'Padaria', 'Alimentação', 23, false),
      (24, 'Curso online', 'Estudos', 60, false),
      (25, 'Presente de Natal', 'Outros', 85, false),
      (27, 'Pizza', 'Alimentação', 64, false),
    ];
    // Cada mês gasta um pouco diferente, senão o gráfico fica repetido.
    const ritmo = [94, 108, 82, 117, 90, 103];
    for (var m = 0; m < 6; m++) {
      final mes = somarMeses(mesDe(hoje), -m);
      for (final (dia, descricao, categoria, reais, entrada) in modelo) {
        if (m == 0 && dia > hoje.day) continue; // nada no futuro
        if (categoria == 'Outros' && mes.month != 12) continue;
        _lista.add(
          Transacao(
            descricao: descricao,
            centavos: entrada ? reais * 100 : reais * ritmo[(m + dia) % 6],
            ehEntrada: entrada,
            categoria: categoria,
            data: DateTime(mes.year, mes.month, dia, 9),
            exemplo: true,
          ),
        );
      }
    }
  });

  void _mudar(VoidCallback mudanca) {
    mudanca();
    _ordenar();
    notifyListeners();
    _salvar();
  }

  // Mais novo primeiro; no mesmo instante, o último criado.
  void _ordenar() => _lista.sort((a, b) {
    final porData = b.data.compareTo(a.data);
    return porData != 0 ? porData : b.id.compareTo(a.id);
  });

  Future<void> _salvar() async {
    final texto = jsonEncode(_lista.map((t) => t.paraMapa()).toList());
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_chave, texto);
  }
}

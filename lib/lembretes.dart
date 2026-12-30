// =====================================================================
// lembretes.dart: o que o celular lembra com o app fechado: conta que vence
// amanhã ou hoje, fatura que fechou e o prazo para contestar um Pix.
// Aqui se decide O QUE lembrar e QUANDO. Quem agenda e mostra é Lembretes.kt,
// no próprio aparelho, sem internet. Só existe no Android.
// =====================================================================

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'aparelho.dart';
import 'descobertas.dart';
import 'planejamento.dart';
import 'transacao.dart';

// Um aviso por manhã, com tudo daquele dia. Nenhum valor em dinheiro entra
// aqui: a frase pode aparecer na tela bloqueada.
typedef Lembrete = ({DateTime dia, List<String> frases});

const horaDoLembrete = 9; // a mesma de Lembretes.kt
const _diasAFrente = 60;
const _avisosDoPix = [10, 3, 1]; // quantos dias faltam

List<Lembrete> lembretesDe(Panorama tudo) {
  final agora = tudo.hoje;
  final amanha = DateTime(agora.year, agora.month, agora.day + 1);
  // O da manhã de hoje já passou: quem abriu o app viu tudo no Início.
  final primeiro = agora.hour < horaDoLembrete ? soDia(agora) : amanha;
  final ultimo = DateTime(agora.year, agora.month, agora.day + _diasAFrente);
  final porDia = <DateTime, List<String>>{};
  void lembrar(DateTime dia, String frase) {
    if (dia.isBefore(primeiro) || dia.isAfter(ultimo)) return;
    (porDia[dia] ??= []).add(frase);
  }

  void vence(String nome, DateTime dia) {
    lembrar(dia, '$nome vence hoje');
    lembrar(DateTime(dia.year, dia.month, dia.day - 1), '$nome vence amanhã');
  }

  // Uma fatura pode fechar no mês anterior ao do vencimento.
  final ate = somarMeses(mesDe(ultimo), 1);
  for (var m = mesDe(agora); !m.isAfter(ate); m = somarMeses(m, 1)) {
    for (final c in tudo.compromissos(m)) {
      // A automática se paga sozinha, e a retirada é o dono recebendo. A
      // atrasada de outro mês volta em todos: vale só no mês dela.
      if (c.pago || c.ehEntrada || c.mes != m) continue;
      if (c.fixa case final f? when f.automatica || f.ehRetirada) continue;
      vence(c.titulo, c.vencimento);
      if (c.fatura case final f?) lembrar(f.fechamento, '${c.titulo} fechou');
    }
  }
  for (final t in tudo.lista) {
    if (!(t.detalhes?.golpe ?? false) || t.cartao != null) continue;
    for (final faltam in _avisosDoPix) {
      final dia = DateTime(
        t.data.year,
        t.data.month,
        t.data.day + diasParaContestar - faltam,
      );
      lembrar(
        dia,
        faltam == 1
            ? 'Último dia para contestar no banco: ${t.descricao}'
            : 'Faltam $faltam dias para contestar no banco: ${t.descricao}',
      );
    }
  }
  return [
    for (final MapEntry(key: dia, value: frases) in porDia.entries)
      (dia: dia, frases: frases),
  ]..sort((a, b) => a.dia.compareTo(b.dia));
}

class Lembretes extends ChangeNotifier {
  bool _ligado = false;
  bool _permitido = false; // o Android deixa o Fold mostrar avisos?
  bool get ligado => _ligado;
  // Ligou aqui, mas o Android não deixa: a pessoa precisa saber.
  bool get bloqueado => _ligado && !_permitido;
  bool get disponivel => Aparelho.disponivel;

  Future<void> carregar() async {
    if (!disponivel) return;
    final prefs = await SharedPreferences.getInstance();
    _ligado = prefs.getBool('lembretes') ?? false;
    await conferir();
  }

  // A permissão pode ter mudado nos ajustes do Android.
  Future<void> conferir() async {
    if (!disponivel) return;
    if (_ligado) _permitido = await Aparelho.podeAvisar();
    notifyListeners();
  }

  // Só aqui o Android pergunta à pessoa.
  Future<void> ligar() async {
    _permitido = await Aparelho.pedirParaAvisar();
    await _guardar(true);
  }

  Future<void> desligar() => _guardar(false);

  Future<void> _guardar(bool ligado) async {
    _ligado = ligado;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool('lembretes', ligado);
  }

  // Troca tudo o que estava marcado: o que foi pago ou apagado some junto.
  Future<void> agendar(Panorama Function() tudo) async {
    if (!disponivel) return;
    await Aparelho.lembrar([
      if (_ligado)
        for (final l in lembretesDe(tudo()))
          {'dia': diaIso(l.dia), 'texto': l.frases.join('\n')},
    ]);
  }
}

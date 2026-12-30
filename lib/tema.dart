// =====================================================================
// tema.dart: a IDENTIDADE VISUAL em um lugar só.
// Cores (claro e escuro), fonte, curvas de animação e ícones.
// =====================================================================

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'transacao.dart' show categoriaDaRetirada, iconesCriados;

class Cores {
  final Color fundo;
  final Color brilho; // a luz verde do topo da tela
  final Color superficie; // cartões
  final Color relevo; // botões e campos em cima dos cartões
  final Color tinta; // texto principal
  final Color tintaSuave; // texto de apoio
  final Color linha;
  final Color contorno; // a beira dos botões cinza: 3 para 1 com o fundo
  final Color entrada;
  final Color gasto;

  const Cores({
    required this.fundo,
    required this.brilho,
    required this.superficie,
    required this.relevo,
    required this.tinta,
    required this.tintaSuave,
    required this.linha,
    required this.contorno,
    required this.entrada,
    required this.gasto,
  });

  static const claro = Cores(
    fundo: Color(0xFFF4F3EF),
    brilho: Color(0xFFB9E3CB),
    superficie: Color(0xFFFFFFFF),
    relevo: Color(0xFFF0EFEA),
    tinta: Color(0xFF111412),
    tintaSuave: Color(0xFF565E59),
    linha: Color(0xFFE9E7E0),
    contorno: Color(0xFF7A817C),
    entrada: Color(0xFF0F7046),
    gasto: Color(0xFFB93A2B),
  );

  static const escuro = Cores(
    fundo: Color(0xFF090B0A),
    brilho: Color(0xFF0E6B48),
    superficie: Color(0xFF141816),
    relevo: Color(0xFF202622),
    tinta: Color(0xFFF5F7F5),
    tintaSuave: Color(0xFF9CA6A0),
    linha: Color(0xFF222925),
    contorno: Color(0xFF7E8681),
    entrada: Color(0xFF5DD79B),
    gasto: Color(0xFFFF8674),
  );

  static Cores de(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? escuro : claro;
}

// Cada categoria tem ícone e cor: dá para reconhecer sem ler.
const Map<String, (IconData, Color)> _categorias = {
  'Alimentação': (Icons.restaurant_rounded, Color(0xFFF28A3C)),
  'Transporte': (Icons.directions_bus_rounded, Color(0xFF3E8EF0)),
  'Moradia': (Icons.home_rounded, Color(0xFF8C6CF0)),
  'Saúde': (Icons.favorite_rounded, Color(0xFFE9557A)),
  'Lazer': (Icons.confirmation_number_rounded, Color(0xFFE2B01F)),
  'Estudos': (Icons.school_rounded, Color(0xFF17A9A3)),
  'Salário': (Icons.payments_rounded, Color(0xFF24A66B)),
  'Freela': (Icons.bolt_rounded, Color(0xFF24A66B)),
  'Presente': (Icons.redeem_rounded, Color(0xFF24A66B)),
  'Reembolso': (Icons.replay_rounded, Color(0xFF24A66B)),
  categoriaDaRetirada: (Icons.storefront_rounded, Color(0xFF17A9A3)),
};
const _semCategoria = (Icons.category_rounded, Color(0xFF87918B));

// A chave é o que fica salvo; estas se leem de outro jeito.
String nomeDoIcone(String chave) =>
    const {'musica': 'música', 'fe': 'fé'}[chave] ?? chave;

// Os que dá para escolher ao criar uma categoria. A chave é o que fica salvo.
const Map<String, (IconData, Color)> iconesDisponiveis = {
  'pets': (Icons.pets_rounded, Color(0xFFB9794A)),
  'filhos': (Icons.child_care_rounded, Color(0xFFE9557A)),
  'roupas': (Icons.checkroom_rounded, Color(0xFF8C6CF0)),
  'beleza': (Icons.content_cut_rounded, Color(0xFFD65DB1)),
  'compras': (Icons.shopping_bag_rounded, Color(0xFFF28A3C)),
  'carro': (Icons.directions_car_rounded, Color(0xFF3E8EF0)),
  'viagem': (Icons.flight_rounded, Color(0xFF17A9A3)),
  'academia': (Icons.fitness_center_rounded, Color(0xFFE05A47)),
  'musica': (Icons.music_note_rounded, Color(0xFF8C6CF0)),
  'jogos': (Icons.sports_esports_rounded, Color(0xFFE2B01F)),
  'celular': (Icons.smartphone_rounded, Color(0xFF3E8EF0)),
  'assinaturas': (Icons.subscriptions_rounded, Color(0xFFE05A47)),
  'trabalho': (Icons.work_rounded, Color(0xFFB9794A)),
  'fe': (Icons.volunteer_activism_rounded, Color(0xFFE9557A)),
  'impostos': (Icons.receipt_long_rounded, Color(0xFF87918B)),
  'investimentos': (Icons.trending_up_rounded, Color(0xFF24A66B)),
};

(IconData, Color) _visual(String categoria) =>
    _categorias[categoria] ??
    iconesDisponiveis[iconesCriados[categoria]] ??
    _semCategoria;
IconData iconeDe(String categoria) => _visual(categoria).$1;
Color corDe(String categoria) => _visual(categoria).$2;

// Fundo dos cartões de crédito, do canto claro ao escuro. O texto por cima é
// sempre branco, então todos são escuros o bastante para ele.
const List<(Color, Color)> coresDosCartoes = [
  (Color(0xFF3B4440), Color(0xFF141816)), // grafite
  (Color(0xFF7A3FC4), Color(0xFF3F1574)), // roxo
  (Color(0xFF17754D), Color(0xFF0A3A26)), // verde
  (Color(0xFF2160AE), Color(0xFF0D2C57)), // azul
  (Color(0xFFB24A1C), Color(0xFF5E2107)), // laranja
  (Color(0xFFB02A4C), Color(0xFF570F22)), // vinho
];

// Curvas: começam rápido e pousam devagar, a resposta parece imediata.
const curvaSaida = Cubic(0.23, 1, 0.32, 1);
const curvaFolha = Cubic(0.32, 0.72, 0, 1);

// Duração zero para quem desligou as animações no aparelho.
Duration duracao(BuildContext context, int ms) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : Duration(milliseconds: ms);

const algarismosFixos = [FontFeature.tabularFigures()];

ThemeData criarTema(Brightness brilho) {
  final cores = brilho == Brightness.dark ? Cores.escuro : Cores.claro;
  return ThemeData(
    brightness: brilho,
    fontFamily: 'Manrope',
    scaffoldBackgroundColor: cores.fundo,
    splashFactory: NoSplash.splashFactory, // o retorno do toque é a escala
    colorScheme: ColorScheme.fromSeed(
      seedColor: Cores.claro.entrada,
      brightness: brilho,
    ).copyWith(primary: cores.tinta, surface: cores.fundo, error: cores.gasto),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: cores.tinta,
      selectionColor: cores.entrada.withValues(alpha: 0.3),
      selectionHandleColor: cores.entrada,
    ),
  );
}

// Tema escolhido: segue o aparelho até a pessoa tocar no botão.
final modoDoTema = ValueNotifier(ThemeMode.system);

Future<void> carregarTema() async {
  final escuro = (await SharedPreferences.getInstance()).getBool('escuro');
  if (escuro != null) {
    modoDoTema.value = escuro ? ThemeMode.dark : ThemeMode.light;
  }
}

// Null: segue o aparelho.
Future<void> escolherTema({required bool? escuro}) async {
  modoDoTema.value = switch (escuro) {
    null => ThemeMode.system,
    true => ThemeMode.dark,
    false => ThemeMode.light,
  };
  final prefs = await SharedPreferences.getInstance();
  escuro == null
      ? await prefs.remove('escuro')
      : await prefs.setBool('escuro', escuro);
}

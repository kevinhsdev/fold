// =====================================================================
// main.dart: PONTO DE PARTIDA. Abre o app e aplica o tema.
// =====================================================================

import 'package:material_ui/material_ui.dart';
import 'casca.dart';
import 'tema.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await carregarTema(); // antes de desenhar, para não piscar a cor errada
  runApp(const MeuApp());
}

class MeuApp extends StatelessWidget {
  const MeuApp({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: modoDoTema,
    builder: (context, modo, _) => MaterialApp(
      title: 'Fold',
      debugShowCheckedModeBanner: false,
      theme: criarTema(Brightness.light),
      darkTheme: criarTema(Brightness.dark),
      themeMode: modo,
      home: const Casca(),
    ),
  );
}

// =====================================================================
// main.dart: PONTO DE PARTIDA. Abre o app e aplica o tema.
// =====================================================================

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'abertura.dart';
import 'casca.dart';
import 'folha_importar.dart' show EscolherArquivo, escolherExtrato;
import 'tema.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await carregarTema(); // antes de desenhar, para não piscar a cor errada
  runApp(const MeuApp());
}

class MeuApp extends StatelessWidget {
  // Endereço da API de Finanças, escolhido ao compilar:
  // flutter run --dart-define=FOLD_API=http://localhost:8080
  // Sem ele, o app nem mostra o botão de conta.
  final String api;
  // O servidor já manda e-mail? Sem isso, "Esqueci a senha" prometeria um
  // código que nunca chega: --dart-define=FOLD_EMAIL=true
  final bool mandaEmail;
  final http.Client? cliente; // os testes trocam por um servidor de mentira
  final EscolherArquivo escolherArquivo;
  const MeuApp({
    super.key,
    this.api = const String.fromEnvironment('FOLD_API'),
    this.mandaEmail = const bool.fromEnvironment('FOLD_EMAIL'),
    this.cliente,
    this.escolherArquivo = escolherExtrato,
  });

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: modoDoTema,
    builder: (context, modo, _) => MaterialApp(
      title: 'Fold',
      debugShowCheckedModeBanner: false,
      theme: criarTema(Brightness.light),
      darkTheme: criarTema(Brightness.dark),
      themeMode: modo,
      home: Abertura(
        child: Casca(
          api: api,
          mandaEmail: mandaEmail,
          cliente: cliente,
          escolherArquivo: escolherArquivo,
        ),
      ),
    ),
  );
}

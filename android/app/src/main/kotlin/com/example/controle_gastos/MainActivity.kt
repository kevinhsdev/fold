package com.example.controle_gastos

import android.content.ComponentName
import android.content.Intent
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val aparelho = Aparelho(this)

    // As pontes com lib/avisos.dart e lib/aparelho.dart.
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "fold/aparelho")
            .setMethodCallHandler(aparelho)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "fold/avisos")
            .setMethodCallHandler { chamada, resposta ->
                when (chamada.method) {
                    "ativo" -> resposta.success(temAcesso())
                    "ler" -> resposta.success(Fila.ler(this))
                    "esquecer" -> {
                        Fila.esquecer(this, chamada.arguments as Int)
                        resposta.success(null)
                    }
                    "pedir" -> {
                        startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                        resposta.success(null)
                    }
                    else -> resposta.notImplemented()
                }
            }
    }

    @Deprecated("A tela do Flutter ainda recebe as respostas por aqui.")
    override fun onActivityResult(codigo: Int, resultado: Int, dados: Intent?) {
        if (!aparelho.voltou(codigo, resultado, dados)) {
            @Suppress("DEPRECATION")
            super.onActivityResult(codigo, resultado, dados)
        }
    }

    override fun onRequestPermissionsResult(
        codigo: Int,
        permissoes: Array<String>,
        respostas: IntArray,
    ) {
        if (!aparelho.respondeu(codigo)) {
            super.onRequestPermissionsResult(codigo, permissoes, respostas)
        }
    }

    // Tocou no widget com o app já aberto: guarda o atalho para o Dart pegar.
    override fun onNewIntent(pedido: Intent) {
        super.onNewIntent(pedido)
        intent = pedido
    }

    private fun temAcesso(): Boolean =
        Settings.Secure.getString(contentResolver, "enabled_notification_listeners")
            .orEmpty()
            .split(":")
            .any { ComponentName.unflattenFromString(it)?.packageName == packageName }
}

package com.example.controle_gastos

import android.app.Notification
import android.content.Context
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONArray
import org.json.JSONObject

// O Android entrega aqui as notificações, mesmo com o app fechado, depois que
// a pessoa dá o acesso nos ajustes. Só fica o que é de banco E fala em
// dinheiro; todo o resto (mensagens, e-mails, códigos) é ignorado na hora.
// Entender o texto é trabalho do Dart (lib/avisos.dart).
class LeitorDeAvisos : NotificationListenerService() {
    // Ligou agora: aproveita o que ainda está na barra. O Dart descarta repetido.
    override fun onListenerConnected() {
        try {
            activeNotifications?.forEach(::ler)
        } catch (_: SecurityException) {
            // O acesso foi retirado neste instante.
        }
    }

    override fun onNotificationPosted(aviso: StatusBarNotification) = ler(aviso)

    private fun ler(aviso: StatusBarNotification) {
        if (!deBanco(aviso.packageName)) return
        val notificacao = aviso.notification
        // O resumo de um grupo repete o que os avisos dele já disseram.
        if (notificacao.flags and Notification.FLAG_GROUP_SUMMARY != 0) return
        val extras = notificacao.extras
        val titulo = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""
        val texto = (
            extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
                ?: extras.getCharSequence(Notification.EXTRA_TEXT)
            )?.toString() ?: ""
        val tudo = "$titulo $texto"
        if (!DINHEIRO.containsMatchIn(tudo) || SEGREDO.containsMatchIn(tudo)) return
        Fila.guardar(this, aviso.packageName, titulo, texto, aviso.postTime)
    }

    companion object {
        private val DINHEIRO = Regex("""R\$\s*\d|\d\s+reais""", RegexOption.IGNORE_CASE)
        private val SEGREDO = Regex("c[óo]digo|senha|token", RegexOption.IGNORE_CASE)

        // A mesma lista de lib/avisos.dart.
        private val BANCOS = listOf(
            "nu.production", "itau", "bradesco", "santander", "com.bb.", "caixa",
            "intermedium", "c6bank", "mercadopago", "picpay", "uol.ps", "neon",
            "btg", "xp", "pan", "sicoob", "sicredi", "votorantim", "magalu",
            "luiza", "renner", "realize", "atacadao", "carrefour",
        )

        private fun deBanco(app: String): Boolean {
            val nome = app.lowercase() + "."
            // Nome curto só vale inteiro: "pan" não é "companhia".
            return BANCOS.any {
                if (it.length <= 4) it in nome.split(".") else nome.contains(it)
            }
        }
    }
}

// Os avisos à espera de o app abrir. Ficam só na área privada do Fold.
object Fila {
    private const val CHAVE = "fila"
    private const val MAXIMO = 300

    private fun prefs(contexto: Context) =
        contexto.getSharedPreferences("avisos", Context.MODE_PRIVATE)

    private fun lista(contexto: Context) =
        JSONArray(prefs(contexto).getString(CHAVE, "[]"))

    private fun salvar(contexto: Context, itens: JSONArray) {
        prefs(contexto).edit().putString(CHAVE, itens.toString()).commit()
    }

    @Synchronized
    fun guardar(contexto: Context, app: String, titulo: String, texto: String, quando: Long) {
        val itens = lista(contexto)
        itens.put(
            JSONObject()
                .put("app", app)
                .put("titulo", titulo)
                .put("texto", texto)
                .put("quando", quando),
        )
        while (itens.length() > MAXIMO) itens.remove(0)
        salvar(contexto, itens)
    }

    @Synchronized
    fun ler(contexto: Context): List<Map<String, Any>> {
        val itens = lista(contexto)
        return List(itens.length()) { i ->
            val item = itens.getJSONObject(i)
            mapOf(
                "app" to item.getString("app"),
                "titulo" to item.getString("titulo"),
                "texto" to item.getString("texto"),
                "quando" to item.getLong("quando"),
            )
        }
    }

    // Os primeiros [quantos] já estão guardados no Fold.
    @Synchronized
    fun esquecer(contexto: Context, quantos: Int) {
        val itens = lista(contexto)
        repeat(minOf(quantos, itens.length())) { itens.remove(0) }
        salvar(contexto, itens)
    }
}

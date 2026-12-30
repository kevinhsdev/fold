package com.example.controle_gastos

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar

// Mostra os lembretes que lib/lembretes.dart escolheu, com o app fechado e sem
// internet. Fica marcado só o próximo; ao tocar, ele marca o seguinte.
//
// O alarme é o comum do Android, que pode atrasar alguns minutos para
// economizar bateria. Por isso não precisa da permissão de alarme exato.
class Lembretes : BroadcastReceiver() {
    override fun onReceive(contexto: Context, pedido: Intent) {
        if (pedido.action == TOCAR) mostrar(contexto)
        agendar(contexto)
    }

    companion object {
        private const val TOCAR = "dev.kevinhs.fold.LEMBRAR"
        private const val CANAL = "lembretes"
        private const val AVISO = 1
        private const val HORA = 9 // a mesma de lembretes.dart

        private fun prefs(contexto: Context) =
            contexto.getSharedPreferences("lembretes", Context.MODE_PRIVATE)

        // A lista nova fica no lugar da antiga. O aviso que está na tela sai:
        // ele pode falar de uma conta que acabou de ser paga.
        fun guardar(contexto: Context, lista: String) {
            val salvo = prefs(contexto)
            if (salvo.getString("lista", "[]") == lista) return agendar(contexto)
            salvo.edit().putString("lista", lista).apply()
            gerente(contexto).cancel(AVISO)
            agendar(contexto)
        }

        private fun gerente(contexto: Context) =
            contexto.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        private fun hoje(): String {
            val agora = Calendar.getInstance()
            return "%04d-%02d-%02d".format(
                java.util.Locale.ROOT,
                agora.get(Calendar.YEAR),
                agora.get(Calendar.MONTH) + 1,
                agora.get(Calendar.DAY_OF_MONTH),
            )
        }

        // Já mostrado hoje não repete; o de um dia que passou com o celular
        // desligado não aparece atrasado, dizendo "vence amanhã".
        private fun esperando(contexto: Context): List<JSONObject> {
            val salvo = prefs(contexto)
            val lista = JSONArray(salvo.getString("lista", "[]"))
            val hoje = hoje()
            val mostrado = salvo.getString("mostrado", "")
            return (0 until lista.length()).map { lista.getJSONObject(it) }
                .filter { it.getString("dia") >= hoje && it.getString("dia") != mostrado }
                .sortedBy { it.getString("dia") }
        }

        private fun agendar(contexto: Context) {
            val alarmes = contexto.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val tocar = PendingIntent.getBroadcast(
                contexto,
                0,
                Intent(contexto, Lembretes::class.java).setAction(TOCAR),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val proximo = esperando(contexto).firstOrNull() ?: return alarmes.cancel(tocar)
            val (ano, mes, dia) = proximo.getString("dia").split("-").map { it.toInt() }
            val quando = Calendar.getInstance().apply {
                clear()
                set(ano, mes - 1, dia, HORA, 0)
            }
            alarmes.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, quando.timeInMillis, tocar)
        }

        private fun mostrar(contexto: Context) {
            val hoje = hoje()
            val lembrete = esperando(contexto).firstOrNull { it.getString("dia") == hoje } ?: return
            prefs(contexto).edit().putString("mostrado", hoje).apply()
            if (Build.VERSION.SDK_INT >= 26) {
                gerente(contexto).createNotificationChannel(
                    NotificationChannel(
                        CANAL,
                        "Contas e prazos",
                        NotificationManager.IMPORTANCE_DEFAULT,
                    ).apply { lockscreenVisibility = Notification.VISIBILITY_PRIVATE },
                )
            }
            val frases = lembrete.getString("texto").split("\n")
            val titulo = frases.singleOrNull() ?: "${frases.size} lembretes para hoje"
            val texto = if (frases.size == 1) "Toque para abrir o Fold" else frases.joinToString("\n")
            val abrir = PendingIntent.getActivity(
                contexto,
                0,
                Intent(contexto, MainActivity::class.java)
                    .setAction("dev.kevinhs.fold.VER_LEMBRETE")
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            fun base() = NotificationCompat.Builder(contexto, CANAL)
                .setSmallIcon(R.drawable.ic_lembrete)
                .setCategory(NotificationCompat.CATEGORY_REMINDER)
                .setContentIntent(abrir)
                .setAutoCancel(true)
            // Se a pessoa esconde os avisos na tela bloqueada, nem o nome da
            // conta aparece. O valor não aparece em lugar nenhum.
            val naTelaBloqueada = base().setContentTitle("Lembrete do Fold").build()
            gerente(contexto).notify(
                AVISO,
                base()
                    .setContentTitle(titulo)
                    .setContentText(texto.replace("\n", " · "))
                    .setStyle(NotificationCompat.BigTextStyle().bigText(texto))
                    .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
                    .setPublicVersion(naTelaBloqueada)
                    .build(),
            )
        }
    }
}

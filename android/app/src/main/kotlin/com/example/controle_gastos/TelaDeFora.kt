package com.example.controle_gastos

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews
import java.util.Calendar

// O "livre hoje" fora do app: na tela de fora do Z Flip, na de bloqueio ou na
// inicial. O número é calculado no Dart e só guardado aqui, então ele vale até
// a meia-noite. Depois disso o widget pede para abrir o app, em vez de
// mostrar o valor de ontem.
class TelaDeFora : AppWidgetProvider() {
    override fun onUpdate(contexto: Context, gerente: AppWidgetManager, ids: IntArray) =
        gerente.updateAppWidget(ids, desenhar(contexto))

    companion object {
        const val ATALHO = "atalho"

        private fun prefs(contexto: Context) =
            contexto.getSharedPreferences("tela_de_fora", Context.MODE_PRIVATE)

        fun guardar(contexto: Context, valor: String, detalhe: String, dia: String) {
            prefs(contexto).edit()
                .putString("valor", valor)
                .putString("detalhe", detalhe)
                .putString("dia", dia)
                .apply()
            AppWidgetManager.getInstance(contexto).updateAppWidget(
                ComponentName(contexto, TelaDeFora::class.java),
                desenhar(contexto),
            )
        }

        private fun hoje(): String {
            val agora = Calendar.getInstance()
            return listOf(
                agora.get(Calendar.YEAR),
                agora.get(Calendar.MONTH) + 1,
                agora.get(Calendar.DAY_OF_MONTH),
            ).joinToString("-")
        }

        private fun desenhar(contexto: Context): RemoteViews {
            val salvo = prefs(contexto)
            val emDia = salvo.getString("dia", null) == hoje()
            return RemoteViews(contexto.packageName, R.layout.tela_de_fora).apply {
                setTextViewText(
                    R.id.valor,
                    if (emDia) salvo.getString("valor", "") else "Bom dia!",
                )
                setTextViewText(
                    R.id.detalhe,
                    if (emDia) salvo.getString("detalhe", "") else "Abra o Fold para ver o valor de hoje",
                )
                setViewVisibility(R.id.titulo, if (emDia) View.VISIBLE else View.GONE)
                setOnClickPendingIntent(R.id.fundo, abrir(contexto, 0, null))
                setOnClickPendingIntent(R.id.falar, abrir(contexto, 1, "falar"))
                setOnClickPendingIntent(R.id.lancar, abrir(contexto, 2, "lancar"))
                setOnClickPendingIntent(R.id.simular, abrir(contexto, 3, "simular"))
            }
        }

        private fun abrir(contexto: Context, codigo: Int, atalho: String?) =
            PendingIntent.getActivity(
                contexto,
                codigo,
                Intent(contexto, MainActivity::class.java)
                    .setAction(Intent.ACTION_MAIN)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                    .putExtra(ATALHO, atalho),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
    }
}

package com.example.controle_gastos

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.provider.MediaStore
import android.speech.RecognizerIntent
import androidx.core.content.FileProvider
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException

// O que só o celular faz, para lib/aparelho.dart: ouvir e ler a etiqueta.
// Tanto a voz quanto a foto usam os apps do próprio celular. Por isso o Fold
// não pede acesso ao microfone nem à câmera.
class Aparelho(private val tela: Activity) : MethodChannel.MethodCallHandler {
    private var resposta: MethodChannel.Result? = null

    override fun onMethodCall(chamada: MethodCall, resposta: MethodChannel.Result) {
        when (chamada.method) {
            "ouvir" -> abrir(
                Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                    .putExtra(
                        RecognizerIntent.EXTRA_LANGUAGE_MODEL,
                        RecognizerIntent.LANGUAGE_MODEL_FREE_FORM,
                    )
                    .putExtra(RecognizerIntent.EXTRA_LANGUAGE, "pt-BR")
                    .putExtra(RecognizerIntent.EXTRA_PROMPT, "Diga: gastei 30 na padaria"),
                OUVIR,
                resposta,
            )
            "fotografar" -> abrir(
                Intent(MediaStore.ACTION_IMAGE_CAPTURE)
                    .putExtra(MediaStore.EXTRA_OUTPUT, endereco())
                    .addFlags(
                        Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                            Intent.FLAG_GRANT_READ_URI_PERMISSION,
                    ),
                FOTOGRAFAR,
                resposta,
            )
            "mostrar" -> {
                TelaDeFora.guardar(
                    tela,
                    chamada.argument("valor")!!,
                    chamada.argument("detalhe")!!,
                    chamada.argument("dia")!!,
                )
                resposta.success(null)
            }
            "atalho" -> {
                resposta.success(tela.intent?.getStringExtra(TelaDeFora.ATALHO))
                // Só vale uma vez: girar a tela não pode repetir o atalho.
                tela.intent?.removeExtra(TelaDeFora.ATALHO)
            }
            else -> resposta.notImplemented()
        }
    }

    private fun abrir(pedido: Intent, codigo: Int, resposta: MethodChannel.Result) {
        this.resposta?.success(null) // um pedido por vez
        this.resposta = resposta
        try {
            @Suppress("DEPRECATION")
            tela.startActivityForResult(pedido, codigo)
        } catch (_: ActivityNotFoundException) {
            this.resposta = null
            resposta.error("sem_app", "Este celular não tem o app necessário.", null)
        }
    }

    fun voltou(codigo: Int, resultado: Int, dados: Intent?): Boolean {
        if (codigo != OUVIR && codigo != FOTOGRAFAR) return false
        val esperando = resposta ?: return true
        resposta = null
        if (resultado != Activity.RESULT_OK) {
            foto().delete()
            esperando.success(null)
        } else if (codigo == OUVIR) {
            esperando.success(
                dados?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull(),
            )
        } else {
            ler(esperando)
        }
        return true
    }

    // A leitura acontece no celular (ML Kit); a foto não vai para a internet.
    private fun ler(esperando: MethodChannel.Result) {
        val imagem = try {
            InputImage.fromFilePath(tela, endereco())
        } catch (erro: IOException) {
            return esperando.error("foto", erro.message, null)
        }
        val leitor = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        leitor.process(imagem)
            .addOnSuccessListener { texto ->
                esperando.success(
                    texto.textBlocks.flatMap { it.lines }.map {
                        mapOf("texto" to it.text, "altura" to (it.boundingBox?.height() ?: 0))
                    },
                )
            }
            .addOnFailureListener { esperando.error("foto", it.message, null) }
            .addOnCompleteListener {
                foto().delete()
                leitor.close()
            }
    }

    private fun foto() = File(File(tela.cacheDir, "fotos").apply { mkdirs() }, "etiqueta.jpg")

    private fun endereco(): Uri =
        FileProvider.getUriForFile(tela, "${tela.packageName}.fotos", foto())

    private companion object {
        const val OUVIR = 7101
        const val FOTOGRAFAR = 7102
    }
}

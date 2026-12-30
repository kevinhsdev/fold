package com.example.controle_gastos

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

// A chave de acesso à conta, cifrada. Quem cifra é uma segunda chave, que mora
// no Android Keystore e não sai do aparelho. O arquivo "cofre" fica fora da
// cópia automática (veja res/xml/copia_automatica.xml).
//
// Alguns aparelhos têm defeito no Keystore: nada aqui derruba o app.
object Cofre {
    private const val NOME = "fold_conta"
    private const val FORMA = "AES/GCM/NoPadding"

    private fun prefs(contexto: Context) =
        contexto.getSharedPreferences("cofre", Context.MODE_PRIVATE)

    private fun chave(): SecretKey {
        val loja = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (loja.getKey(NOME, null) as SecretKey?)?.let { return it }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").run {
            init(
                KeyGenParameterSpec.Builder(
                    NOME,
                    KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
                )
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .setKeySize(256)
                    .build(),
            )
            generateKey()
        }
    }

    // Só diz que guardou depois de ler de volta. Null apaga.
    fun guardar(contexto: Context, texto: String?): Boolean {
        if (texto == null) return prefs(contexto).edit().clear().commit()
        return try {
            val cifra = Cipher.getInstance(FORMA).apply { init(Cipher.ENCRYPT_MODE, chave()) }
            val dados = cifra.iv + cifra.doFinal(texto.toByteArray())
            prefs(contexto).edit()
                .putString("chave", Base64.encodeToString(dados, Base64.NO_WRAP))
                .commit() && ler(contexto) == texto
        } catch (_: Exception) {
            false
        }
    }

    fun ler(contexto: Context): String? = try {
        prefs(contexto).getString("chave", null)?.let {
            val dados = Base64.decode(it, Base64.NO_WRAP)
            val cifra = Cipher.getInstance(FORMA).apply {
                init(Cipher.DECRYPT_MODE, chave(), GCMParameterSpec(128, dados, 0, 12))
            }
            String(cifra.doFinal(dados, 12, dados.size - 12))
        }
    } catch (_: Exception) {
        null
    }
}

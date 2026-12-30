import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// A chave definitiva do Fold fica fora do projeto. Quem diz onde ela está é
// android/key.properties, que o git ignora:
//   storeFile=C:/caminho/para/fold.jks
//   storePassword=...
//   keyAlias=fold
//   keyPassword=...
val arquivoDaChave = rootProject.file("key.properties")
val chave = Properties().apply {
    if (arquivoDaChave.exists()) arquivoDaChave.inputStream().use(::load)
}
fun faltaNaChave(): String? {
    if (!arquivoDaChave.exists()) return "Não achei android/key.properties."
    val vazios = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
        .filter { chave.getProperty(it).isNullOrBlank() }
    if (vazios.isNotEmpty()) return "Falta preencher em android/key.properties: $vazios."
    if (!file(chave.getProperty("storeFile")).exists()) {
        return "O arquivo da chave não está no lugar que android/key.properties diz."
    }
    return null
}

// A política de privacidade ainda não diz com quem falar? O texto a trocar é o
// [preencher]. A mesma trava do site está em .github/workflows/deploy.yml.
fun faltaNaPolitica(): String? {
    val politica = rootProject.file("../docs/PRIVACIDADE.md")
    if (!politica.exists()) return "Não achei docs/PRIVACIDADE.md."
    if ("[preencher" !in politica.readText()) return null
    return "Falta trocar o [preencher] pelo contato em docs/PRIVACIDADE.md."
}

android {
    namespace = "com.example.controle_gastos"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // O nome do app para o Android. Se mudar, vira outro app, sem os dados.
        applicationId = "dev.kevinhs.fold"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (faltaNaChave() == null) {
            create("definitiva") {
                storeFile = file(chave.getProperty("storeFile"))
                storePassword = chave.getProperty("storePassword")
                keyAlias = chave.getProperty("keyAlias")
                keyPassword = chave.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // Nunca a chave de teste: um app assinado com ela não poderia ser
            // atualizado depois pela chave definitiva.
            signingConfig = signingConfigs.findByName("definitiva")
        }
    }
}

// Sem a chave ou sem o contato, para antes de gerar qualquer coisa que daria para instalar.
gradle.taskGraph.whenReady {
    val vaiPublicar = allTasks.any {
        it.project == project &&
            it.name in setOf("packageRelease", "assembleRelease", "bundleRelease", "signReleaseBundle")
    }
    if (!vaiPublicar) return@whenReady
    faltaNaPolitica()?.let {
        throw GradleException(
            "\n\nO Fold não foi gerado: a política de privacidade está sem contato.\n$it\n" +
                "Para testar no seu celular assim mesmo, use: flutter build apk --debug\n",
        )
    }
    val falta = faltaNaChave()
    if (falta != null) {
        throw GradleException(
            "\n\nO Fold não foi gerado: falta a chave definitiva.\n$falta\n" +
                "O passo a passo está em docs/PUBLICAR.md, na parte \"A chave do Android\".\n" +
                "Para testar no seu celular sem a chave, use: flutter build apk --debug\n",
        )
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    // Lê o texto da foto da etiqueta dentro do celular, sem internet.
    implementation("com.google.mlkit:text-recognition:16.0.1")
    implementation("androidx.core:core-ktx:1.16.0")
}

flutter {
    source = "../.."
}

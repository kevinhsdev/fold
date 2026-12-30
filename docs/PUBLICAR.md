# Como gerar o app do Android

## Antes de tudo: o contato da política

Enquanto `docs/PRIVACIDADE.md` tiver o texto `[preencher]`, nada é publicado: o GitHub não atualiza o site e o Android não gera a versão de distribuição. Troque pelo contato e tente de novo. A versão de teste (`--debug`) e os testes funcionam sem isso.

## Quem já tem o Fold instalado: não desinstale

Desinstalar **apaga os dados** de quem não tem conta. A 3.2 foi assinada com a chave de teste, então a versão com a chave definitiva não instala por cima dela. E a 3.2 não tem cópia de segurança: é preciso passar pela 3.3 de teste.

1. Instale por cima a 3.3 de teste (`flutter build apk --debug` e `adb install -r`).
2. Em **Ajustes, Cópia de segurança**, guarde uma cópia **fora do celular** e confira que ela abre.
3. Só então desinstale, instale a versão definitiva e use **Trazer uma cópia**.

Se o passo 1 der erro de assinatura, pare. Não desinstale.

## A chave do Android

Todo app do Android é assinado com uma chave. O celular só aceita uma atualização se ela tiver a mesma chave do app instalado. Se a chave se perder, não há como atualizar: a pessoa teria de desinstalar e instalar outro app. Por isso ela é criada uma vez só, fica **fora do projeto** e tem duas cópias.

Sem a chave, `flutter build apk --release` para com uma mensagem. É de propósito: a chave de teste do Flutter não serve para distribuir.

### 1. Criar a chave (uma vez na vida)

No PowerShell. O `keytool` vem com o Java. Ele vai pedir uma senha e alguns dados; o país é `BR`.

```powershell
New-Item -ItemType Directory -Force "$env:USERPROFILE\chaves"
& "$env:JAVA_HOME\bin\keytool.exe" -genkeypair -v -keystore "$env:USERPROFILE\chaves\fold.jks" -storetype PKCS12 -keyalg RSA -keysize 2048 -validity 10000 -alias fold
```

Se `JAVA_HOME` não existir, troque pelo caminho que aparece em `flutter doctor -v`, na linha "Java binary at".

### 2. Dizer ao projeto onde ela está

Crie `android/key.properties`. O git já ignora esse arquivo; nunca o envie.

```
storeFile=C:/Users/SEU-USUARIO/chaves/fold.jks
storePassword=A SENHA
keyAlias=fold
keyPassword=A MESMA SENHA
```

Use barras normais (`/`). Confira que o git não o vê: `git status` não pode mostrar `key.properties`.

### 3. Guardar duas cópias

O arquivo `fold.jks` e a senha, em dois lugares que não se percam juntos: por exemplo, um pendrive em casa e um gerenciador de senhas que aceite anexo.

### 4. Gerar

```
flutter build apk --release --target-platform android-arm64 --dart-define=FOLD_API=https://ENDERECO-DA-API
```

O arquivo sai em `build/app/outputs/flutter-apk/app-release.apk`. Para conferir com que chave foi assinado, sem mostrar segredo nenhum:

```
apksigner verify --print-certs build/app/outputs/flutter-apk/app-release.apk
```

"CN=Android Debug" quer dizer chave de teste: não distribua.

## A cada versão

1. Aumente `version` no `pubspec.yaml`. O número depois do `+` tem de crescer sempre. Não use `--split-per-abi`: ele soma 2000 a esse número, e a versão seguinte sem ele seria recusada como mais antiga.
2. `flutter analyze` e `flutter test`.
3. Gere, instale por cima da versão anterior num celular seu e veja se os dados continuam lá.

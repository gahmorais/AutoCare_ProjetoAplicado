## Aplicativo AutoCare
### Uma maneira simples de fazer o controle de manutenção do seu veículo

![image](./imgs/profile.png)
![image](./imgs/cars.png)
![image](./imgs/account.png)
![image](./imgs/car-details.png)
![image](./imgs/add_maintenance.png)

## Como funciona

Todos os dados ficam **no aparelho**: não há conta, login nem servidor. O app abre direto, pede
um nome no primeiro acesso e funciona offline.

| O quê | Onde fica |
| --- | --- |
| Perfis, veículos e manutenções | Banco Room (`autocare.db`), esquema versionado em [`app/schemas/`](app/schemas/) |
| Fotos de perfil e de veículo | `filesDir/images/<uuid>.jpg` — o banco guarda só o caminho relativo |
| Perfil ativo | DataStore (`settings`) |
| Catálogo de tipos de serviço | [`app/src/main/assets/services.json`](app/src/main/assets/services.json), embarcado no APK |

O plano completo da migração para dados locais e da publicação na Play Store está em
[`docs/plano-publicacao.md`](docs/plano-publicacao.md).

### Fotos

Toda foto passa pelo [`ImageCompressor`](app/src/main/java/br/com/geasoftware/autocare/data/images/ImageCompressor.kt)
antes de ser salva — o arquivo original nunca é guardado:

| | Veículo | Perfil |
| --- | --- | --- |
| Formato | JPEG, qualidade 75 | JPEG, qualidade 75 |
| Maior lado | 1280 px | 512 px |

A recompressão aplica a orientação do EXIF e descarta os metadados da origem, inclusive a
localização GPS. Não existe "apagar foto": a foto que perde o dono (trocada, veículo ou perfil
excluído) é recolhida por [`PhotoHousekeeping`](app/src/main/java/br/com/geasoftware/autocare/data/images/PhotoHousekeeping.kt)
na abertura do app, com carência de 1 hora — é o que mantém o *desfazer* do snackbar funcionando.

### Catálogo de serviços

`mileageChange` é o intervalo em km e `mustBeDoneBefore` o prazo mínimo em meses. Prazo `0` é o
caso comum e significa "sem prazo por tempo": o formulário usa
`maxOf(meses pela quilometragem, mustBeDoneBefore)`. O teste
`ServicesCatalogParserTest` valida o arquivo real a cada build.

## Compilando

Nenhuma configuração externa: clone e rode.

```sh
./gradlew assembleDebug
```

O build requer **JDK 17** ou superior (AGP 8.13). O JDK embutido no Android Studio serve.

## Testes

```sh
./gradlew testDebugUnitTest          # testes JVM
./gradlew connectedDebugAndroidTest  # instrumentados: banco, compressão de imagem e telas
```

`ImageCompressor` e os DAOs do Room só têm cobertura instrumentada: `BitmapFactory`, `Bitmap` e o
SQLite são stubs no android.jar de teste e qualquer asserção passaria sem exercitar nada.

> ⚠️ `connectedDebugAndroidTest` **desinstala o app no fim**. Rode em emulador, ou num aparelho
> cujos dados do AutoCare você possa perder.

> Se o aparelho estiver pareado **sem fio** (serial no formato `adb-XXXX._adb-tls-connect._tcp`),
> versões antigas do AGP coletavam 0 testes e falhavam a task. Se acontecer, conecte por USB ou
> rode a instrumentação direto:
>
> ```sh
> ./gradlew installDebug installDebugAndroidTest
> adb shell wm dismiss-keyguard   # senão a Activity para em STOPPED
> adb shell am instrument -w \
>   br.com.geasoftware.autocare.test/androidx.test.runner.AndroidJUnitRunner
> ```

## CI/CD

O GitHub só **verifica o código**: não há release nem secret lá. O AAB que vai para a Play é gerado
localmente (ver [Gerando uma release](#gerando-uma-release)).

Dois workflows em [`.github/workflows/`](.github/workflows/), sem nenhum secret, inclusive em PR de fork.
O setup comum (JDK 17 e cache do Gradle) está na action composta
[`.github/actions/setup-android`](.github/actions/setup-android/action.yml).

| Workflow | Dispara em | O que faz |
| --- | --- | --- |
| [`ci.yml`](.github/workflows/ci.yml) | push na `main`, todo PR | bump de versão (só PR), `testDebugUnitTest`, `lintDebug`, `assembleDebug` |
| [`instrumented-tests.yml`](.github/workflows/instrumented-tests.yml) | 03:00 BRT, manual | `connectedDebugAndroidTest` em emulador, API 28 e 36 |

Os secrets antigos `GOOGLE_SERVICES_JSON_BASE64`, `CLOUDINARY_CLOUD_NAME`,
`CLOUDINARY_UPLOAD_PRESET` e `FIREBASE_SERVICE_ACCOUNT` não são mais lidos e podem ser apagados.

### Anúncios no debug

Debug e release sem keystore usam sempre os IDs de teste do AdMob. Nunca toque em um anúncio real do
próprio app: o AdMob trata como clique inválido e pode suspender a conta.

Para ver o formulário de consentimento como se o aparelho estivesse no EEE (só no debug):

```sh
./gradlew installDebug -PumpDebugEea=true -PumpTestDeviceId=<hash>
```

Num aparelho físico, o `<hash>` sai da linha `setTestDeviceIds(Arrays.asList("…"))` que o SDK de
anúncios escreve no logcat (o UMP não escreve a dele). O hash muda com a chave que assina o app, então
pegue-o de uma execução do **build de debug**; com o hash errado o formulário simplesmente não aparece.

### Versionamento

**Regra: todo PR que muda o app sobe a versão**, em versionamento semântico, no
[`version.properties`](version.properties) — a única fonte da versão:

| Sobe | Quando | Exemplo a partir de 1.4.2 |
| --- | --- | --- |
| `MAJOR` | quebra compatibilidade: backup que versões antigas não importam, migração sem volta, recurso removido | `2.0.0` |
| `MINOR` | funcionalidade nova, compatível | `1.5.0` |
| `PATCH` | correção, ajuste visual, dependência, refatoração | `1.4.3` |

O job **Bump de versão** do [`ci.yml`](.github/workflows/ci.yml) reprova o PR que muda `app/` ou o
build sem subir a versão, ou que pula, repete ou desce um número
([`verifica-versao.sh`](.github/scripts/verifica-versao.sh)). PRs só de docs, README, scripts ou CI não
precisam de bump. Para conferir antes do push: `bash .github/scripts/verifica-versao.sh origin/main`.

O `versionCode` não é editado à mão: o [`app/build.gradle`](app/build.gradle) calcula
`MAJOR × 1.000.000 + MINOR × 1.000 + PATCH` (1.4.2 → 1004002), então ele sobe junto e nunca desce.

### Gerando uma release

Uma vez por máquina: copie [`release.properties.example`](release.properties.example) para
`release.properties` (fora do git) e preencha o caminho do keystore, as senhas e os IDs do AdMob. Cada
chave também pode vir de uma variável de ambiente com o mesmo nome, que vence o arquivo.

A cada versão, na `main` atualizada e sem mudanças pendentes:

```sh
scripts/gera-release.sh
```

O [script](scripts/gera-release.sh) roda testes, `lintRelease`, `bundleRelease` e `assembleRelease`,
confere a assinatura do AAB e do APK e arquiva em `release/<versão>/` (fora do git) o
`autocare-<versão>.aab`, o `.apk`, o `mapping-<versão>.txt`, o `SHA256SUMS` e o `build-info.txt` com o
commit. Ele recusa gerar com mudanças não commitadas (o AAB tem de corresponder a um commit) e não
sobrescreve uma versão já gerada.

O build assinado falha se faltar algum ID do AdMob ou se algum for um ID de teste do Google. Com
`RELEASE_KEYSTORE_PATH` preenchido, todo `assembleRelease` local sai assinado e exige esses IDs; deixe-o
vazio para voltar ao portão de release sem assinatura (`app-release-unsigned.apk`, IDs de teste).

Depois de enviar à Play, marque o commit publicado com a tag `v<versão>` (o script imprime o comando).

**Guarde a pasta `release/<versão>/` fora da máquina.** O `mapping.txt` do R8 é o único jeito de ler as
stack traces ofuscadas daquela versão; perdido, os crashes dela ficam ilegíveis para sempre.

### Enviando ao Play Console

A primeira vez segue a ordem de [docs/play-store.md](docs/play-store.md), que também tem a ficha da loja e
as respostas dos formulários. A cada versão:

1. Gere a release com `scripts/gera-release.sh`.
2. Envie o `release/<versão>/autocare-<versão>.aab` numa nova versão do teste interno.
3. Envie o `mapping-<versão>.txt` para esse mesmo pacote: *Pacote de app → Explorador de pacotes de app →
   Downloads → Arquivo de desofuscação do ReTrace → Fazer upload*. É ele que deixa legíveis as falhas no
   Android Vitals.
4. Teste num aparelho real instalado pela Play e promova para produção.

**Play App Signing:** ativado na criação do app. O Google guarda a chave que assina o que chega aos
aparelhos, e o keystore local passa a ser só a chave de **upload**. Se ele vazar ou se perder, a chave de
upload pode ser trocada pelo Console, sem perder o app.

**Keystore e senhas:** guarde o `.jks` e as senhas num gerenciador de senhas ou cofre, além da máquina
de build. Sem uma cópia, a única saída é pedir a troca da chave de upload ao Google.

## Atualizando versões

Desde o Kotlin 2.0 o compilador do Compose é um plugin do próprio Kotlin e sai na mesma versão
dele. Ao subir o Kotlin, suba junto no [`build.gradle`](build.gradle) raiz:

- `kotlin_version` e os plugins `org.jetbrains.kotlin.android` e `org.jetbrains.kotlin.plugin.compose`;
- o plugin `com.google.devtools.ksp`, cujo prefixo de versão tem de ser igual ao do Kotlin;
- `room_version` e o plugin `androidx.room` andam juntos.

Combinação atual:

```
Kotlin 2.2.21 (+ plugin do compilador do Compose) / KSP 2.2.21-2.0.4  ->  compose-bom 2025.10.01
AGP 8.13.0 / Gradle 8.14.3  ->  compileSdk 36, Room 2.8.3, navigation-compose 2.9.5
```

Toda mudança de entidade do Room sobe a `version` do banco e precisa de uma `Migration` testada —
o banco é o único lugar onde os dados do usuário existem, então nada de
`fallbackToDestructiveMigration`.

> ⚠️ **Confira se o lint continua de pé depois de subir qualquer uma delas.** O lint pode
> *passar* sem estar analisando nada: já aconteceu de o analisador embutido não ler os metadados
> do Kotlin, e de as regras do `compose-runtime` serem **descartadas** por referenciar uma API
> que o lint não tinha — só sobrava um aviso `ObsoleteLintCustomCheck` no relatório.
>
> Nos dois casos `lintDebug` termina verde, mas `UnrememberedMutableState` e
> `CoroutineCreationDuringComposition` — fatais neste projeto — viram letra morta. Para checar,
> crie temporariamente um `@Composable` com `val s = mutableStateOf("x")` sem `remember`: o
> `lintDebug` **tem** que falhar. E procure `invalid APIs` / `ObsoleteLintCustomCheck` em
> `app/build/reports/lint-results-debug.txt`.

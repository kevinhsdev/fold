# Fold

<img src="web/icons/Icon-192.png" width="96" alt="Ícone do Fold">

**👉 Abrir o app: https://kevinhsdev.github.io/fold/**
(no celular, abra no navegador e use "Adicionar à tela inicial" para ele virar um ícone)

App em **Flutter** para controlar o próprio dinheiro: gastos, contas do mês, cartões, metas e quem te deve. Ele mostra **quanto sobrou**, **o que falta pagar** e **com quanto você termina cada um dos próximos doze meses**. Os dados ficam salvos no celular, então nada se perde ao fechar o app. Quem quiser cria uma conta e vê tudo também em outros aparelhos.

## Equipe

| Pessoa | Papel | Entrega |
|---|---|---|
| Pessoa 1 | Design | Telas no Figma, seguindo [docs/FIGMA.md](docs/FIGMA.md) |
| Pessoa 2 | Desenvolvimento | Código Flutter (pasta `lib/`) e testes (pasta `test/`) |
| Pessoa 3 | Documentação e gestão | Este README e o quadro Trello em [docs/TRELLO.md](docs/TRELLO.md) |

## Problema que o app resolve

Muita gente (principalmente estudante) não sabe para onde vai o dinheiro do mês. Anotar em papel ou em planilha dá trabalho. O app faz isso em poucos toques.

## Funcionalidades (requisitos)

| # | Requisito | Onde está no código |
|---|---|---|
| RF01 | Lançar um gasto ou uma entrada (valor, descrição, categoria e data) | `lib/folha_lancamento.dart` |
| RF02 | Digitar o valor em centavos, como no Pix, e não salvar sem valor | `_digitar` e `_salvar` em `folha_lancamento.dart` |
| RF03 | Editar um lançamento tocando nele | `_abrirFolha` em `lib/casca.dart` |
| RF04 | Apagar pela lixeira ou arrastando, com opção de desfazer | `Dismissible` em `lib/tela_inicio.dart` + `casca.dart` |
| RF05 | Ver um mês de cada vez: quanto sobrou, entrou e saiu | `SeletorDeMes` em `tela_inicio.dart` |
| RF06 | Comparar os gastos com os do mês anterior, dia a dia | `CartaoRitmo` em `lib/graficos.dart` |
| RF07 | Ver os gastos por categoria e os últimos seis meses | `lib/tela_analise.dart` |
| RF08 | Experimentar com dados de exemplo e limpar depois | `adicionarExemplos` em `lib/carteira.dart` |
| RF09 | Parcelar uma compra, com um lançamento por mês | `parcelar` em `lib/transacao.dart` |
| RF10 | Definir um limite por categoria e ser avisado | `lib/folha_limite.dart` + `_CartaoLimites` em `tela_analise.dart` |
| RF11 | Conta opcional, com os dados em todos os aparelhos | `lib/conta.dart` e `lib/folha_conta.dart` |
| RF12 | Contas fixas: o que vence, o que atrasou e dar baixa com um toque | `lib/tela_contas.dart` + `Fixa` em `lib/planejamento.dart` |
| RF13 | Cartões: cada compra cai na fatura certa e só sai do saldo quando ela é paga | `lib/folha_cartao.dart` + `CartaoDeCredito` em `planejamento.dart` |
| RF14 | Quem me deve: marcar um gasto feito para outra pessoa e dar baixa quando ela devolver | `dividas` em `planejamento.dart` |
| RF15 | Previsão dos próximos doze meses | `Panorama.previsao` + `_CartaoPrevisao` em `tela_analise.dart` |
| RF16 | Metas, com quanto guardar por mês | `lib/tela_metas.dart` |
| RF17 | Importar o extrato do banco (OFX ou CSV) sem duplicar | `lib/extrato.dart` + `lib/folha_importar.dart` |
| RF18 | Lançar escrevendo: "mercado 32,50 ontem" | `lerFrase` em `extrato.dart` |
| RF19 | Criar as próprias categorias | `lib/folha_categoria.dart` |
| RF20 | Recuperar a senha, sair dos outros aparelhos e apagar a conta | `folha_conta.dart` |
| RF21 | Gastos pela notificação do banco, no Android (ainda não testado num celular) | `lib/avisos.dart` + `LeitorDeAvisos.kt` |
| RF22 | Caça-assinaturas: acha o que é cobrado todo mês e avisa quando sobe | `lib/assinaturas.dart` |
| RF23 | Livre para gastar hoje, com a conta explicada | `lib/simulador.dart` + `lib/tela_inicio.dart` |
| RF24 | "E se eu comprar?": diz se cabe, quando cabe e qual cartão usar | `lib/folha_simulador.dart` |
| RF25 | Importar a própria planilha (Excel ou CSV): lista de gastos ou um mês por coluna | `lib/planilha.dart` |
| RF26 | Separar a casa do negócio, com retirada e sugestão de salário fixo | `lib/folha_trabalho.dart` |
| RF27 | Avisar de cobrança repetida, valor fora do normal e compra grande em lugar novo | `lib/descobertas.dart` |
| RF28 | "Não reconheço": passo a passo do golpe e os 80 dias para contestar o Pix | `lib/folha_descobertas.dart` |
| RF29 | Calendário da liberdade: quando cada parcela acaba e quanto sobra | `lib/descobertas.dart` |
| RF30 | Contas de uma vez por ano (IPVA, matrícula) divididas por mês | `lib/tela_contas.dart` + `lib/folha_meta.dart` |
| RF31 | Lembrar dos 7 dias para devolver e do fim da garantia | `lib/folha_lancamento.dart` |
| RF32 | Dizer o dia em que a compra passa para a próxima fatura | `lib/simulador.dart` |
| RF33 | Quantos meses o dinheiro dura se a renda parar | `lib/simulador.dart` |
| RF34 | Quem me deve: quanto falta e quantos dias costuma demorar | `lib/descobertas.dart` |
| RF35 | Luz e água: separar o que é consumo do que é aumento de preço | `lib/descobertas.dart` |
| RF36 | Falar ou escrever "gastei 30 na padaria" e fazer perguntas | `lib/fala.dart` + `lib/folha_falar.dart` |
| RF37 | Ler o preço da etiqueta com a câmera, no Android (ainda não testado num celular) | `lib/fala.dart` + `Aparelho.kt` |
| RF38 | Widget "livre hoje" para a tela inicial e a de fora do Z Flip (ainda não testado num celular) | `TelaDeFora.kt` |
| RNF01 | Salvar os dados no aparelho, sem internet | `carteira.dart` com `shared_preferences` |
| RNF02 | Tema claro e escuro | `lib/tema.dart` |
| RNF03 | Funcionar no celular e no computador, com texto ampliado e menos movimento quando o aparelho pede | `casca.dart` e `duracao` em `tema.dart` |

## Estrutura do projeto

```
lib/
  main.dart             → ponto de partida: liga o app e aplica o tema
  transacao.dart        → MODELO: classe Transacao, contas e formatação (sem tela)
  planejamento.dart     → REGRAS: contas fixas, cartões, metas, dívidas e previsão (sem tela)
  extrato.dart          → lê OFX e CSV, adivinha a categoria e entende frases (sem tela)
  carteira.dart         → tudo o que é da pessoa: lê, salva, apaga e restaura
  tema.dart             → identidade visual: cores claras e escuras, fonte, ícones, animação
  componentes.dart      → peças reusadas: botão, número que rola, cartão
  casca.dart            → junta as telas, a barra de baixo e a folha de lançamento
  tela_inicio.dart      → saldo do mês e lista
  avisos.dart           → entende a notificação do banco e guarda até a conferência
  assinaturas.dart      → REGRAS: o que se repete todo mês e quanto subiu
  descobertas.dart      → REGRAS: compra estranha, parcelas que acabam, prazos, luz e salário
  fala.dart             → REGRAS: entende o que foi dito e acha o preço na etiqueta
  aparelho.dart         → voz, câmera e widget (o lado Android é Aparelho.kt)
  folha_chegadas.dart   → conferir e lançar o que o banco avisou
  folha_assinatura.dart → quanto uma assinatura custa por ano
  bancos.dart           → a cara de cada cartão: cor, marca do banco e bandeira
  tela_contas.dart      → contas do mês, cartões, quem me deve e contas fixas
  tela_analise.dart     → categorias, limites, próximos meses e últimos seis
  tela_metas.dart       → metas
  folha_lancamento.dart → criar, editar e parcelar
  folha_limite.dart     → limite de gasto por categoria
  folha_fixa.dart       → conta que se repete todo mês
  folha_cartao.dart     → cartão, fatura e o que alguém me deve
  folha_meta.dart       → criar a meta e guardar dinheiro nela
  folha_categoria.dart  → criar categoria
  folha_importar.dart   → escolher e conferir o extrato ou a planilha
  planilha.dart         → ler a planilha da pessoa (.xlsx ou .csv)
  simulador.dart        → quanto dá para gastar hoje e se uma compra cabe
  folha_simulador.dart  → "E se eu comprar?", a conta explicada e o acerto do saldo
  folha_conta.dart      → entrar, criar conta, trocar a senha e sair
  conta.dart            → login e sincronização com a API
  teclado.dart          → valor em centavos e escolha da categoria
  graficos.dart         → os três gráficos, desenhados sem biblioteca
assets/fonts/          → fonte Manrope (licença livre OFL)
test/
  transacao_test.dart  → testes das contas
  planejamento_test.dart → vencimentos, faturas, previsão, dívidas e metas
  extrato_test.dart    → formatos de extrato e frases
  conta_test.dart      → sincronização: dois aparelhos, sem internet, reenvio
  simulador_test.dart  → testes do "livre para gastar" e do "E se"
  planilha_test.dart   → testes da leitura de planilhas
  app_test.dart        → testes que usam o app como uma pessoa usaria
docs/
  FIGMA.md             → guia do design
  TRELLO.md            → quadro de tarefas
  EXPLICACAO.md        → conceitos e perguntas prováveis na apresentação
```

**Fluxo:** `main.dart` abre a `Casca` → a `Carteira` lê os dados salvos → o usuário toca em **+** → a `FolhaLancamento` sobe → ao salvar, ela devolve uma `Transacao` → a `Carteira` guarda, salva no aparelho e avisa as telas, que se redesenham.

## Como rodar

1. Instale o Flutter: https://docs.flutter.dev/get-started/install (no Windows, depois rode `flutter doctor` para conferir). No Windows, ligue também o **Modo de Desenvolvedor** (`start ms-settings:developers`), que o Flutter exige para compilar plugins como o `shared_preferences`.
2. Na pasta do projeto, gere as pastas de cada plataforma (Android, Web etc.). **Só precisa fazer uma vez**:
   ```
   flutter create --project-name controle_gastos .
   ```
   Esse comando não apaga os nossos arquivos, só cria o que está faltando.
3. Baixe as bibliotecas:
   ```
   flutter pub get
   ```
4. Rode o app (num emulador, num celular ligado no USB ou no navegador):
   ```
   flutter run
   ```
5. Rode os testes:
   ```
   flutter test
   ```

Para gerar o app do celular (Android de 64 bits):
```
flutter build apk --release --target-platform android-arm64 --split-per-abi
```

## Conta e sincronização

A conta usa a [API de Finanças](https://github.com/kevinhsdev/studying-spring-boot-api-rest), feita por Kevin Henrique em Java com Spring Boot depois do trabalho em grupo. Sem o endereço da API, o app não mostra o botão de conta e funciona só no aparelho. Para testar no computador, com a API ligada:

```
flutter run --dart-define=FOLD_API=http://localhost:8080
```

## Roteiro de apresentação (5 minutos)

1. **Problema** (Pessoa 3): por que controlar gastos, para quem é o app.
2. **Design** (Pessoa 1): mostrar as telas no Figma e as escolhas de cor.
3. **Demonstração** (Pessoa 2): tocar em "Ver com exemplos", lançar um almoço, ver o saldo mudar, editar, apagar e desfazer, abrir a Análise, fechar e abrir o app (os dados continuam lá).
4. **Código** (Pessoa 2): abrir `transacao.dart` (modelo) e `carteira.dart` (estado + `notifyListeners`).
5. **Organização** (Pessoa 3): mostrar o Trello e como as tarefas foram divididas.

## Limitações conhecidas (melhorias futuras)

- A conta ainda não está no ar: a API só roda no computador.
- O extrato é importado por arquivo: não há ligação direta com o banco.
- O app avisa o que vence quando é aberto, mas não manda notificação.

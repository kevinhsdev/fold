# Fold

<img src="web/icons/Icon-192.png" width="96" alt="Ícone do Fold">

**👉 Abrir o app: https://kevinhsdev.github.io/fold/**
(no celular, abra no navegador e use "Adicionar à tela inicial" para ele virar um ícone)

App em **Flutter** para controlar o próprio dinheiro: você lança o que **gastou** e o que **recebeu**, e o app mostra **quanto sobrou no mês**, para onde foi e se você está gastando mais ou menos que no mês passado. Os dados ficam salvos no celular, então nada se perde ao fechar o app.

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
| RNF01 | Salvar os dados no aparelho, sem internet | `carteira.dart` com `shared_preferences` |
| RNF02 | Tema claro e escuro | `lib/tema.dart` |
| RNF03 | Funcionar no celular e no computador, com texto ampliado e menos movimento quando o aparelho pede | `casca.dart` e `duracao` em `tema.dart` |

## Estrutura do projeto

```
lib/
  main.dart             → ponto de partida: liga o app e aplica o tema
  transacao.dart        → MODELO: classe Transacao, contas e formatação (sem tela)
  carteira.dart         → a lista de lançamentos: lê, salva, apaga e restaura
  tema.dart             → identidade visual: cores claras e escuras, fonte, ícones, animação
  componentes.dart      → peças reusadas: botão, número que rola, cartão
  casca.dart            → junta as telas, a barra de baixo e a folha de lançamento
  tela_inicio.dart      → saldo do mês e lista
  tela_analise.dart     → categorias e últimos seis meses
  folha_lancamento.dart → criar e editar, com teclado e calendário próprios
  graficos.dart         → os três gráficos, desenhados sem biblioteca
assets/fonts/          → fonte Manrope (licença livre OFL)
test/
  transacao_test.dart  → testes das contas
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

## Roteiro de apresentação (5 minutos)

1. **Problema** (Pessoa 3): por que controlar gastos, para quem é o app.
2. **Design** (Pessoa 1): mostrar as telas no Figma e as escolhas de cor.
3. **Demonstração** (Pessoa 2): tocar em "Ver com exemplos", lançar um almoço, ver o saldo mudar, editar, apagar e desfazer, abrir a Análise, fechar e abrir o app (os dados continuam lá).
4. **Código** (Pessoa 2): abrir `transacao.dart` (modelo) e `carteira.dart` (estado + `notifyListeners`).
5. **Organização** (Pessoa 3): mostrar o Trello e como as tarefas foram divididas.

## Limitações conhecidas (melhorias futuras)

- Os dados ficam só naquele aparelho (sem conta ou nuvem).
- As categorias são fixas: ainda não dá para criar a sua.
- Não tem lançamento que se repete todo mês nem meta de gastos.

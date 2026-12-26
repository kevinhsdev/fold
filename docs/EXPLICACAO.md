# Explicação para a apresentação

Cada linha do código já tem um comentário explicando o que faz. Este arquivo explica os **conceitos** por trás do código e responde às perguntas que o professor provavelmente vai fazer.

## Os 8 conceitos que aparecem no código

**1. Widget.** No Flutter, tudo que aparece na tela é um widget: `Text`, `Card`, `Scaffold`, e até a tela inteira. Widgets ficam um dentro do outro, como uma árvore. Ex.: `Scaffold` → `Column` → `Card` → `Text`.

**2. StatelessWidget × StatefulWidget.**
- *Stateless* (sem estado): depois de desenhado, não muda. Ex.: `MeuApp` em `main.dart`.
- *Stateful* (com estado): guarda dados que mudam e se redesenha. Ex.: `Casca`, que guarda o mês e a aba escolhidos.

**3. `setState`.** É como avisamos o Flutter: "mudei os dados, desenhe a tela de novo". Sem ele, o dado mudaria na memória mas a tela continuaria mostrando a versão antiga. A lista de lançamentos usa a mesma ideia com outro nome: a `Carteira` é um `ChangeNotifier`, e o `notifyListeners()` avisa as duas telas de uma vez.

**4. `build()`.** É a função que descreve a tela. O Flutter chama ela de novo a cada mudança. É por isso que o saldo é recalculado dentro do `build`: sempre bate com a lista.

**5. Classe e modelo (`Transacao`).** A classe é o "molde" de um lançamento. Separar o modelo (`transacao.dart`) das telas deixa o código organizado e permite testar as contas sem abrir nenhuma tela.

**6. `async` / `await` / `Future`.** Ler e gravar no celular demora alguns milissegundos. `async` marca a função como "demorada", e `await` espera o resultado **sem travar o app**.

**7. JSON.** O `shared_preferences` só guarda tipos simples (texto, número). Então transformamos: `Transacao` → mapa (`paraMapa`) → texto JSON (`jsonEncode`) → salva. Na volta, fazemos o caminho inverso (`jsonDecode` → `Transacao.deMapa`).

**8. Navegação (`Navigator`).** As telas funcionam como uma pilha: abrir a folha de lançamento coloca ela em cima, e `pop` tira ela e devolve um resultado (`Guardar` ou `Apagar`) para quem abriu.

## Detalhes de design que entraram no código

**Tema centralizado (`tema.dart`).** As cores claras e escuras ficam num arquivo só. As telas pedem `Cores.de(context).tinta`, por exemplo, e recebem a cor do tema em uso.

| Detalhe | Onde | Por quê |
|---|---|---|
| Fonte própria (Manrope) | `pubspec.yaml` + `tema.dart` | Dá identidade ao app |
| Saldo grande, "R$" menor | `_Destaque` em `tela_inicio.dart` | O número é o protagonista |
| Algarismos que rolam | `NumeroRolante` em `componentes.dart` | O usuário percebe que o valor mudou e para que lado |
| Algarismos de largura fixa | `algarismosFixos` em `tema.dart` | O número não "treme" e os valores ficam alinhados |
| Gasto em preto, entrada em verde | `_Item` em `tela_inicio.dart` | Vermelho em todo almoço parece bronca |
| Teclado próprio, em centavos | `_Teclado` em `folha_lancamento.dart` | Mesmo jeito do Pix: não existe vírgula no lugar errado |
| O app recua quando a folha sobe | `casca.dart` | Mostra que a tela continua ali atrás; os dois andam juntos até no arraste |
| Botão encolhe ao toque | `Toque` em `componentes.dart` | A resposta aparece no instante em que o dedo encosta |
| Animação desligada se o aparelho pede | `duracao` em `tema.dart` | Algumas pessoas passam mal com movimento |
| "Desfazer" ao apagar | `casca.dart` | É fácil arrastar sem querer |
| Seta além da cor | `_Total` em `tela_inicio.dart` | Daltônicos podem não diferenciar verde de vermelho |

## Perguntas prováveis e respostas

**Por que Flutter?** Com um código só, o app roda em Android, iOS, Web e Desktop.

**Onde os dados ficam salvos?** No próprio celular, com a biblioteca `shared_preferences` (no Android ela usa o armazenamento interno do app). Se desinstalar o app, os dados somem.

**Por que o valor é sempre positivo e existe o campo `ehEntrada`?** Fica mais simples para o usuário (ele não precisa digitar sinal de menos) e para somar separado entradas e gastos.

**Por que o saldo não é guardado numa variável?** Porque ele é calculado a partir da lista. Se guardássemos, ele poderia ficar diferente da lista (ex.: apagou um item e esqueceu de atualizar o saldo). Calculando sempre, isso nunca acontece.

**Por que o valor é guardado em centavos, e não em reais com vírgula?** Porque o computador não guarda 0,10 exato em `double` (0.1 + 0.2 dá 0.30000000000000004). Com centavos em `int`, a conta sempre fecha.

**O que mudou no campo de valor?** Na versão 1 a pessoa digitava texto, e "1.500" virava R$ 1,50. Agora só existem os números do teclado do app, que entram pelos centavos.

**E quem já tinha lançamentos salvos na versão 1?** O `Transacao.deMapa` reconhece o formato antigo e converte. Se os dados estiverem ilegíveis, o app guarda uma cópia em vez de apagar.

**Por que `_` no nome de algumas coisas?** No Dart, `_` deixa a variável, função ou classe privada: só pode ser usada dentro daquele arquivo.

**Como vocês testaram?** Com testes automáticos (`flutter test`): contas, datas, formatação e leitura dos dados antigos, e testes que abrem o app para lançar, editar, trocar a data, apagar e desfazer, em três tamanhos de tela e nos dois temas.

**O que vocês melhorariam?** Categorias próprias, lançamentos que se repetem todo mês e metas de gasto.

# Nova tela inicial e "E se eu comprar?"

Situação: **aprovado e construído em 26/12/2026** (`lib/simulador.dart`, `lib/folha_simulador.dart` e `lib/tela_inicio.dart`).

## Para quê

Os apps mostram o que já foi gasto. O Fold passa a responder, antes de pagar: *posso?*
Serve principalmente a quem usa vários cartões e compra para outras pessoas.

## A conta por trás

Hoje a previsão conta só o que está marcado: contas fixas, faturas e parcelas. Ela não sabe que a pessoa vai ao mercado no mês que vem, então promete demais. As duas telas novas usam uma previsão mais honesta:

- **Gasto do dia a dia** = média dos três últimos meses fechados, sem contas fixas, parcelas e o que alguém vai devolver. Com menos de um mês fechado, a tela diz que ainda está aprendendo e não arrisca um número.
- **Sobra do mês** = entradas − contas − faturas − dia a dia − o que falta guardar para as metas.
- **Folga** = o menor acumulado entre este mês e os dois próximos. Uma fatura alta em fevereiro já segura o gasto de dezembro.
- **Livre para gastar hoje** = para o fim deste mês e dos dois próximos, o que sobra até lá dividido pelos dias até lá; vale o menor dos três, menos o que já foi gasto hoje. Mudou ao construir: dividir só pelos dias deste mês dava um valor absurdo no dia 30. Nunca fica negativo: vira "Hoje, melhor não gastar" e mostra o motivo.

O que alguém deve não entra na conta até ser devolvido.

## Tela inicial, de cima para baixo

1. **Livre para gastar hoje**, grande. Um toque abre a conta explicada linha por linha.
2. **E se eu comprar?**, sempre no mesmo lugar.
3. **Agora**: no máximo três avisos, nesta ordem: conta atrasada, gasto que chegou do banco, conta vencendo, assinatura que subiu, limite perto do fim. Sem aviso, a parte some.
4. **Cartões**, com a fatura de cada um. Marca o melhor para comprar hoje.
5. **Mês**: entrou, saiu, sobrou e o ritmo dos gastos, que é o topo de hoje.
6. **Lançamentos** do mês, como hoje.

## E se eu comprar?

- **Entrada:** valor no teclado que já existe e parcelas de 1x a 12x. O nome é opcional.
- **Resposta em uma frase:** *Cabe*, *Cabe, mas aperta em fevereiro* ou *Não cabe: faltam R$ 90 em fevereiro*. "Aperta" é quando a sobra do pior mês fica abaixo de 10% das entradas dele.
- **Os próximos meses** em barras, com e sem a compra. Mudam enquanto a pessoa mexe.
- **Melhor cartão:** o que demora mais para vencer e tem limite livre.
- **Melhor jeito:** testa de 1x a 12x sem juros e sugere o menor número de parcelas que cabe.
- **Quando daria:** se não cabe agora, o primeiro mês em que caberia.
- **Metas:** quantos meses cada uma atrasa.
- **No fim:** *Comprei* abre o lançamento preenchido, ou *Deixar para depois*.

Fora desta versão: juros, financiamento e guardar uma lista de desejos.

## Caminhos pensados

| Caminho | Prós e contras |
|---|---|
| **Conta feita no aparelho** (escolhido) | Funciona sem internet e dá para explicar cada número. Reaproveita `Panorama`. |
| Perguntar a uma IA | Conversa mais solta, mas custa por uso, precisa de internet e pode errar conta. |
| Só "pode" ou "não pode" pelo saldo | Rápido de fazer, mas ignora fatura e parcelas, que são o problema. |

## Como saber que ficou pronto

- Testes: fatura que fecha hoje, parcela que passa do ano, mês sem histórico, meta sem prazo, dois cartões.
- A soma da tela "por que esse número" bate com o destaque, centavo por centavo.
- Conferido a 390 px e 1280 px, claro e escuro.

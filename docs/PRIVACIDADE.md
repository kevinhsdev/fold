# Política de privacidade do Fold

Versão 3.3, de 29 de dezembro de 2026.

O Fold é um aplicativo para controlar o próprio dinheiro. Ele não tem anúncio, não vende dados e não usa ferramenta para acompanhar o que você faz. O código é aberto: qualquer pessoa pode conferir em github.com/kevinhsdev/fold.

## Em resumo

- Sem conta, seus lançamentos ficam só no seu aparelho.
- Com conta, que é opcional, uma cópia fica guardada na internet para aparecer nos seus outros aparelhos.
- Você pode apagar tudo quando quiser, direto no aplicativo.

## O que fica no seu aparelho

- Lançamentos, cartões (nome, banco, dias e limite), contas fixas, metas, limites e categorias.
- O nome que você escolheu, o nome do seu negócio, quanto você gasta por mês e a data em que conferiu o saldo.
- O nome de quem te deve, se você anotar. É um dado de outra pessoa: escreva só o necessário.

O Fold nunca pede número de cartão, senha do banco nem CPF. Não coloque esses dados nas descrições.

## Se você criar uma conta

Vão para o servidor do Fold: seu nome, seu e-mail, sua senha (embaralhada, de um jeito que ninguém consegue ler) e os dados da lista acima, menos a data em que conferiu o saldo. A conexão é cifrada.

- **Render** é a empresa que hospeda o servidor.
- **Neon** é a empresa que guarda o banco de dados.
- O endereço de internet do seu aparelho é usado por alguns minutos para barrar quem tenta adivinhar senhas. As empresas acima também podem registrar o acesso, como faz todo site.
- Quando a troca de senha por e-mail estiver ligada, uma empresa de envio de e-mail recebe seu endereço e o código. O código vale por 15 minutos.

Essas empresas ficam fora do Brasil ou podem guardar dados fora dele. Os servidores não são cifrados de ponta a ponta: quem cuida do Fold consegue, tecnicamente, acessar o banco de dados, e só faz isso para manter o serviço funcionando ou para atender um pedido seu.

## Notificações do banco (só no Android)

Só acontece se você der o acesso, nos ajustes do Android.

- O Android dá acesso a todas as notificações. O Fold olha de qual aplicativo cada uma veio e ignora na hora as que não são de banco, de carteira digital ou de loja que tem cartão.
- Dessas, guarda título e texto apenas das que falam de dinheiro. As que têm código ou senha são ignoradas.
- Isso acontece mesmo com o aplicativo fechado.
- O texto fica só no celular e não vai para a internet. Se você tiver conta, vai para ela apenas o que virar lançamento.
- O texto original é apagado quando o Fold o lê. O gasto que ele encontrou espera você lançar ou descartar.
- Para desligar: Configurações do Android, acesso a notificações, Fold.

## Lembretes (só no Android)

São marcados no próprio celular, sem internet, e só se você ligar em Ajustes. A notificação diz o nome da conta, nunca o valor. Se o seu celular esconde o conteúdo na tela bloqueada, nem o nome aparece.

## Widget (só no Android)

Se você puser o widget do Fold na tela inicial, ou na tela de fora de um celular dobrável, ele mostra quanto dá para gastar hoje, quanto você já gastou e o nome de uma conta atrasada. Quem olhar o celular consegue ler, em alguns aparelhos até com a tela bloqueada. Só aparece se você colocar, e some quando você remove.

## Voz, câmera e WhatsApp

- **Falar:** quem transforma a voz em texto é o serviço de voz do seu celular, em geral o do Google, com as regras dele. O Fold recebe só o texto.
- **Foto da etiqueta:** quem fotografa é o aplicativo de câmera. A leitura é feita no celular e a foto é apagada em seguida. A peça que lê o texto é do Google (ML Kit) e pode enviar ao Google dados técnicos, como modelo do aparelho, versão do aplicativo e desempenho. A foto e o texto não vão.
- **Cobrar:** abre o WhatsApp com a mensagem pronta. Você escolhe o contato e envia. Nada é enviado sozinho.

## O site

O site é hospedado no GitHub Pages e, ao abrir, baixa peças do Google (o desenho das telas e algumas letras). As duas empresas veem o endereço de internet do seu aparelho, como em qualquer site. Seus lançamentos ficam guardados no navegador: limpar os dados do navegador apaga o que está só ali. Em computador de outra pessoa, saia da conta ao terminar.

## Cópia automática do Android

O Google pode guardar uma cópia dos dados do Fold na sua conta Google, se a cópia do celular estiver ligada. Isso só acontece quando ela é cifrada com o bloqueio de tela, no Android 9 ou mais novo. A chave que mantém você conectado não vai junto: no celular novo, entre de novo na conta.

## Arquivos que você guarda

A cópia de segurança e a planilha para o contador vão para onde você escolher. Elas não têm senha: quem abrir consegue ler.

## Por quanto tempo

- No aparelho: até você apagar ou desinstalar.
- Na conta: até você apagar a conta. Ela não expira sozinha.
- Ao apagar a conta, tudo some do servidor na hora. O histórico de segurança do banco de dados pode guardar uma versão antiga por mais algumas horas ou dias, até ser substituído.

## Como apagar

- **Um item:** abra e toque na lixeira.
- **A conta e tudo o que está nela:** Ajustes, Conta na internet, Segurança, Apagar minha conta.
- **Só deste aparelho, mantendo a conta:** Ajustes, Conta na internet, Sair da conta. Os gastos do banco que esperavam sua conferência também são apagados.
- **Tudo, se você não tem conta:** desinstale o aplicativo ou limpe os dados do site no navegador.

## Seus direitos

A lei brasileira de proteção de dados (LGPD) garante que você veja, corrija, leve embora e apague seus dados. Quase tudo dá para fazer no próprio aplicativo: a cópia de segurança leva tudo em um arquivo. Para o resto, ou para tirar dúvida, fale com quem cuida do Fold: kevinhs07@outlook.com.

## Se esta política mudar

A data do começo muda, e a versão nova aparece aqui, no aplicativo e no código aberto.

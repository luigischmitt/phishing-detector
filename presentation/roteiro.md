# Roteiro da apresentação (15 min)

| Parte | Tempo | Slides |
|---|---|---|
| i) Definição e apresentação do trabalho | ≈3 min 30 s | 1–6 |
| ii) Modelagem, ferramentas e conceitos | ≈5 min 30 s | 7–12 |
| iii) Resultados | ≈6 min | 13–16 |

Em cada slide, **Na tela** é o que vai no slide e o texto citado é a fala. O ritmo é de uns 140 palavras por minuto.
Tudo que aparece nos slides (emails, domínios, marcas) é **fictício** e vem de `datasets/emails.jsonl` ou de `demo/`. Nunca mostre uma URL real de phishing.

---

# Parte i) Definição e apresentação do trabalho

## Slide 1 · Capa (≈15 s)

**Na tela:** o peixinho grande, "Phishing Detector", a frase "Um peixinho que fica de olho na sua tela e avisa quando algo cheira a golpe" e os nomes do grupo.

> Oi, pessoal. O nosso trabalho se chama **Phishing Detector**: um peixinho azul que fica de olho na sua tela e avisa quando alguma coisa cheira a golpe.

## Slide 2 · O que é phishing (≈45 s)

**Na tela:** à esquerda, o email fictício "Seu Pix foi bloqueado" com a urgência e o link marcados em vermelho. À direita, três itens: **se passa por alguém de confiança**, **cria urgência**, **leva a um link falso**.

> Phishing é um golpe em que alguém se passa por uma empresa de confiança, como um banco, os Correios ou a Receita, para fazer você entregar uma senha, os dados do cartão ou um Pix.
>
> Chega por email, SMS e WhatsApp, e quase sempre segue a mesma receita. Primeiro, a **urgência**: "seu Pix foi bloqueado, regularize em 24 horas". Depois, um **link** que parece oficial, mas não é. Por exemplo, `pix-liberacao-itau.com` tem "itau" no nome, mas não tem nada a ver com o Itaú.
>
> E na pressa ninguém para pra ler o endereço com calma. É por isso que funciona.

## Slide 3 · Como a pessoa cai (≈35 s)

**Na tela:** quatro passos em linha: 1 **recebe** a mensagem → 2 **clica** no link → 3 cai numa **página falsa** → 4 **digita** os dados. Uma chave sob o passo 1: "filtro de spam". Uma chave azul sob os passos 3 e 4: "ninguém está ajudando aqui".

> O caminho de um golpe tem quatro passos. A pessoa recebe a mensagem, clica no link, cai numa página falsa quase idêntica à verdadeira, e digita os dados.
>
> O filtro de spam tenta agir no primeiro passo, e muita coisa passa. Mas quando a pessoa já está na página falsa, prestes a digitar a senha, não tem mais nada protegendo ela.

## Slide 4 · O que já existe e por que não basta (≈50 s)

**Na tela:** à esquerda, um desenho genérico de site verificador: "Cole aqui a URL ou o email suspeito → Verificar". À direita, a frase grande: **"Quem desconfia não cai. Quem cai não desconfiou."**

> Quando começamos, fomos ver o que já existia. Achamos vários sites verificadores, como o VirusTotal: você entra no site, cola o link ou o email suspeito e ele diz se é phishing.
>
> O problema é que isso depende de a pessoa **já desconfiar**. E quem desconfia normalmente já não cai no golpe. A pessoa que cai é justamente a que não notou nada: ela clicou, viu uma página igual à do banco e digitou a senha. Ela nunca vai parar pra copiar o link e colar num site de verificação.
>
> Não encontramos nenhuma ferramenta que fizesse o contrário: em vez de a pessoa ir até a verificação, a verificação ir até a pessoa, na hora que importa.

## Slide 5 · A nossa ideia: um Phishing Detector (≈40 s)

**Na tela:** à esquerda, um desenho de tela do Mac com o navegador numa página falsa e o peixinho no canto com o balão "Esse site está fingindo ser o Itaú: o endereço real é verifica.ru". À direita, as três regras: 🔒 **tudo no seu computador** · 💸 **custo zero** · 🪶 **leve**.

> Então o que é o nosso Phishing Detector? É um app para Mac que fica quietinho na barra de menu e observa o que aparece na tela: o endereço do site aberto no navegador e o email que você está lendo. A pessoa não precisa fazer nada.
>
> Se algo parece golpe, o peixinho aparece no canto e explica o porquê, em linguagem simples.
>
> E a gente se impôs três regras. **Tudo roda no seu computador**: um app que lê a sua tela não pode mandar isso para a internet. **Custo zero**: nada pago. E **leve**: perto de zero de CPU quando não está acontecendo nada.

## Slide 6 · Como dividimos o trabalho (≈25 s)

**Na tela:** três colunas, todas com o selo "✓ Pronta".
- **Fase 1 · MVP:** endereço do Safari e do Chrome, heurísticas, peixinho, sites confiáveis e histórico.
- **Fase 2 · Listas de phishing:** listas públicas atualizadas a cada 6 h, busca local, Google Safe Browsing opcional.
- **Fase 3 · Além do navegador:** emails no Mail e no Gmail, leitura da tela por OCR, IA local para casos em dúvida.

> Dividimos em três fases, e as três estão prontas. A primeira detecta sites falsos no navegador. A segunda adiciona listas públicas de sites de phishing já denunciados. E a terceira vai além do navegador: lê emails, lê a tela quando não tem texto, e usa uma IA que roda no próprio Mac para os casos em dúvida.
>
> Agora vou mostrar como isso funciona por dentro.

---

# Parte ii) Modelagem, ferramentas e conceitos

## Slide 7 · A ideia central: camadas, do barato ao caro (≈55 s)

**Na tela:** uma escada de cima para baixo, com o custo de cada degrau ao lado:
1. **Evento:** trocou de app ou de janela *(grátis: o sistema avisa)*
2. **Leitura:** endereço da aba e texto da janela *(milissegundos)*
3. **Heurísticas e listas** *(microssegundos)*
4. **OCR**, só se a janela não tem texto *(≈0,27 s)*
5. **IA local**, só se ficou em dúvida *(segundos)*
6. 🐟 **Peixinho** aparece

> O maior desafio de um app que vigia a tela é não pesar no computador. A nossa resposta foi organizar a detecção em camadas, da mais barata para a mais cara.
>
> Ele não fica tirando print da tela o tempo todo. Ele espera o sistema avisar que algo mudou, como trocar de aba ou de janela. Aí ele lê o endereço e o texto, o que leva milissegundos, e passa pelas heurísticas, que levam microssegundos.
>
> As camadas caras, que são o OCR e a IA, só rodam quando as anteriores não conseguem decidir. Por isso, parado, ele fica perto de zero de CPU.

## Slide 8 · Ferramentas (≈40 s)

**Na tela:** uma grade com uma linha por ferramenta:
- **Swift e SwiftUI:** app nativo de barra de menu (macOS 26)
- **Acessibilidade e AppleScript:** ler a tela sem tirar print
- **ScreenCaptureKit e Vision:** OCR
- **Foundation Models:** a IA da Apple que roda no Mac, sem internet
- **SwiftData:** histórico e sites confiáveis
- **GitHub:** issues, PRs e testes automatizados

> Usamos só ferramentas nativas da Apple, então nada pago. Swift e SwiftUI para o app. A API de Acessibilidade, que é a mesma usada pelos leitores de tela para pessoas cegas, e o AppleScript para ler o que está na tela sem tirar print. ScreenCaptureKit e Vision para o OCR. E o Foundation Models, que é o modelo de IA que a Apple colocou dentro do macOS e roda sem internet.
>
> O trabalho foi organizado no GitHub: uma issue por funcionalidade, cada uma com seu pull request e seus testes.

## Slide 9 · Como se reconhece um endereço falso (≈65 s)

**Na tela:** uma tabela de sinais e, ao lado, a fórmula com um exemplo.

| Sinal | Exemplo fictício | Peso |
|---|---|---|
| Banco no começo, site real no fim | `itau.com.br.verifica.ru` | 0,80 |
| Letra de outro alfabeto | `аpple.com` (com "а" cirílico) | 0,80 |
| Marca dentro de outro nome | `nubank-cliente.com` | 0,75 |
| Uma letra de diferença | `mercadolvre.com` | 0,65 |
| Número no lugar do nome | `http://185.23.41.7/login` | 0,50 |
| Sem https, final arriscado | `http://`, `.xyz` | 0,10–0,15 |

**score = 1 − Π(1 − peso)** · acima de 0,7, o peixinho avisa
Exemplo: 0,80 + 0,10 → 1 − 0,20 × 0,90 = **0,82**

> O golpista quer que o endereço pareça oficial. Então ele coloca o nome do banco no começo, como em `itau.com.br.verifica.ru`, mas quem manda no endereço é o final: esse site é o `verifica.ru`. Ou ele troca uma letra por outra idêntica de outro alfabeto, ou erra uma letra só.
>
> Cada sinal tem um peso, e eles se combinam com essa fórmula, que funciona como probabilidade: cada sinal novo aumenta o risco, mas o total nunca passa de 1. Sinais fracos, como não ter https, sozinhos não disparam nada; só contam junto com outros. É isso que evita alarme falso em site legítimo.

## Slide 10 · Lendo um email (≈55 s)

**Na tela:** o email fictício "Seu Pix foi bloqueado" com três marcações:
1. Remetente `itau-seguranca.com.ru`: **não é do Itaú**
2. O link **mostra** `www.itau.com.br/pix` mas **leva** a outro site
3. "em até 24 horas", "sua conta será encerrada": **roteiro de golpe** (pesa pouco)

Rodapé: "Frases com negação, como 'nunca pedimos sua senha', não contam."

> No email, cada link passa pelas mesmas regras, e o texto também conta. O sinal mais forte é o link que mostra um endereço e leva a outro: aqui aparece `itau.com.br`, mas o clique vai para outro site. O remetente também não é do Itaú.
>
> As palavras de golpe, como urgência e ameaça de bloqueio, pesam pouco, porque email de verdade também fala da sua conta. E frase com negação, como "nunca pedimos sua senha", não conta. Texto sozinho nunca faz o peixinho aparecer; no máximo, pede uma segunda opinião para a IA.

## Slide 11 · Listas de phishing sem expor quem usa (≈40 s)

**Na tela:** uma seta entrando no Mac: "listas públicas (OpenPhish, URLhaus, Phishing.Database) a cada 6 h". Um selo: "busca local em 12 µs". Uma seta fina saindo, com o rótulo "Safe Browsing, opcional: só 4 bytes de um hash, nunca o endereço".

> Só as regras não pegam tudo, porque muito golpe real tem um endereço sem nada de estranho. Para esses, o app baixa listas públicas de sites já denunciados, a cada seis horas, e consulta tudo no próprio computador, em 12 microssegundos.
>
> Olhem a direção das setas: as listas entram, mas nada sobre você sai. O Google Safe Browsing é opcional e vem desligado. E mesmo ligado ele não manda o endereço, só os 4 primeiros bytes de um código calculado a partir dele.

## Slide 12 · OCR e IA, só quando precisa (≈45 s)

**Na tela:** à esquerda, um PDF falso aberto no Preview: "sem texto → print só desta janela → Vision lê". À direita, uma régua de 0 a 1 com a faixa **0,3 a 0,7** marcada como "dúvida → IA local", e embaixo: "a IA recebe só remetente, assunto, primeiras linhas e links".

> Algumas janelas, como um PDF ou uma imagem, não têm texto que dê para ler direto. Nesse caso o app tira print só daquela janela, e só se ela mudou, e lê o texto com o Vision, da Apple.
>
> E quando o resultado fica em dúvida, com o risco entre 0,3 e 0,7, ele pede uma segunda opinião para a IA local. Ela recebe só um trecho curto do email e devolve o risco, a marca que está sendo imitada e o motivo em uma frase, que o peixinho mostra. Num Mac sem Apple Intelligence, o app continua funcionando com as outras camadas.
>
> Agora vamos ver isso funcionando.

---

# Parte iii) Resultados

## Slide 13 · Demonstração ao vivo (≈2 min 30 s)

**Na tela:** o próprio Mac. Deixe o Safari e o app abertos antes de começar.

1. **Barra de menu (15 s):** mostre o ícone do peixe e abra o menu.
   > Ele mora aqui na barra de menu. Não aparece no Dock e não atrapalha.
2. **Email falso (60 s):** abra `demo/fake-gmail-pix.html` no Safari. O peixinho entra pelo canto.
   > Esse é um email falso que a gente montou imitando o Gmail. Eu só abri o email, não fiz mais nada. E o peixinho já apareceu: ele diz que o link mostra um endereço do Itaú, mas leva para outro site.

   Clique em **"Got it"**.
3. **Site de verdade (30 s):** abra o site de um banco brasileiro.
   > Agora, num site de verdade, nada acontece. E isso também é resultado: um alarme que toca à toa ensina a pessoa a ignorar.
4. **Histórico (30 s):** abra "History…" e mostre o alerta registrado.
   > Fica um histórico, e ele guarda só o nome do site, nunca o endereço completo.

**Plano B:** grave a demo antes e deixe o vídeo aberto. Se algo falhar, diga "vou mostrar a gravação". O item "Test alert" do menu também faz o peixinho aparecer na hora.

## Slide 14 · Números (≈1 min 30 s)

**Na tela:** quatro cartões grandes.
- **0 de 366** sites legítimos com alarme falso (os 300 mais acessados do mundo e 66 brasileiros)
- **10 de 10** emails de golpe detectados, **0 de 10** alarmes falsos
- **150 de 150** phishings reais já listados detectados com as listas, contra **5 de 150** só com as regras
- **12 µs** por busca na lista · **0,27 s** por OCR

Linha de apoio: "174 testes automatizados · 19 pull requests"

> Testamos contra um conjunto fixo: 300 endereços reais de phishing, tirados do OpenPhish, e 366 sites legítimos, os 300 mais acessados do mundo e 66 brasileiros.
>
> O número que mais importa pra gente é o primeiro: **zero alarme falso**. Nos emails, pegamos os 10 golpes, também sem nenhum alarme falso.
>
> E o terceiro é o mais honesto. Só com as regras, a gente pegava 5 de 150 golpes reais, porque a maioria não tem nada de estranho no endereço. Com as listas, pega os 150. Uma camada completa a outra: as regras pegam o golpe novo e óbvio, e a lista pega o que já foi denunciado.

**Antes de apresentar:** meça a CPU parada e a RAM no Instruments (issue #15) e o acerto da IA (`ModelEvaluationTests`, comando em `docs/foundation-models-metrics.md`). Se não der tempo, deixe esses números de fora.

## Slide 15 · Limitações e próximos passos (≈1 min)

**Na tela:** duas colunas.
- **Limitações:** golpe com endereço comum e ainda não denunciado pode passar · só Mac · emails só no Mail e no Gmail · o conjunto de emails é pequeno (20, escritos por nós).
- **Próximos passos:** WhatsApp Web e Outlook · testar com mais emails reais · levar para o celular, onde chega a maior parte dos golpes.

> Tem limitações. Um golpe com endereço comum, que ninguém denunciou ainda, pode passar. Por enquanto é só para Mac, e os emails só são lidos no Mail e no Gmail. E o nosso conjunto de emails é pequeno e foi escrito por nós, então esse 10 de 10 ainda precisa de um teste maior.
>
> Como próximos passos, queremos ler o WhatsApp Web e o Outlook, testar com mais emails reais e levar a ideia para o celular, que é onde a maior parte dos golpes chega.

## Slide 16 · Encerramento (≈30 s)

**Na tela:** o peixinho grande e "Perguntas?".

> Para fechar: os verificadores que existem hoje esperam a pessoa desconfiar. O nosso faz o contrário: vai até ela, na hora que importa, entre o clique e a digitação, e explica o motivo em linguagem simples. Tudo no próprio computador, leve e de graça.
>
> Obrigado. Perguntas?

---

## Dicas

- **Se estiver passando do tempo:** encurte o slide 8 para "só ferramentas nativas da Apple, nada pago" e corte os próximos passos do slide 15.
- **Divisão entre apresentadores:** troque de pessoa no slide 7 (parte ii) e no slide 13 (parte iii).
- **App em inglês:** o peixinho fala em inglês na demo. Avise a plateia ou traduza o `Localizable.xcstrings` para pt-BR antes.
- **Perguntas prováveis:**
  - *"E se o golpista usar um site novo?"* As regras pegam o óbvio e a IA olha o texto do email. Um endereço comum e nunca denunciado é a principal limitação.
  - *"Isso não é um spyware?"* Nada sai do Mac. A única coisa que o app baixa são as listas públicas, e o Safe Browsing opcional manda só 4 bytes de um código, nunca o endereço.
  - *"Por que não usar o ChatGPT?"* Porque o conteúdo da tela sairia do computador, e teria custo.

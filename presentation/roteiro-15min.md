# Roteiro: apresentação final (15 min)

| Parte | Tempo | Slides |
|---|---|---|
| i) Definição e apresentação do trabalho | 3 min | 1–5 |
| ii) Modelagem, ferramentas e conceitos | 6 min | 6–11 |
| iii) Resultados: demonstração, números e conclusão | 6 min | 12–16 |

Ritmo: cerca de 140 palavras por minuto. As falas abaixo são o texto a dizer; os blocos "Na tela" descrevem o slide.
Tudo que aparece nos slides (emails, domínios, marcas) é **fictício** e vem de `datasets/emails.jsonl` ou de `demo/`.

---

# Parte i) Definição e apresentação do trabalho (3 min)

Os slides 1 a 4 seguem `roteiro-parte-1.md` sem mudanças. **Só o slide 5 muda**, porque agora as três fases estão prontas.

## Slide 5 · Escopo e etapas (≈30 s)

**Na tela:** as três fases lado a lado, todas com o selo "✓ Pronta", e os itens de cada uma.
- Fase 1 · MVP: URL do Safari e do Chrome, heurísticas de URL, peixinho, sites confiáveis e histórico.
- Fase 2 · Blocklists: OpenPhish, URLhaus e Phishing.Database, atualização a cada 6 h, busca em ~12 µs, Google Safe Browsing opcional.
- Fase 3 · Além do navegador: leitura de emails (Mail e Gmail), OCR da tela e IA local para os casos em dúvida.

> Dividimos o trabalho em três fases, e as três estão prontas. A primeira, o MVP, detecta sites falsos no navegador. A segunda traz listas públicas de phishing conhecido. E a terceira vai além do navegador: lê emails, lê a tela por OCR quando não tem texto acessível, e usa um modelo de IA que roda no próprio Mac para os casos em dúvida.
>
> Agora vou mostrar como isso funciona por dentro.

---

# Parte ii) Modelagem, ferramentas e conceitos (6 min)

## Slide 6 · A ideia central: camadas, do barato ao caro (≈60 s)

**Na tela:** o fluxo do `README.md` simplificado, de cima para baixo, com um "custo" crescente ao lado:
1. **Evento:** mudou o app em foco ou o título da janela. *(grátis: o sistema avisa)*
2. **Leitura sem OCR:** URL da aba (AppleScript) e texto da janela (Acessibilidade). *(milissegundos)*
3. **Heurísticas + listas:** Swift puro. *(microssegundos)*
4. **OCR:** só se a janela não tem texto. *(~0,27 s)*
5. **IA local:** só se o resultado ficou em dúvida. *(segundos)*
6. **Peixinho** aparece, com os botões "Got it" e "This is safe".

> O desafio de um app que vigia a tela é não pesar no computador. A nossa resposta foi modelar a detecção em camadas, da mais barata para a mais cara.
>
> Ele não fica tirando print da tela o tempo todo. Ele espera o sistema avisar que algo mudou: trocou de app ou trocou o título da janela. Aí ele lê o endereço da aba e o texto da janela, o que leva milissegundos, e passa pelas heurísticas, que levam microssegundos.
>
> As camadas caras, o OCR e a IA, só rodam quando as anteriores não deram conta. Por isso, parado, o app fica perto de zero de CPU.

## Slide 7 · Ferramentas (≈45 s)

**Na tela:** uma grade de logos ou ícones com uma linha cada:
- **Swift e SwiftUI**, app nativo de barra de menu (macOS 26, Apple Silicon)
- **Accessibility API e AppleScript**, para ler a tela sem print
- **ScreenCaptureKit e Vision**, para o OCR
- **Foundation Models**, o modelo de linguagem on-device da Apple
- **SwiftData**, para o histórico e os sites confiáveis
- **Swift Testing e XcodeGen**, para os testes e o projeto
- **GitHub** (issues, milestones, PRs), para organizar o trabalho

> Tudo é nativo da Apple, então custo zero e nenhuma dependência paga. Swift e SwiftUI para o app. A API de Acessibilidade e o AppleScript para ler a tela sem tirar print. ScreenCaptureKit e Vision para o OCR. E o Foundation Models, que é o modelo de linguagem que a Apple colocou dentro do macOS e roda sem internet.
>
> Organizamos o trabalho em issues no GitHub, uma por funcionalidade, cada uma com seu pull request e seus testes.

*(Opcional, se quiserem contar: "Usamos o Claude Code como assistente de programação, com regras do projeto num arquivo `CLAUDE.md`: privacidade, custo zero e leveza." Se citar, mostre o arquivo por dois segundos.)*

## Slide 8 · Conceito 1: como se reconhece um endereço falso (≈75 s)

**Na tela:** à esquerda, uma tabela de sinais com exemplo e peso. À direita, a fórmula do score com um exemplo calculado.

| Sinal | Exemplo fictício | Peso |
|---|---|---|
| Subdomínio enganoso | `itau.com.br.verifica.ru` | 0,80 |
| Letra trocada por outra de outro alfabeto | `аpple.com` (com "а" cirílico) | 0,80 |
| Marca no nome de outro site | `nubank-cliente.com` | 0,75 |
| Uma letra de diferença | `mercadolvre.com` | 0,65 |
| IP no lugar do nome | `http://185.23.41.7/login` | 0,50 |
| Final de domínio arriscado, sem https | `.xyz`, `http://` | 0,10–0,15 |

Fórmula: **score = 1 − Π(1 − peso)**. Acima de 0,5 é suspeito, e acima de 0,7 o peixinho avisa que é phishing.
Exemplo: subdomínio enganoso (0,80) + sem https (0,10) → 1 − 0,20 × 0,90 = **0,82**.

> Primeiro conceito: como reconhecer um endereço falso. O golpista quer que o endereço pareça oficial. Então ele coloca o nome do banco no começo, como em `itau.com.br.verifica.ru`, mas o site de verdade é o que vem no final, `verifica.ru`. Ou troca uma letra por outra idêntica de outro alfabeto. Ou erra uma letra só.
>
> Cada sinal tem um peso, e eles se combinam com esta fórmula, que funciona como probabilidade: cada sinal novo aumenta o risco, mas nunca passa de 1. Sinais fracos, como não ter https, sozinhos não disparam nada; só pesam junto com outros. Isso evita alarme falso em site legítimo.

## Slide 9 · Conceito 2: lendo um email (≈60 s)

**Na tela:** o email fictício de `demo/fake-gmail-pix.html` ("Seu Pix foi bloqueado"), com três marcações:
1. Remetente `itau-seguranca.com.ru`, que não é do Itaú → **marca não bate**
2. O link **mostra** `www.itau.com.br/pix` mas **leva** a outro site → **texto do link enganoso** (0,70)
3. "em até 24 horas", "sua conta será encerrada" → **roteiro de golpe** (sinal fraco)

Nota de rodapé: frases com negação ("nunca pedimos sua senha") não contam.

> No email a gente usa as mesmas heurísticas em cada link e soma sinais do texto. O mais forte é o link que mostra um endereço e leva a outro: aqui aparece `itau.com.br`, mas o clique vai para um site russo. O remetente também não é do Itaú.
>
> As palavras de golpe, como urgência e ameaça de bloqueio, contam pouco, porque email legítimo também fala "sua conta". E se a frase tem negação, como "nunca pedimos sua senha", ela não conta. Texto sozinho nunca dispara o peixinho; no máximo manda para a IA dar uma segunda opinião.

## Slide 10 · Conceito 3: listas de phishing sem expor quem usa (≈45 s)

**Na tela:** duas setas. Para dentro do Mac: "listas públicas (OpenPhish, URLhaus, Phishing.Database), a cada 6 h". Para fora do Mac: só no Safe Browsing (opcional), "4 bytes de um hash, nunca a URL". Um selo: "busca local em ~12 µs".

> Heurística não pega tudo: muito phishing real tem um endereço sem nada de estranho. Para esses, a gente baixa listas públicas de sites já denunciados, a cada seis horas, e consulta tudo localmente, em 12 microssegundos.
>
> Repare na direção das setas: as listas entram, mas nada sobre você sai. O Google Safe Browsing é opcional e vem desligado. Mesmo ligado, o app não manda o endereço: manda só os 4 primeiros bytes de um hash, e só quando já bateu com a lista local.

## Slide 11 · Conceito 4: OCR e IA só quando precisa (≈45 s)

**Na tela:** à esquerda, um PDF falso no Preview com o caminho "sem texto acessível → print só da janela → Vision". À direita, um termômetro de score de 0 a 1, com a faixa **0,3–0,7** destacada como "zona cinza → IA local". Embaixo: "a IA recebe só um trecho: remetente, assunto, primeiras linhas e links".

> Algumas janelas, como um PDF ou uma imagem, não expõem texto. Nesse caso o app tira print só daquela janela, e só se ela mudou, e lê com o Vision da Apple.
>
> E quando o score fica na zona cinza, entre 0,3 e 0,7, a gente pede uma segunda opinião ao modelo de IA local da Apple. Ele recebe só um trecho curto e devolve uma resposta estruturada: o risco, a marca imitada e o motivo em uma frase, que o peixinho mostra. Sem Apple Intelligence, o app continua funcionando com as outras camadas.
>
> Agora vamos ver isso funcionando.

---

# Parte iii) Resultados (6 min)

## Slide 12 · Demonstração ao vivo (≈2 min 30 s)

**Na tela:** o próprio Mac, sem slide. Deixe tudo aberto antes de começar.

Roteiro da demo, nesta ordem:
1. **Barra de menu** (15 s): mostre o ícone do peixe e abra o menu ("History…" e "Lists updated…", a data da última atualização das listas).
   > Ele mora aqui na barra de menu e não aparece no Dock.
2. **Email falso no Safari** (60 s): abra `demo/fake-gmail-pix.html`. O peixinho entra pelo canto.
   > Esse é um email falso que a gente montou imitando o Gmail. Olha o peixinho explicando: o link mostra um endereço do Itaú, mas leva para outro site.
   Clique em **"Got it"**.
3. **Site confiável** (30 s): abra um site legítimo brasileiro (ex.: o do seu banco). Nada acontece.
   > Num site de verdade, nada acontece. Esse silêncio também é resultado.
4. **Histórico** (30 s): abra "History…" e mostre o alerta registrado, só com o domínio.
   > O histórico guarda só o domínio, nunca o endereço completo.

**Plano B:** grave a demo em vídeo antes e deixe aberto numa aba. Se algo falhar, diga "vou mostrar a gravação" e siga. O item "Test alert" do menu também mostra o peixinho na hora.

**Nunca abra uma URL real de phishing do dataset na apresentação**: muitas ainda estão no ar.

## Slide 13 · Números (≈1 min 30 s)

**Na tela:** quatro cartões grandes.

| | Resultado |
|---|---|
| Sites legítimos com alarme falso | **0 de 366** (top 300 do Tranco + 66 sites brasileiros) |
| Emails do dataset | **10/10 golpes detectados, 0/10 alarmes falsos** |
| Phishing real já listado (OpenPhish) | **150/150** com as listas, contra 5/150 só com heurísticas |
| Custo de cada camada | busca na lista: **12 µs** · OCR: **0,27 s** |

Linha de apoio: "174 testes automatizados · 19 PRs · 4,6 mil linhas de Swift"

> Testamos contra um conjunto fixo: 300 URLs reais de phishing do OpenPhish e 366 sites legítimos, os 300 mais acessados do mundo e 66 brasileiros. O número que mais importa para a gente é este: zero alarme falso. Um alarme que toca à toa ensina a pessoa a ignorar o peixinho.
>
> Nos emails, pegamos os 10 golpes sem nenhum alarme falso.
>
> E esse resultado do meio é o mais honesto: só com heurísticas, a gente pegava 5 de 150 phishings reais, porque a maioria não tem nada de estranho no endereço. Com as listas, pega os 150. As duas camadas se completam: a heurística pega o golpe novo e óbvio, a lista pega o que já foi denunciado.

**Antes de apresentar, preencha** (ou tire do slide):
- CPU parado e RAM do app, medidos no Instruments (issue #15 ainda está aberta).
- Acerto e latência da IA local: rode `ModelEvaluationTests` com `PD_EVALUATE_MODEL=1` (comando em `docs/foundation-models-metrics.md`).

## Slide 14 · Limitações (≈45 s)

**Na tela:** três itens curtos.
- Phishing novo, com endereço "limpo" e ainda fora das listas, passa.
- Só macOS; só Safari, Chrome, Mail e Gmail para leitura de texto.
- A IA depende de Apple Intelligence, e o dataset de emails é pequeno (20, escritos por nós).

> Tem limitações. Um golpe com endereço comum que ninguém denunciou ainda pode passar. A leitura de texto funciona em Safari, Chrome, Mail e Gmail. E o nosso conjunto de emails é pequeno e foi escrito por nós, então esse 10 de 10 precisa de um teste maior.

## Slide 15 · Próximos passos (≈30 s)

**Na tela:** WhatsApp Web e Outlook · conjunto maior de emails reais anonimizados · versão para iPhone (ex.: filtro de mensagens).

> Como próximos passos: ler WhatsApp Web e Outlook, testar com mais emails reais anonimizados e levar a ideia para o celular, onde boa parte dos golpes chega.

## Slide 16 · Encerramento (≈30 s)

**Na tela:** o peixinho grande, a frase de fechamento e "Perguntas?".

> Resumindo: um app leve, que roda todo no seu computador, de graça, e que aparece só na hora que importa, entre o clique e a digitação, explicando o motivo em linguagem simples. Obrigado. Perguntas?

---

## Dicas

- **Se estiver passando do tempo:** corte o slide 7 para 20 s (só diga "tudo nativo da Apple, custo zero") e o slide 15.
- **Divisão entre apresentadores:** troque de pessoa nas viradas i → ii (slide 6) e ii → iii (slide 12).
- **Idioma do app:** hoje o app está todo em inglês, então o peixinho fala em inglês na demo. Avise ("o app está em inglês") ou traduza o `Localizable.xcstrings` para pt-BR antes.
- **Perguntas prováveis:**
  - *"E se o golpista usar um domínio novo?"* As heurísticas pegam o óbvio, e a IA pega o texto suspeito do email. O endereço limpo e nunca denunciado é a limitação principal.
  - *"Isso não é um spyware?"* Nada sai do Mac. O único tráfego de rede é baixar as listas públicas, e o Safe Browsing opcional manda só 4 bytes de um hash.
  - *"Por que não usar o ChatGPT?"* Porque mandaria o conteúdo da tela para fora do computador, e teria custo.

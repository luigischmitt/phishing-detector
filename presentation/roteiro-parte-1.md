# Roteiro: Parte i) Definição e apresentação do trabalho (2 a 3 min)

Meta: cerca de 380 palavras faladas, em ritmo calmo, dá uns 2min40s.
Os slides estão em `slides.html` (setas ← → para navegar, `N` mostra estas falas na tela).

---

## Slide 1 · Capa (≈15 s)

> Oi, pessoal. O nosso trabalho se chama **Phishing Detector**: um peixinho azul que fica de olho na sua tela e avisa quando alguma coisa "cheira a golpe".

---

## Slide 2 · O problema (≈40 s)

> Phishing é quando alguém se passa por uma empresa de confiança, como um banco, os Correios ou a Receita, para fazer você entregar senha, dados do cartão ou um Pix.
>
> No Brasil isso chega todo dia por email, SMS e WhatsApp. O texto sempre segue a mesma receita: **urgência** ("seu Pix foi bloqueado, regularize em 24 horas") e um **link** que parece oficial, mas não é. Por exemplo: `pix-liberacao-itau.com` tem "itau" no nome, mas não é do Itaú.
>
> E o problema é que, na pressa, ninguém para pra ler o endereço com cuidado.

---

## Slide 3 · O processo que estudamos (≈40 s)

> O processo que a gente estudou é **o caminho de um golpe**, do recebimento até o prejuízo. São quatro passos:
>
> 1. a pessoa **recebe** a mensagem;
> 2. **clica** no link;
> 3. cai numa **página falsa**, quase idêntica à verdadeira;
> 4. e **digita** os dados.
>
> Os filtros de spam tentam agir no passo 1, e muita coisa passa. Quando a pessoa já está no passo 3, olhando pra página, ninguém mais está ajudando. **É exatamente aí que a gente quer entrar**: entre o clique e a digitação.

---

## Slide 4 · A nossa proposta (≈40 s)

> A nossa solução é um app nativo pra macOS, feito em Swift, que fica quietinho na barra de menu.
>
> Ele observa o endereço da aba ativa no Safari e no Chrome. Se o site parece falso, o peixinho aparece no canto da tela e explica **o porquê**, em linguagem simples, sem jargão técnico.
>
> E a gente se impôs três regras: **tudo roda no próprio computador**, nada da sua tela sai da máquina; **custo zero**, sem serviços pagos; e **leve**, quase 0% de CPU quando não tem nada acontecendo.

---

## Slide 5 · Escopo e etapas (≈25 s)

> Dividimos o trabalho em três fases. A **fase 1**, o MVP, já está pronta: detecta sites falsos no navegador. A **fase 2** adiciona listas de sites de phishing conhecidos. E a **fase 3** vai além do navegador: emails, leitura da tela por OCR e um modelo de IA local para os casos em dúvida.
>
> Agora vou mostrar **como** isso funciona por dentro.

*(Passa a palavra / transição para a parte ii: modelagem, ferramentas e conceitos.)*

---

### Dicas

- Se estiver passando do tempo, encurte o slide 2 (pule o exemplo do link) e o 5 (fale só "três fases, a primeira já pronta").
- No slide 3, aponte para o passo 3 do diagrama quando disser "é exatamente aí".
- Os exemplos de email e de domínio são **fictícios** (vêm do `datasets/emails.jsonl`). Se quiser trazer números de golpes no Brasil, use uma fonte citável (ex.: Febraban, Anti-Phishing Working Group) e coloque a referência no slide.

# Datasets

Conjunto fixo e rotulado para testar as heurísticas e modelos em todas as fases (issue #8).
Formato JSONL, uma linha por item: `input`, `label` (`phishing` | `legit`), `source`, `collected_at`.

| Arquivo | Itens | Label | Origem |
|---|---|---|---|
| `phishing_openphish.jsonl` | 300 | phishing | Feed comunitário do OpenPhish |
| `legit_tranco.jsonl` | 300 | legit | Top 300 da lista Tranco `46YLX` |
| `legit_br.jsonl` | 66 | legit | Seleção manual: bancos, lojas, governo, telecom e mídia do Brasil |
| `emails.jsonl` | 20 | 10 phishing / 10 legit | Escritos à mão, fictícios |

Totais: 300 URLs de phishing e 366 legítimas (mínimo pedido: 200 de cada).

## Fontes e termos de uso

- **OpenPhish community feed** (<https://openphish.com/feed.txt>), coletado em **2026-11-24**.
  Os [termos](https://openphish.com/terms.html) permitem uso em pesquisa acadêmica, independente ou pessoal, e proíbem uso comercial.
  Eles não tratam de redistribuição. **Antes de tornar este repositório público, remova `phishing_openphish.jsonl`** (ou troque por uma fonte de licença aberta) e deixe só o script, que baixa o feed de novo.
  Phishing morre rápido: muitas dessas URLs já estarão fora do ar, e o que vale é a data de coleta.
- **Tranco** (<https://tranco-list.eu>), lista `46YLX` (gerada em 2026-11-21), coletada em **2026-11-24**.
  Ranking gratuito para uso em pesquisa, com a lista fixada por ID para ser reproduzível. Cite: Le Pochat et al., *Tranco: A Research-Oriented Top Sites Ranking Hardened Against Manipulation*, NDSS 2019.
- **`legit_br.jsonl`**: URLs públicas de sites conhecidos, escolhidas por mim. Sem terceiros envolvidos.
- **`emails.jsonl`**: textos sintéticos escritos para este projeto, sem dados pessoais reais. Os domínios dos emails de phishing são inventados.

## Cuidados

- As URLs de phishing são **reais e podem estar ativas**. Não abra no navegador; o dataset é só para análise de texto.
- O Tranco traz só domínios, então as URLs legítimas dele são `https://dominio/`. As de `legit_br.jsonl` incluem alguns caminhos. Phishing real costuma ter caminhos longos, e isso é um viés a considerar ao avaliar heurísticas baseadas em tamanho.
- O Tranco inclui domínios de infraestrutura (CDNs, DNS) que um usuário nunca digitaria.

## Reproduzir / atualizar

```bash
python3 datasets/build_dataset.py            # refaz phishing_openphish.jsonl e legit_tranco.jsonl
```

Só usa a biblioteca padrão. `legit_br.jsonl` e `emails.jsonl` são editados à mão. Baixar feeds automaticamente no app fica para a Fase 2.

#!/usr/bin/env python3
"""Monta os datasets de URLs de phishing e URLs legítimas.

Uso:  python3 datasets/build_dataset.py [--tranco-list 46YLX] [--tranco-n 300]

Só usa a biblioteca padrão. Gera, ao lado deste script:
  phishing_openphish.jsonl  feed comunitário do OpenPhish (todas as URLs do momento)
  legit_tranco.jsonl        topo da lista Tranco (lista fixa, para ser reproduzível)

legit_br.jsonl e emails.jsonl são escritos à mão e não são tocados aqui.
Cada linha: {"input", "label", "source", "collected_at"}.
"""
import argparse
import csv
import datetime
import io
import json
import urllib.request
import zipfile
from pathlib import Path

HERE = Path(__file__).parent
OPENPHISH_FEED = "https://openphish.com/feed.txt"
TRANCO_DOWNLOAD = "https://tranco-list.eu/download/{list_id}/1000000"


def fetch(url: str) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": "phishing-detector-dataset/0.1"})
    with urllib.request.urlopen(req, timeout=60) as r:
        return r.read()


def write_jsonl(path: Path, rows: list[dict]) -> None:
    with path.open("w", encoding="utf-8") as f:
        for row in rows:
            f.write(json.dumps(row, ensure_ascii=False) + "\n")
    print(f"{path.name}: {len(rows)} linhas")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--tranco-list", default="46YLX", help="ID da lista Tranco (fixa a versão)")
    ap.add_argument("--tranco-n", type=int, default=300)
    args = ap.parse_args()
    today = datetime.date.today().isoformat()

    urls = [u.strip() for u in fetch(OPENPHISH_FEED).decode().splitlines() if u.strip()]
    write_jsonl(
        HERE / "phishing_openphish.jsonl",
        [{"input": u, "label": "phishing", "source": "openphish-community", "collected_at": today}
         for u in dict.fromkeys(urls)],
    )

    raw = fetch(TRANCO_DOWNLOAD.format(list_id=args.tranco_list))
    if raw[:2] == b"PK":  # às vezes vem zipado
        z = zipfile.ZipFile(io.BytesIO(raw))
        raw = z.read(z.namelist()[0])
    rows = []
    for rank, domain in csv.reader(io.StringIO(raw.decode())):
        if int(rank) > args.tranco_n:
            break
        rows.append({"input": f"https://{domain}/", "label": "legit",
                     "source": f"tranco-{args.tranco_list}", "collected_at": today})
    write_jsonl(HERE / "legit_tranco.jsonl", rows)


if __name__ == "__main__":
    main()

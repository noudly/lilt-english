#!/usr/bin/env python3
"""Turn local frequency tables into a sorted word list and sparse transition matrix."""
import math
import struct
import sys
from collections import defaultdict
from pathlib import Path

root = Path(__file__).resolve().parents[1] / "Resources"
out = Path(sys.argv[1])
out.mkdir(parents=True, exist_ok=True)
words = {}
for line in (root / "unigrams.txt").read_text().splitlines():
    term, n = line.split()
    words[term] = max(words.get(term, 0), int(n))
# Add modern technical vocabulary and raise common conversational completions.
for line in (root / "additional.txt").read_text().splitlines():
    if not line.strip() or line.startswith("#"): continue
    n, *terms = line.lower().split()
    for term in terms: words[term] = max(words.get(term, 0), int(n))
vocab = sorted(words)
idx = {w: i for i, w in enumerate(vocab)}
links = defaultdict(dict)
for line in (root / "bigrams.txt").read_text().splitlines():
    a, b, n = line.split()
    if a in idx and b in idx:
        links[a][b] = max(links[a].get(b, 0), int(n))

def score(n):
    return round(math.log(n+1) * 1000)

starts, to, weights = [0], [], []
for w in vocab:
    for target, n in sorted(links[w].items(), key=lambda item: (-item[1],item[0])):
        to.append(idx[target])
        weights.append(score(n))
    starts.append(len(to))
assert len(vocab) > 80000 and len(to) > 160000
(out / "vocabulary.txt").write_text("\n".join(vocab)+"\n")
with (out / "English.bin").open("wb") as f:
    f.write(b"LILT0001")
    for chunk in [[len(vocab),len(to)], [score(words[w]) for w in vocab], starts, to, weights]:
        f.write(struct.pack("<%dI" % len(chunk), *chunk))
print(f"English · {len(vocab):,} words · {len(to):,} word pairs")

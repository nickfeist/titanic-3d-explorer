"""Weighted token use of each agent, from Claude Code transcripts.

  python3 token_use.py <folder or .jsonl> [more ...]

Weighted = input + 0.1 cache reads + 1.25 cache writes + 5 output, roughly their relative price.
It is good for comparing agents, not for predicting a plan's limit.
"""
import json
import sys
from pathlib import Path

rows = []
for arg in sys.argv[1:]:
    path = Path(arg).expanduser()
    for file in [path] if path.is_file() else sorted(path.rglob("*.jsonl")):
        steps, first = {}, ""
        for line in file.open(errors="ignore"):
            try:
                entry = json.loads(line)
            except ValueError:
                continue
            message = entry.get("message")
            if not isinstance(message, dict):
                continue
            if not first and entry.get("type") == "user":
                content = message.get("content")
                first = content if isinstance(content, str) else json.dumps(content)
            if message.get("usage"):
                steps[message.get("id")] = (message["usage"], message.get("model", "?"))
        if not steps:
            continue
        use = [u for u, _ in steps.values()]
        total = lambda key: sum(u.get(key) or 0 for u in use)
        read, write = "cache_read_input_tokens", "cache_creation_input_tokens"
        cost = total("input_tokens") + 0.1 * total(read) + 1.25 * total(write) + 5 * total("output_tokens")
        peak = max((u.get(read) or 0) + (u.get(write) or 0) + (u.get("input_tokens") or 0) for u in use)
        rows.append((cost, len(use), peak, list(steps.values())[-1][1], " ".join(first.split())[:70]))
for cost, steps, peak, model, first in sorted(rows, reverse=True):
    print(f"{cost / 1e6:6.2f}M  {steps:4d} steps  peak {peak // 1000:4d}k  {model:22s} {first}")
print(f"{sum(r[0] for r in rows) / 1e6:6.2f}M  total of {len(rows)}")

#!/usr/bin/env python3
"""Prefill (prompt processing) speed of the local Qwen4 server.

    ~/.qwen4-ane/engine/current/python/bin/python3 bench/prefill.py            # 2K, 8K, 32K
    python3 bench/prefill.py --tokens 8000 32000 --runs 2 --url http://127.0.0.1:8088

Each prompt starts with a random tag, so no run reuses another's cache; the
server's own timings (prompt_per_second) are reported. Standard library only.
"""

import argparse
import json
import random
import time
import urllib.request
import uuid

WORDS = (
    "apple engine kernel memory token matrix vector render layer stream cache "
    "metal silicon neural prefill decode window context sample buffer thread "
    "river mountain garden window letter number signal pattern system model"
).split()


def text_of(tokens, seed):
    # About 1.07 tokens a word for this vocabulary with Qwen4's tokenizer.
    generator = random.Random(seed)
    return " ".join(generator.choice(WORDS) for _ in range(int(tokens / 1.07)))


def run(url, model, tokens, seed):
    prompt = f"[{uuid.uuid4().hex}]\n{text_of(tokens, seed)}\n\nSummarize the text above in one sentence."
    body = {
        "model": model,
        "messages": [{"role": "user", "content": prompt}],
        "max_tokens": 8,
        "chat_template_kwargs": {"reasoning_effort": "low"},
    }
    request = urllib.request.Request(
        f"{url}/v1/chat/completions", json.dumps(body).encode(), {"Content-Type": "application/json"}
    )
    started = time.time()
    with urllib.request.urlopen(request, timeout=3600) as response:
        answer = json.load(response)
    timings = answer.get("timings") or {}
    return {
        "prompt_tokens": answer["usage"]["prompt_tokens"],
        "prompt_ms": round(timings.get("prompt_ms", 0)),
        "prefill_tok_s": round(timings.get("prompt_per_second", 0), 1),
        "wall_s": round(time.time() - started, 2),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--url", default="http://127.0.0.1:8088")
    parser.add_argument("--model", default="qwen4")
    parser.add_argument("--tokens", type=int, nargs="+", default=[2000, 8000, 32000])
    parser.add_argument("--runs", type=int, default=2)
    args = parser.parse_args()
    run(args.url, args.model, 1000, 0)  # warm-up
    for tokens in args.tokens:
        for index in range(args.runs):
            print(json.dumps({"target": tokens, "run": index + 1, **run(args.url, args.model, tokens, index)}),
                  flush=True)


if __name__ == "__main__":
    main()

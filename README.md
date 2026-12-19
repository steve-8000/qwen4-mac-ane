# Qwen4 on Mac, with the Neural Engine

[한국어 안내서](README.ko.md) · [Agent install guide](AGENTS.md) · [Benchmarks](docs/BENCHMARKS.md) · [How it works](docs/HOW-IT-WORKS.md)

One command installs **Qwen4-35B-A3B** (uncensored, 4-bit) as a local, OpenAI-compatible server on an Apple
silicon Mac. It runs on [Splash](https://github.com/incoai/splash) with a patch that puts part of every
prompt's processing on the **Apple Neural Engine**, next to the GPU: prompts are read about **18% faster** than
on the GPU alone.

```sh
curl -fsSL https://raw.githubusercontent.com/steve-8000/qwen4-mac-ane/main/install.sh | bash
```

## Results

Apple M4 Max, 64 GB. Prefill speed, the same engine with and without the Neural Engine:

| Prompt | GPU only | GPU + Neural Engine |
|---|---:|---:|
| 8K (7.4K tokens) | 1,859 tok/s | 2,209 tok/s |
| 32K (28.6K tokens) | 1,780 tok/s | 2,092 tok/s |

Decode runs at 130–150 tok/s, and a repeated 16K prompt is served from cache in 68 ms. Quality holds:
a fact hidden at 6K, 30K and 90K tokens is found, and greedy answers differ from the GPU-only engine no more than
the GPU-only engine differs from itself. Details and method: [docs/BENCHMARKS.md](docs/BENCHMARKS.md).

## Requirements

| | |
|---|---|
| Mac | Apple silicon (M1 or later). Tested on M4 Max only. |
| Memory | 48 GB or more; 64 GB tested. The model takes about 24 GB. |
| macOS | 26.4 or newer |
| Disk | About 45 GB free (36 GB of model files, downloaded once) |
| Other | Internet access. No Xcode, Homebrew, Python or sudo needed. |

## Install

Run the command above in Terminal. It:

1. checks the Mac (chip, macOS, memory, disk),
2. downloads the Splash engine build of this repo's release (147 MB, checksum verified) to `~/.qwen4-ane`,
3. downloads the model, tokenizer, draft and LoRA from Hugging Face at pinned revisions into
   `~/.cache/huggingface` (resumable: run the command again if it stops),
4. registers a launchd service that starts at login and restarts on failure,
5. starts the server and checks a reply.

The download takes most of the time (36 GB). The first start takes about a minute.

Already have the model files? `QWEN4_WEIGHTS_DIR=/path/to/Qwen4-35B-A3B-Uncensored-oQ4e-mtp` skips that download.

### Install with an AI agent

Give your coding agent (Claude Code, Codex, Cursor, omp and the like) this prompt:

> Install Qwen4 with the Neural Engine on this Mac by following
> https://github.com/steve-8000/qwen4-mac-ane/blob/main/AGENTS.md and report the result.

[AGENTS.md](AGENTS.md) gives the agent the checks, the command, how to verify it, and what to do when a step fails.

## Use it

Base URL `http://127.0.0.1:8088/v1`, model `qwen4`, no API key.

```sh
curl http://127.0.0.1:8088/v1/chat/completions -H 'Content-Type: application/json' \
  -d '{"model":"qwen4","messages":[{"role":"user","content":"Hello!"}]}'
```

```python
from openai import OpenAI

client = OpenAI(base_url="http://127.0.0.1:8088/v1", api_key="none")
reply = client.chat.completions.create(model="qwen4", messages=[{"role": "user", "content": "Hello!"}])
print(reply.choices[0].message.content)
```

Any OpenAI-compatible client works the same way: set the base URL and the model name. Tool calls work, and
reasoning effort is low unless a request asks for more.

## Control

```sh
qwen4-ane status     # running?, and whether the Neural Engine split is on
qwen4-ane test       # one short reply
qwen4-ane stop       # free the memory
qwen4-ane start
qwen4-ane restart    # after editing the settings
qwen4-ane logs
qwen4-ane config     # where the settings are
```

`qwen4-ane` is installed in `~/.local/bin`; add it to your `PATH` if your shell does not find it.

## Settings

`~/.qwen4-ane/config.env`, then `qwen4-ane restart`. The same names, set in the environment, apply when you
run the installer.

| Setting | Default | |
|---|---|---|
| `QWEN4_PORT` | `8088` | Port on 127.0.0.1 |
| `QWEN4_MAX_MEMORY` | 34G on 64 GB, 48G on 96 GB+, 28G on 48 GB | Splash `--max-memory` |
| `QWEN4_CONTEXT` | `500000` on 64 GB+, automatic below | Splash `--max-context` |
| `QWEN4_ANE_SHARE` | `0.56` | Neural Engine share of the projection inputs; `0` = GPU only |
| `QWEN4_LORA` | `on` | Multilingual-fix LoRA |
| `QWEN4_EXTRA_ARGS` | empty | More `splash serve` flags, e.g. `--allowed-host host.docker.internal` |

## Uninstall

```sh
curl -fsSL https://raw.githubusercontent.com/steve-8000/qwen4-mac-ane/main/uninstall.sh | bash
```

It removes the service, `~/.qwen4-ane` and `qwen4-ane`. The downloaded models stay in the Hugging Face cache;
add `-s -- --purge-models` after `bash` to delete them too.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `port 8088 is in use` | Run the installer with `QWEN4_PORT=8090` (or another free port). |
| `48 GB of memory or more is needed` | The model needs more memory than this Mac has. `QWEN4_FORCE=1` tries anyway with a small context. |
| `a download failed` | Run the installer again; it resumes. |
| The server exits at start with `not enough free memory` | Quit large apps, or lower `QWEN4_MAX_MEMORY`, then `qwen4-ane start`. |
| `status` says `projections alone: ...` | The Neural Engine is not in use for the reason shown; the server still works on the GPU. |
| `qwen4-ane: command not found` | Run `~/.local/bin/qwen4-ane`, or add `~/.local/bin` to `PATH`. |

## What it installs

| Path | |
|---|---|
| `~/.qwen4-ane/engine/` | The Splash runtime with its own Python |
| `~/.qwen4-ane/model/` | Links to the model files in the Hugging Face cache |
| `~/.qwen4-ane/config.env`, `bin/serve`, `logs/server.log` | Settings, the start script, the log |
| `~/.local/bin/qwen4-ane` | The control command |
| `~/Library/LaunchAgents/io.github.steve-8000.qwen4-ane.plist` | The service |

## About the model

[`dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp`](https://huggingface.co/dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp)
is a 4-bit build of a refusal-removed Qwen4-35B-A3B. **It answers requests the original model declines. You are
responsible for how you use it**, for following the law and the [Qwen license](https://huggingface.co/Qwen/Qwen4-35B-A3B/blob/main/LICENSE),
and for your own safeguards before anyone else uses it.

Also downloaded: the tokenizer of [`Qwen/Qwen4-35B-A3B`](https://huggingface.co/Qwen/Qwen4-35B-A3B),
the speculative-decoding draft [`incoai/Qwen4-35B-A3B-DFlash2`](https://huggingface.co/incoai/Qwen4-35B-A3B-DFlash2)
and the LoRA [`LPFchan/Qwen4-35B-A3B-Multilingual-Fix-LoRA`](https://huggingface.co/LPFchan/Qwen4-35B-A3B-Multilingual-Fix-LoRA).
All are Apache-2.0.

## Credits and license

The engine is [Splash](https://github.com/incoai/splash) by incoai (Apache-2.0), modified in
[`steve-8000/splash@qwen4-ane`](https://github.com/steve-8000/splash/tree/qwen4-ane). This repository's
scripts and documents are Apache-2.0; see [NOTICE](NOTICE). Not affiliated with incoai, Qwen or Apple.

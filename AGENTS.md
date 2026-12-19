# Agent install guide

Instructions for an AI coding agent asked to install this project on the user's Mac. Follow the steps in
order, run every command yourself, and report what you observed. Human-readable docs: [README.md](README.md) (Korean), [README.en.md](README.en.md) (English).

## Goal

A launchd service answers OpenAI chat completions at `http://127.0.0.1:<port>/v1` with model `qwen4`,
and its log says the Neural Engine projection split is set up. Done means all of these hold:

- `~/.local/bin/qwen4-ane status` prints `running: http://127.0.0.1:<port>/v1  model=qwen4`
- `~/.local/bin/qwen4-ane test` prints a non-empty `reply:` line
- `~/.local/bin/qwen4-ane status` shows `Neural Engine projection split of the prefill mixers: ...`
  (or `projections alone: <reason>`, which you report: the server then works on the GPU alone)

## Rules

- Never use `sudo`. Everything installs in the user's home folder.
- Do not stop, remove or reconfigure other services or models on the Mac. If port 8088 is taken, pick
  another port (step 3); do not free 8088.
- The install downloads about 36 GB. If the user is on a metered or slow connection, ask before step 3.
- Ask before deleting anything you did not create, including Hugging Face caches.
- Do not invent fixes for errors not listed below: report the error and the last 30 lines of the log.

## 1. Check the Mac

```sh
uname -m                               # must print arm64
sw_vers -productVersion                # must be 26.4 or newer
echo $(( $(sysctl -n hw.memsize) / 1073741824 )) GB  # 48 or more (64 tested)
df -h ~ | tail -1                      # 45 GB free, unless the model is already downloaded
lsof -nP -iTCP:8088 -sTCP:LISTEN       # empty output: port 8088 is free
```

Stop and tell the user if the chip is not arm64 or macOS is older than 26.4: it cannot run. Below 48 GB,
explain that the model needs about 24 GB for itself and ask whether to try anyway (`QWEN4_FORCE=1`).

## 2. Look for an existing install or model

```sh
ls ~/.local/bin/qwen4-ane ~/.qwen4-ane/config.env 2>/dev/null   # an earlier install: step 3 upgrades it
find ~ -maxdepth 4 -type d -name 'Qwen4-35B-A3B-Uncensored-oQ4e-mtp' 2>/dev/null
```

If the user already has a full copy of `dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp` (7 files
`model-0000N-of-00007.safetensors` plus `config.json`), pass its folder as `QWEN4_WEIGHTS_DIR` in step 3 to skip
the 36 GB download. A copy in the Hugging Face cache is found by itself.

## 3. Run the installer

```sh
curl -fsSL https://raw.githubusercontent.com/steve-8000/qwen4-mac-ane/main/install.sh | bash
```

Optional variables go before `bash`, for example `| QWEN4_PORT=8090 bash`:

| Variable | Use it when |
|---|---|
| `QWEN4_PORT=8090` | port 8088 is taken |
| `QWEN4_WEIGHTS_DIR=/path` | the model files are already on disk |
| `QWEN4_FORCE=1` | the user agreed to try below 48 GB |
| `QWEN4_ANE_SHARE=0` | the user wants the GPU alone |
| `QWEN4_NO_START=1` | install only; start later with `qwen4-ane start` |

It is non-interactive and runs from minutes to over an hour, mostly the download. Run it with a long timeout or in
the background and watch its output; progress bars come from Hugging Face. It is safe to run again: downloads
resume and an earlier install is upgraded in place.

It ends with `==> Done`. Each failure prints `error: <reason>` and exits non-zero.

## 4. Verify

```sh
~/.local/bin/qwen4-ane status
~/.local/bin/qwen4-ane test
curl -s http://127.0.0.1:8088/v1/models
```

Use the port you installed with. Optional, about two minutes: measure prefill speed with the engine's own Python.

```sh
curl -fsSLo /tmp/prefill.py https://raw.githubusercontent.com/steve-8000/qwen4-mac-ane/main/bench/prefill.py
~/.qwen4-ane/engine/current/python/bin/python3 /tmp/prefill.py --tokens 8000 --runs 2
```

On an M4 Max, `prefill_tok_s` is about 2,200 at 8K; other chips differ. Delete `/tmp/prefill.py` afterwards.

## 5. If a step fails

| Message | What to do |
|---|---|
| `macOS 26.4 or newer is required` | Stop; tell the user a macOS update is needed. |
| `an Apple silicon Mac ... is required` | Stop; this Mac cannot run it. |
| `48 GB of memory or more is needed` | Ask the user; retry with `QWEN4_FORCE=1` only if they agree. |
| `45 GB of free disk is needed` | Tell the user how much is free; retry once they free space. |
| `port N is in use` | Retry with a free `QWEN4_PORT`. |
| `a download failed` | Retry the same command once; report if it fails again. |
| `engine checksum mismatch` | Do not work around it; report it. |
| `The server exited` with `not enough free memory` | Ask the user to quit large apps, or lower `QWEN4_MAX_MEMORY` in `~/.qwen4-ane/config.env`, then `qwen4-ane start`. |
| `Not ready after 15 minutes` | Report `tail -n 30 ~/.qwen4-ane/logs/server.log`. |

## 6. Report to the user

Tell them, in their language:

- the URL and model name (`http://127.0.0.1:<port>/v1`, `qwen4`, no API key),
- whether the Neural Engine split is on (the `status` line), and the benchmark result if you ran it,
- the commands `qwen4-ane status|stop|start|restart|logs|test`,
- that the model is refusal-removed and they are responsible for its use,
- how to remove it: `curl -fsSL https://raw.githubusercontent.com/steve-8000/qwen4-mac-ane/main/uninstall.sh | bash`.

## Uninstall (only when asked)

```sh
~/.local/bin/qwen4-ane uninstall                  # keeps the downloaded models
~/.local/bin/qwen4-ane uninstall --purge-models   # also deletes the ~37 GB of models
```

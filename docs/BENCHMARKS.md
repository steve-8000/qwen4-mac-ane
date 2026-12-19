# Benchmarks

Measured on 2026-12-19 on one machine. The numbers come from the server's own timings
(`timings.prompt_per_second`, `timings.predicted_per_second`) for OpenAI chat completion requests.

| | |
|---|---|
| Mac | Apple M4 Max, 40-core GPU, 64 GB, macOS 27.2 |
| Engine | Splash 1.8.2 fork, [`steve-8000/splash@80b23a63`](https://github.com/steve-8000/splash/commit/80b23a63858e642ea3e9dd9ab82abcd59b61c1d0) |
| Model | `dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp` (4-bit MLX), DFlash2 draft, multilingual-fix LoRA |
| Settings | `--max-memory 34G`, KV cache int8, reasoning effort low |

## Prefill speed: GPU alone vs GPU + Neural Engine

The same build ran each Neural Engine share, so only the split changes. Every prompt started with a
random tag, so no request reused the cache. 2K is a single request just after start; 8K and 32K
are the mean of two requests.

| Neural Engine share | 2K prompt (1.95K tokens) | 8K prompt (7.41K tokens) | 32K prompt (28.6K tokens) |
|---|---:|---:|---:|
| 0 (GPU only) | 1,524 tok/s | 1,859 tok/s | 1,780 tok/s |
| 0.45 | 1,662 tok/s | 2,123 tok/s | 2,009 tok/s |
| **0.56 (default)** | **1,785 tok/s** | **2,209 tok/s** | **2,092 tok/s** |
| 0.65 | 1,701 tok/s | 2,161 tok/s | 2,043 tok/s |

At the default share, prefill is **17.1% faster at 2K, 18.8% at 8K and 17.5% at 32K** than the GPU alone.
A 28.6K-token prompt takes 13.7 s instead of 16.0 s.

## The installed service

With the flags the installer writes on a 64 GB Mac (launchd, 500K context, SSD KV cache on):

| Request | Tokens | Time | Speed |
|---|---:|---:|---:|
| 8K prompt, cold | 7,408 | 3.35 s | 2,213 tok/s prefill |
| 32K prompt, cold | 28,567 | 13.6 s | 2,096 tok/s prefill |
| 16K system prompt, first turn | 16,301 | 7.8 s | 2,087 tok/s prefill |
| Same system prompt, next turn | 16,298 (16,256 from cache) | 68 ms | prefill of the 42 new tokens |
| Decode, same two turns | | | 133 and 151 tok/s |

On the test server (128K context, no SSD cache), two 14.5K-token prompts sent at the same time prefilled at
2,101 and 2,078 tok/s each.

## A fresh one-click install

`install.sh` from this repository, with the model files already on disk (`QWEN4_WEIGHTS_DIR`), finished in 57 s:
engine download, setup, first start and a checked reply (decode 133 tok/s). Then `bench/prefill.py`, two runs each:

| Prompt | Tokens | Prefill |
|---|---:|---:|
| 2K | 1,653 / 1,650 | 1,997 / 1,648 tok/s |
| 8K | 6,405 / 6,400 | 2,124 / 2,217 tok/s |
| 32K | 25,421 / 25,475 | 2,073 / 2,065 tok/s |

Short prompts vary more from run to run. (The script then sized prompts a little short of their targets; it now
aims at the target token count.)

## Does the split change the answers?

| Check | Result |
|---|---|
| A code hidden in the middle of a 6K, 30K and 90K-token document | Found every time, on the test server and on the service |
| The same at 20K, with two 16K prompts running beside it | Found |
| Tool call (`get_weather`) | Parsed: `{"city":"Seoul"}` |
| Greedy three-sentence summaries of 4 documents, split vs GPU only | First difference after 49 to 152 characters, then the same meaning |
| The same summary twice on the GPU alone | First difference after 152 characters |

The engine picks speculative-decoding widths from measured costs, so greedy output already differs from run
to run on the GPU alone; the split's differences are of the same size. The Neural Engine half is int8 with
Hadamard-rotated inputs and weights; any non-finite value it returns makes the engine redo that prefill on the
GPU and stop using the Neural Engine until restart.

## Where prefill time goes (GPU alone)

Splash's `decode-profile` over an 8,192-token prefill: 4,295.8 ms, about 1,907 tok/s.

| GPU pipeline | Share of the time |
|---|---:|
| `gguf_prefill_af8g64_a`: mixer input and output projections (8-bit) | 36.1% |
| `moe_expert_gguf_m32_gate_up`: routed experts, gate and up | 21.0% |
| `moe_expert_gguf_m32_down`: routed experts, down | 10.5% |
| `attention_q8_sparse`: full attention | 9.8% |
| `af8g64_a_n32`: hyper-connection down | 6.1% |
| `gguf_prefill_u`: hyper-connection up | 5.0% |
| `prefill_gdn_scan`: Gated DeltaNet scan | 4.1% |

The mixer projections are dense matrix products of fixed shape, the work the Neural Engine does well;
the routed experts change per token and stay on the GPU.

## Neural Engine matrix speed

int8 × int8 matrix products as one Neural Engine program each, 1,024 rows (tokens) unless stated:

| Inputs × outputs | Rows | Time | Throughput |
|---|---:|---:|---:|
| 1,024 × 12,544 | 1,024 | 1.78 ms | 14.8 TOPS |
| 1,024 × 12,544 | 2,048 | 2.89 ms | 18.2 TOPS |
| 2,048 × 12,544 | 1,024 | 2.79 ms | 18.9 TOPS |
| 1,024 × 9,216 | 1,024 | 1.09 ms | 17.7 TOPS |
| 4,096 × 2,048 | 1,024 | 1.03 ms | 16.7 TOPS |

With the GPU near its own limit on these shapes, splitting the inputs about evenly lets both finish
together; 0.56 measured best.

## Cost

- 867 MiB of resident int8 weights for the Neural Engine, held inside `--max-memory` (it comes out of the KV budget).
- Setup at start: 0.1–0.2 s once macOS has compiled the Neural Engine programs (2.3 s the first time).
- Decode is unchanged: steps under 512 tokens run on the GPU alone.

## Reproduce

```sh
~/.qwen4-ane/engine/current/python/bin/python3 bench/prefill.py --tokens 2000 8000 32000 --runs 2
```

Compare with the GPU alone by setting `QWEN4_ANE_SHARE=0` in `~/.qwen4-ane/config.env`, then `qwen4-ane restart`.
`bench/prefill.py` generates its own text; the table above used Splash's documentation as the prompt text, so
expect numbers close to it, not identical.

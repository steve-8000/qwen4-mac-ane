# How the Neural Engine split works

[Splash](https://github.com/incoai/splash) already runs the dense FFN of some models partly on the Apple
Neural Engine (ANE). Qwen4-35B-A3B has no dense FFN: its FFN is 256 routed experts, a poor fit for the ANE. Its
largest dense work is the attention and Gated DeltaNet "mixer" projections, 36% of prefill time on the GPU
([profile](BENCHMARKS.md#where-prefill-time-goes-gpu-alone)). The fork splits those.

```mermaid
flowchart LR
  X[prefill rows<br/>bf16] --> R[GPU: rotate + int8 pack<br/>ANE inputs]
  X --> C[GPU: copy leading inputs]
  R -->|signal| A[ANE: int8 W x int8 X<br/>trailing 56% of inputs]
  C --> G[GPU: same projection<br/>leading 44% of inputs]
  A -->|wait| J[GPU: join<br/>out = GPU part + ANE part x token scale]
  G --> J
```

## Per projection

Each of the 80 projections (input and output of 30 Gated DeltaNet and 10 attention layers) is split by input
channel, in whole blocks of 128:

- **GPU part.** The leading inputs go through Splash's existing 8-bit prefill kernel, over a view of the
  weight planes that reads only their leading inputs, into the output from zeros.
- **ANE part.** The trailing inputs are rotated by a 128-point Hadamard transform with random signs and
  quantized per token to int8 on the GPU. The ANE multiplies them by int8 weights, rotated the same way and
  quantized per row once at start (867 MiB, kept resident).
- **Join.** The GPU waits for the ANE through a shared event and adds the ANE's part, times each token's scale,
  in fp32.

The two parts run at the same time inside one Metal command. The output keeps its natural order, so nothing
downstream changes. Packed projections (the GDN input projection holds qkv, z and b/a side by side) are staged
tensor by tensor at their own output columns.

## When it runs

- Prefill chunks of 512 to 2,048 rows. Each projection shape has one ANE program with a function for 512,
  1,024, 1,536 and 2,048 rows. Decode steps and short prompts stay on the GPU.
- Not with `--disable-ane`, `SPLASH_ANE_PROJECTION_SHARE=0`, a projection that carries a LoRA update (the
  bundled LoRA touches `lm_head` only), or a model whose dense FFN Splash already splits.
- The memory plan counts the split's bytes under "Neural Engine split" before it sizes the KV cache.

## Failure handling

If the ANE fails, times out, or returns a value that is not finite, the engine reruns that prefill command
on the GPU alone, logs `Neural Engine projection split stopped`, and keeps the GPU alone until restart. If the
ANE programs cannot be set up at start, it logs why and runs on the GPU.

## Source

The change is commit [`80b23a63`](https://github.com/steve-8000/splash/commit/80b23a63858e642ea3e9dd9ab82abcd59b61c1d0)
on branch [`qwen4-ane`](https://github.com/steve-8000/splash/tree/qwen4-ane) of the Splash fork:

| File | What |
|---|---|
| `runtime/ops/AneProjections.{hpp,cpp}` | The split: shapes, ANE programs, weight staging, encode, commit, finish |
| `runtime/metal/kernels/prefill/ane_ffn.metal` | Weight rotation and quantization kernels, the join |
| `runtime/ops/Linear.cpp`, `Weights.hpp` | Leading-input views of packed projections |
| `runtime/model/QwenTarget.cpp` | Mixer projections go through the split when it takes them |
| `runtime/model/Runtime.cpp` | Per-command begin, commit and finish; the GPU rerun on failure |
| `runtime/engine/RuntimeResources.mm`, `Bootstrap.mm` | The share, the memory plan, setup before warmup |

Build it like Splash (`make all`, Xcode with the Metal toolchain); `dev/tools/package.py` makes the runtime
archive the installer downloads.

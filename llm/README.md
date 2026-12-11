# Local models (`llm`)

This folder is `~/dotfiles/llm`. `/mnt/NVME/models/llm` and `/mnt/NVME/models/README.md` link here, and
`/usr/local/bin/llm` links to `/mnt/NVME/models/llm`. Models are served by `llm` through the systemd user unit
`~/.config/systemd/user/llm.service`, on the RX 5700 XT 8 GB. One model at a time, API at
`http://127.0.0.1:11434/v1`. That includes `/v1/responses` (Open Responses), `/v1/chat/completions` and `/v1/models`.

Each model picks its engine with `ENGINE=` in its `model.conf`:

- **`llama.cpp`** (the default): Vulkan, AUR `llama.cpp-vulkan-bin`.
- **`strata`**: [Strata](https://github.com/Niko1221/Strata), HIP on ROCm 7.14. `STRATA_ENGINE=` picks its engine:
  `inkling` (default, Inkling 2 Mini SQ-10) or `q4-lite` (Qwen4-35B-A3B Compact, official and abliterated).
  See [Strata](#strata) below.

```
llm list [--gadget] | serve <model> [network] [--vision] [--max-ctx] [engine flags] | stop | status | logs [-f]
```

## Adding a model

Weights and configs are kept apart:

- **Weights:** `/mnt/NVME/models/<org>/<name>/`, on the data disk, not in git.
- **Config:** `~/dotfiles/llm/models/<org>/<name>/model.conf`, tracked in git.

`llm list` lists every config with its size, engine and context, and shows `missing` when the weights aren't on
disk. A `model.conf` is sourced by bash:

```bash
DESC="one line shown by llm list"    # the gadget shows the part before the first comma
ENGINE=llama.cpp            # or strata (default: llama.cpp)
STRATA_ENGINE=inkling       # strata only: inkling (default) or q4-lite
WEIGHTS=file.gguf           # in /mnt/NVME/models/<org>/<name>/ (older configs say GGUF=, still accepted)
MMPROJ=mmproj-F16.gguf      # optional, llama.cpp only, loaded with --vision
PLE=Qwen4-35B-A3B-PLE-Q4.gguf   # q4-lite only: the PLE lookup table beside the weights
CTX=32768                   # default context size
MAXCTX=131072               # largest context tested on this machine (llm serve ... --max-ctx)
MEMMAX=10G                  # optional RAM cap for llm.service, no swap (an overrun kills only the server)
ARGS=( -ngl 99 -ctk q8_0 -ctv q8_0 --temp 1.0 ... )   # extra engine flags
```

For llama.cpp, `llm` always adds these flags:

`--host 127.0.0.1 --port 11434 --no-webui -np 1 --jinja -fa on --fit off -t 6 --alias <org>/<name> -c <CTX>`

Flags given to `llm serve` come last, so they override the model's own.

Hugging Face files named `.gguf_file` (Unsloth's Mainline_Support folder) must be renamed to `.gguf`.

## Sidebar gadget

The Local Models gadget shows the models enabled in `gadget.conf` (here), in that file's order: one model id per line,
`#` hides one. `llm list --gadget` prints that list, and the gadget re-reads it every 5 minutes. Add a line there when
you add a model, or it won't appear in the gadget.

## Network mode

`llm serve <model> network` listens on 0.0.0.0. Reach it at `http://navi.local:11434/v1`; systemd-resolved announces
`navi.local` over mDNS, and the machine is at 192.168.1.82 on the LAN. No firewall is active. To require a key, put one or
more keys (one per line) in `~/.config/llm/api-key`. Network mode then passes `--api-key-file`, and clients send
`Authorization: Bearer <key>`.

## Strata

Strata runs MoE models from its own `.strata` packs, keeping the hot experts on the card and the rest in pinned RAM.

- **Inkling 2 Mini SQ-10** (`STRATA_ENGINE=inkling`): about 2.8 times faster than llama.cpp at reading prompts and a
  little faster at generating (measured 2026-12-04: code 12.8 tok/s, prose 10.1, a 4,240-token prompt in 63 s;
  llama.cpp with UD-Q3_K_XL: 8.7, 9.1, 177 s).
- **Qwen4-35B-A3B Compact** (`STRATA_ENGINE=q4-lite`, `qwen/qwen4-35b-a3b-compact` and `-abliterated`): code ~40 tok/s,
  prose ~46, a 3,349-token prompt in ~18 s (measured 2026-12-11). Compact is the 2.1-bit pack (89% top-1 agreement
  with the original); Strata doesn't list RDNA1 for Qwen4, but it builds and runs unpatched.

- **Engine:** `/mnt/NVME/models/engines/strata`, the Strata checkout with its `.venv` (ROCm 7.14 gfx101X-dgpu wheels
  and the server's Python packages), `build-hip/` (strata-inkling) and `build-q4-hip/` (strata-q4-lite, its own CMake
  project in `engine/src/q4lite`). `engines/strata/build.sh` (here) clones, installs, patches and builds both, pinned to
  v0.2.29; `env.sh` holds the ROCm environment. ROCm does not officially support gfx1010; the patch
  `gfx1010-fdot2.patch` replaces one instruction the card lacks in the Inkling engine.
- **Weights** (`thinkingmachines/inkling-2-mini-sq10/`): `Inkling-2-Mini-SQ-10.strata`, `dflash2.safetensors` (the
  DFlash 2 drafter) and `tokenizer/`. The pack has no `tokenizer.json`, so `tokenizer/` was exported from the
  UD-Q3_K_XL GGUF with `strata-inkling --export-tokenizer` and converted with `terminal/tools/inkling_tokenizer.py`.
- **Weights** (`qwen/qwen4-35b-a3b-compact/`): `Qwen4-35B-A3B-Compact.strata`, `Qwen4-35B-A3B-PLE-Q4.gguf` (an 11.5 GB
  n-gram lookup table every Qwen4 pack needs), `Qwen4-35B-A3B-MTP.strata` (draft layer, unused: ~8% slower here),
  `tokenizer-hf/` (the repo's) and `tokenizer/` (converted with `terminal/tools/strata_tokenizer.py`
  `extract_hf(..., pre="qwen35")`). `qwen4-35b-a3b-compact-abliterated/` holds SC117's abliterated pack and hard links
  to the rest. `/mnt/NVME/models/experiments/dl-qwen4.sh` fetches all of it, pinned and checked.
- **Server:** `llm` writes the run config to `~/.local/state/llm/strata.json` and starts Strata's API server
  (`terminal/serve/server.py`) on port 11434. It speaks `/v1/responses`, `/v1/chat/completions`, `/v1/messages` and
  `/v1/models`, and serves a chat page at `/` (it can't be turned off). The engine's log is
  `~/.local/state/llm/strata-engine.log`; `llm logs` shows the server's.
- **Flags:** for Inkling, `ARGS` and extra `llm serve` flags go into the run config for `strata-inkling`, e.g.
  `--draft off`, `--ctx 16384`, `--kv fp8`. For Qwen4 the server only passes flags from its own table, so `llm` hands
  them to the engine through the wrapper `engines/strata/strata-q4-lite` instead (e.g. `--max-ctx 65536`,
  `--ram-budget-mib 4096`). `--vision` isn't set up for either.
- **Memory:** Inkling takes about 6.5 GB of VRAM and up to 8.3 GB of RAM, so `MEMMAX=10G`. The K/V cache grows on demand
  and takes VRAM from the least-used experts, so long contexts get slower instead of failing. Qwen4's engine sizes its
  pinned RAM from physical memory, not `MemoryMax`, and would lock the 11.5 GB PLE table in RAM if it seemed to fit, so
  its `ARGS` set `--ram-budget-mib 5120 --ple-io direct`: ~5.1 GB of real RAM use, the table read from the NVMe.
- **Thinking:** Strata's default level is low for Inkling and high for Qwen4; send `reasoning.effort` per request.
- **Downloads:** Hugging Face's Xet downloader stalled at 0.4 MB/s here; `/mnt/NVME/models/experiments/pdl.sh` (8 ranged
  connections with resume and a SHA-256 check) got ~4.6 MB/s.

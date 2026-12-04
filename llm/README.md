# Local models (`llm`)

This folder is `~/dotfiles/llm`. `/mnt/NVME/models/llm` and `/mnt/NVME/models/README.md` link here, and
`/usr/local/bin/llm` links to `/mnt/NVME/models/llm`. Models are served by `llm` through the systemd user unit
`~/.config/systemd/user/llm.service`, on the RX 5700 XT 8 GB. One model at a time, API at
`http://127.0.0.1:11434/v1`. That includes `/v1/responses` (Open Responses), `/v1/chat/completions` and `/v1/models`.

Each model picks its engine with `ENGINE=` in its `model.conf`:

- **`llama.cpp`** (the default): Vulkan, AUR `llama.cpp-vulkan-bin`.
- **`strata`**: [Strata](https://github.com/Niko1221/Strata)'s Inkling engine, HIP on ROCm 7.14. Used for
  Inkling 2 Mini SQ-10. See [Strata](#strata) below.

```
llm list | serve <model> [network] [--vision] [--max-ctx] [engine flags] | stop | status | logs [-f]
```

## Adding a model

Weights and configs are kept apart:

- **Weights:** `/mnt/NVME/models/<org>/<name>/`, on the data disk, not in git.
- **Config:** `~/dotfiles/llm/models/<org>/<name>/model.conf`, tracked in git.

`llm list` lists every config with its size, engine and context, and shows `missing` when the weights aren't on
disk. The Local Models sidebar gadget reads the same list. A `model.conf` is sourced by bash:

```bash
DESC="one line shown by llm list"    # the gadget shows the part before the first comma
ENGINE=llama.cpp            # or strata (default: llama.cpp)
WEIGHTS=file.gguf           # in /mnt/NVME/models/<org>/<name>/ (older configs say GGUF=, still accepted)
MMPROJ=mmproj-F16.gguf      # optional, llama.cpp only, loaded with --vision
CTX=32768                   # default context size
MAXCTX=131072               # largest context tested on this machine (llm serve ... --max-ctx)
MEMMAX=10G                  # optional RAM cap for llm.service, no swap (an overrun kills only the server)
ARGS=( -ngl 99 -ctk q8_0 -ctv q8_0 --temp 1.0 ... )   # extra engine flags
```

For llama.cpp, `llm` always adds these flags:

`--host 127.0.0.1 --port 11434 --no-webui -np 1 --jinja -fa on --fit off -t 6 --alias <org>/<name> -c <CTX>`

Flags given to `llm serve` come last, so they override the model's own.

Hugging Face files named `.gguf_file` (Unsloth's Mainline_Support folder) must be renamed to `.gguf`.

## Network mode

`llm serve <model> network` listens on 0.0.0.0. Reach it at `http://navi.local:11434/v1`; systemd-resolved announces
`navi.local` over mDNS, and the machine is at 192.168.1.82 on the LAN. No firewall is active. To require a key, put one or
more keys (one per line) in `~/.config/llm/api-key`. Network mode then passes `--api-key-file`, and clients send
`Authorization: Bearer <key>`.

## Strata

Strata runs Inkling 2 Mini from its own `.strata` packs, about 2.8 times faster than llama.cpp at reading prompts and a
little faster at generating on this card (measured 2026-12-04: code 12.8 tok/s, prose 10.1, a 4,240-token prompt in 63 s;
llama.cpp with UD-Q3_K_XL: 8.7, 9.1, 177 s).

- **Engine:** `/mnt/NVME/models/engines/strata`, the Strata checkout with its `.venv` (ROCm 7.14 gfx101X-dgpu wheels
  and the server's Python packages) and `build-hip/`. `engines/strata/build.sh` (here) clones, installs, patches and builds
  it; `env.sh` holds the ROCm environment. ROCm does not officially support gfx1010; the patch `gfx1010-fdot2.patch`
  replaces one instruction the card lacks.
- **Weights** (`thinkingmachines/inkling-2-mini-sq10/`): `Inkling-2-Mini-SQ-10.strata`, `dflash2.safetensors` (the
  DFlash 2 drafter) and `tokenizer/`. The pack has no `tokenizer.json`, so `tokenizer/` was exported from the
  UD-Q3_K_XL GGUF with `strata-inkling --export-tokenizer` and converted with `terminal/tools/inkling_tokenizer.py`.
- **Server:** `llm` writes the run config to `~/.local/state/llm/strata.json` and starts Strata's API server
  (`terminal/serve/server.py`) on port 11434. It speaks `/v1/responses`, `/v1/chat/completions`, `/v1/messages` and
  `/v1/models`, and serves a chat page at `/` (it can't be turned off). The engine's log is
  `~/.local/state/llm/strata-engine.log`; `llm logs` shows the server's.
- **Flags:** `ARGS` and extra `llm serve` flags go to `strata-inkling`, e.g. `--draft off`, `--ctx 16384`, `--kv fp8`.
  `--vision` isn't set up (it needs Strata's Vision shard).
- **Memory:** about 6.5 GB of VRAM and up to 8.3 GB of RAM, so `MEMMAX=10G`. The K/V cache grows on demand and takes VRAM
  from the least-used experts, so long contexts get slower instead of failing.
- **Downloads:** Hugging Face's Xet downloader stalled at 0.4 MB/s here; `/mnt/NVME/models/experiments/pdl.sh` (8 ranged
  connections with resume and a SHA-256 check) got ~4.6 MB/s.

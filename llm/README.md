# Local models (`llm`)

This folder is `~/dotfiles/llm`. `/mnt/NVME/models/llm` and `/mnt/NVME/models/README.md` link here, and
`/usr/local/bin/llm` links to `/mnt/NVME/models/llm`. Models are served by `llm` through the systemd user unit
`~/.config/systemd/user/llm.service`. Engine: llama.cpp Vulkan (AUR `llama.cpp-vulkan-bin`) on the
RX 5700 XT 8 GB. One model at a time, API at `http://127.0.0.1:11434/v1`. That includes
`/v1/responses` (Open Responses), `/v1/chat/completions` and `/v1/models`.

```
llm list | serve <model> [network] [--vision] [--max-ctx] [llama-server flags] | stop | status | logs [-f]
```

## Adding a model

Weights and configs are kept apart:

- **Weights:** `/mnt/NVME/models/<org>/<name>/*.gguf`, on the data disk, not in git.
- **Config:** `~/dotfiles/llm/models/<org>/<name>/model.conf`, tracked in git.

`llm list` lists every config and shows `missing` when its GGUF isn't on disk. A `model.conf` is sourced by bash:

```bash
DESC="one line shown by llm list"
GGUF=file.gguf
MMPROJ=mmproj-F16.gguf      # optional, loaded with --vision
CTX=32768                   # default context size (-c)
MAXCTX=131072               # largest context tested on this machine (llm serve ... --max-ctx)
ARGS=( -ngl 99 -ctk q8_0 -ctv q8_0 --temp 1.0 ... )   # extra llama-server flags
```

`llm` always adds these flags:

`--host 127.0.0.1 --port 11434 --no-webui -np 1 --jinja -fa on --fit off -t 6 --alias <org>/<name>`

Flags given to `llm serve` come last, so they override the model's own.

Hugging Face files named `.gguf_file` (Unsloth's Mainline_Support folder) must be renamed to `.gguf`.

## Network mode

`llm serve <model> network` listens on 0.0.0.0. Reach it at `http://navi.local:11434/v1`; systemd-resolved announces
`navi.local` over mDNS, and the machine is at 192.168.1.82 on the LAN. No firewall is active. To require a key, put one or
more keys (one per line) in `~/.config/llm/api-key`. Network mode then passes `--api-key-file`, and clients send
`Authorization: Bearer <key>`.

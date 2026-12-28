# Docker llama.cpp (multi-model router)

Runs `llama-server` in a single GPU container built from a pinned `llama.cpp`
commit in **router mode**: one endpoint (`http://127.0.0.1:8080`) serves every
model cached in `~/.cache/llama.cpp`, routed by the `"model"` field in each API
request.

`LLAMA_CACHE=/llama-cache` tells `llama-server` to auto-discover models from
the read-only bind mount (`~/.cache/llama.cpp` -> `/llama-cache`). GGUF bytes
live once on disk. Global runtime defaults and optional per-model `ctx-size`
overrides live in `config/models.ini`.

## Current models

| Model ID | Context | Role |
|---|---|---|
| `AtomicChat/Muse-Glimmer-1.5-30B-Uncensored-GGUF:Q4_K_M` | `262144` | Deep planning & forensic triage. |
| `Muse-64k` | `65536` | Same Muse weights, lower context. |
| `unsloth/Qwen3-Coder-30B-A3B-Instruct-GGUF:Q4_K_M` | `32768` | Fast MoE coder & first-pass reviewer. |
| `unsloth/Qwen3-4B-Instruct-2507-GGUF:Q4_K_M` | `32768` | Lightweight subagent. |

All models inherit the global defaults in `config/models.ini` `[*]`:
`n-gpu-layers = 99`, `cache-type-k = q8_0`, `cache-type-v = q8_0`,
`parallel = 1`, `flash-attn = auto` (bare `-fa on` hangs on this build).

## OpenCode integration

Point OpenCode (`~/.config/opencode/opencode.json`) at
`http://127.0.0.1:8080/v1` and register each model ID returned by `GET /models`.
Example for a single model:

```json
{
  "provider": {
    "llamacpp": {
      "npm": "@ai-sdk/openai-compatible",
      "name": "llama.cpp (Docker)",
      "options": {
        "baseURL": "http://127.0.0.1:8080/v1"
      },
      "models": {
        "Muse-64k": {
          "name": "Muse Glimmer 1.5 30B Uncensored (64K)",
          "limit": {
            "context": 65536,
            "output": 16384
          },
          "modalities": {
            "input": ["text"],
            "output": ["text"]
          }
        }
      }
    }
  }
}
```

## Setup

```bash
cp .env.example .env                             # optional: override CUDA / llama.cpp ref / LLAMA_CACHE_DIR
cp config/models.example.ini config/models.ini   # global defaults + optional per-model overrides
docker compose up -d --build
docker compose ps                                # wait for llama: (healthy)
```

Download models into `~/.cache/llama.cpp` with `uvx`:

```bash
HF_HUB_CACHE=~/.cache/llama.cpp uvx --from huggingface_hub hf download <org/repo> <file.gguf> --cache-dir ~/.cache/llama.cpp
docker compose restart llama
```

## Verify

```bash
curl -s http://127.0.0.1:8080/health
curl -s http://127.0.0.1:8080/models | jq .data[].id
curl -s http://127.0.0.1:8080/v1/chat/completions -H 'Content-Type: application/json' \
  -d '{"model":"unsloth/Qwen3-4B-Instruct-2507-GGUF:Q4_K_M","messages":[{"role":"user","content":"Reply with exactly: OK"}]}'
# Chat UI: http://127.0.0.1:8080/
```

GPU check inside the container:

```bash
docker exec llama nvidia-smi -L
docker exec llama llama-server --list-devices   # should show CUDA0
```

## Operations

- **Add a model:** download it into `~/.cache/llama.cpp` and restart `llama` (auto-discovered, no preset required):
  ```bash
  uvx --from huggingface_hub hf download <org/repo> <file.gguf> --cache-dir ~/.cache/llama.cpp
  docker compose restart llama
  ```
- **Override context for one model:** add a `[<model-id>]` section with `ctx-size = <N>` to `config/models.ini`, then `docker compose restart llama`. Models without an override use their native context length.
- **Load/unload without restart:** `POST /models/{id}/load` / `POST /models/{id}/unload`.
- **Optional chat UI:** `docker compose --profile webui up -d` (Open WebUI on port 3000).
- **Rebuild after changing `LLAMA_CPP_REF`/CUDA in `.env`:** `docker compose build llama && docker compose up -d llama`.
- **Stop:** `docker compose down` (models and config persist on host).

## Note on slots and VRAM

Each loaded model runs as its own single-slot child server (`parallel = 1`)
with prompt caching enabled. `Muse-64k` and
`AtomicChat/Muse-Glimmer-1.5-30B-Uncensored-GGUF:Q4_K_M` are separate child
servers with separate KV caches, so using `Muse-64k` for interactive chat and
the 256K ID for deep planning avoids sharing a long-context slot.

On a single 24 GB GPU, the 30B-class models swap in VRAM rather than staying
loaded simultaneously — run multi-agent workflows sequentially.

# Docker llama.cpp (multi-model router)

Runs `llama-server` in a single GPU container built from a pinned `llama.cpp`
commit in **router mode**: one endpoint (`http://127.0.0.1:8080`) serves every
model cached in `~/.cache/llama.cpp`, routed by the `"model"` field in each API
request.

`LLAMA_CACHE=/llama-cache` tells `llama-server` to auto-discover models from
the read-only bind mount (`~/.cache/llama.cpp` -> `/llama-cache`). GGUF bytes
live once on disk. Global runtime defaults and optional per-model `ctx-size`
overrides live in `config/models.ini` (gitignored; copied from
`config/models.example.ini`).

## Setup

```bash
cp .env.example .env                             # optional: override CUDA / llama.cpp ref / LLAMA_CACHE_DIR
cp config/models.example.ini config/models.ini   # global defaults + optional per-model overrides
docker compose up -d --build
docker compose ps                                # wait for llama: (healthy)
```

Global defaults in `config/models.example.ini` `[*]`:
`n-gpu-layers = 99`, `cache-type-k = q8_0`, `cache-type-v = q8_0`,
`parallel = 1`, `flash-attn = auto` (bare `-fa on` hangs on this build).

## Downloading models

Download any GGUF into `~/.cache/llama.cpp` with `uvx` and restart `llama` so
router mode picks it up:

```bash
HF_HUB_CACHE=~/.cache/llama.cpp uvx --from huggingface_hub hf download <org/repo> <file.gguf> --cache-dir ~/.cache/llama.cpp
docker compose restart llama
```

Optional fish helper (`~/.config/fish/config.local.fish`) — accepts either
`<org/repo> <file.gguf>` or `hf://<org/repo>/<file.gguf>`:

```fish
function llama-pull --description "Download a GGUF model from Hugging Face into the llama.cpp cache"
    set -l cache (set -q LLAMA_CACHE; and echo $LLAMA_CACHE; or echo "$HOME/.cache/llama.cpp")
    set -l repo ""
    set -l file ""

    if test (count $argv) -eq 1; and string match -q 'hf://*/*/*' -- $argv[1]
        set -l trimmed (string replace 'hf://' '' -- $argv[1])
        set -l parts (string split '/' -- $trimmed)
        set repo "$parts[1]/$parts[2]"
        set file (string join '/' -- $parts[3..-1])
    else if test (count $argv) -eq 2
        set repo $argv[1]
        set file $argv[2]
    else
        echo "Usage: llama-pull <org/repo> <file.gguf>" >&2
        echo "       llama-pull hf://<org/repo>/<file.gguf>" >&2
        return 1
    end

    mkdir -p "$cache"
    env HF_HUB_CACHE="$cache" uvx --from huggingface_hub hf download "$repo" "$file" --cache-dir "$cache"
end
```

## Verify

```bash
curl -s http://127.0.0.1:8080/health
curl -s http://127.0.0.1:8080/models | jq .data[].id
curl -s http://127.0.0.1:8080/v1/chat/completions -H 'Content-Type: application/json' \
  -d '{"model":"<model-id>","messages":[{"role":"user","content":"Reply with exactly: OK"}]}'
# Chat UI: http://127.0.0.1:8080/
```

GPU check inside the container:

```bash
docker exec llama nvidia-smi -L
docker exec llama llama-server --list-devices   # should show CUDA0
```

## OpenCode integration

Point OpenCode (`~/.config/opencode/opencode.json`) at
`http://127.0.0.1:8080/v1` and register any model ID returned by `GET /models`.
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
        "<model-id>": {
          "name": "My Model (64K)",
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

## Operations

- **Override context for one model:** add a `[<model-id>]` section with `ctx-size = <N>` to `config/models.ini`, then `docker compose restart llama`. Models without an override use their native context length.
- **Load/unload without restart:** `POST /models/{id}/load` / `POST /models/{id}/unload`.
- **Optional chat UI:** `docker compose --profile webui up -d` (Open WebUI on port 3000).
- **Rebuild after changing `LLAMA_CPP_REF`/CUDA in `.env`:** `docker compose build llama && docker compose up -d llama`.
- **Stop:** `docker compose down` (models and config persist on host).

## Note on slots and VRAM

Each loaded model runs as its own single-slot child server (`parallel = 1`)
with prompt caching enabled. Defining a second alias in `config/models.ini`
pointing at the same cached GGUF gives it its own child server and KV cache
(useful for separating interactive chat from long-context sessions).

On a single 24 GB GPU, large (~30B) models swap in VRAM rather than staying
loaded simultaneously — run multi-agent workflows sequentially.

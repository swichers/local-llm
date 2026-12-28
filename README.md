# Customized Local llama.cpp

This is my personal Docker setup for running `llama.cpp` locally on an NVIDIA
GPU (built and tuned for my own machine, an RTX 4090 on Linux/WSL). Feel free
to borrow ideas from it, though you may need to tweak things like the CUDA
architecture in `.env` for different hardware.

Everything runs through one container on `http://127.0.0.1:11435`. Any GGUF
model you drop into `~/.cache/llama.cpp` is picked up automatically, and global
defaults or per-model overrides (like context size) live in `config/models.ini`
(gitignored; copied from `config/models.example.ini`).

## Getting started

Assumes the repo is already checked out and Docker (with NVIDIA Container
Toolkit) and `uv` (`uvx`) are installed.

- **Copy the example configs:**
  ```bash
  cp .env.example .env                             # optional: override CUDA / llama.cpp ref / LLAMA_CACHE_DIR
  cp config/models.example.ini config/models.ini   # global defaults + optional per-model overrides
  ```
- **Download a lightweight starter model** (~2.5 GB) into `~/.cache/llama.cpp` using the helper script for your shell (also accepts `hf://<org/repo>/<file.gguf>`):
  - **bash/zsh:** `./scripts/llama-pull.sh unsloth/Qwen3-4B-Instruct-2507-GGUF Qwen3-4B-Instruct-2507-Q4_K_M.gguf`
  - **fish:** `./scripts/llama-pull.fish unsloth/Qwen3-4B-Instruct-2507-GGUF Qwen3-4B-Instruct-2507-Q4_K_M.gguf`
- **Build and start the container:**
  ```bash
  docker compose up -d --build
  ```
- **Wait until the container is healthy:**
  ```bash
  docker compose ps
  ```
- **Verify the API and GPU:**
  ```bash
  curl -s http://127.0.0.1:11435/health
  curl -s http://127.0.0.1:11435/models | jq .data[].id
  docker exec llama nvidia-smi -L
  docker exec llama llama-server --list-devices   # should show CUDA0
  ```
- **Run a quick completion test:**
  ```bash
  curl -s http://127.0.0.1:11435/v1/chat/completions -H 'Content-Type: application/json' \
    -d '{"model":"unsloth/Qwen3-4B-Instruct-2507-GGUF:Q4_K_M","messages":[{"role":"user","content":"Reply with exactly: OK"}]}'
  ```
- **Open the built-in web UI** at `http://127.0.0.1:11435/`, pick a model from the dropdown, and send a test message.

Global defaults in `config/models.example.ini` `[*]`:
`n-gpu-layers = 99`, `cache-type-k = q8_0`, `cache-type-v = q8_0`,
`parallel = 1`, `flash-attn = auto` (bare `-fa on` hangs on this build).

## OpenCode integration

Point OpenCode (`~/.config/opencode/opencode.json`) at
`http://127.0.0.1:11435/v1` and register any model ID returned by `GET /models`.
Example for a single model:

```json
{
  "provider": {
    "llamacpp": {
      "npm": "@ai-sdk/openai-compatible",
      "name": "llama.cpp (Docker)",
      "options": {
        "baseURL": "http://127.0.0.1:11435/v1"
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

- **Add a model:** download it with `./scripts/llama-pull.sh` or `./scripts/llama-pull.fish`, then run `docker compose restart llama` (auto-discovered, no preset required).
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

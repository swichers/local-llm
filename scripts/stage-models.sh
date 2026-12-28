#!/usr/bin/env bash
# Populate the native llama.cpp cache ($LLAMA_CACHE, default
# ~/.cache/llama.cpp) using the Hugging Face CLI (`hf`, `huggingface-cli`,
# or `uvx --from huggingface_hub hf`).
#
# Models are auto-discovered by llama-server router mode from /llama-cache.
set -euo pipefail

cd "$(dirname "$0")/.."
HUB="${LLAMA_CACHE:-$HOME/.cache/llama.cpp}"
mkdir -p "$HUB"

if command -v hf >/dev/null 2>&1 && hf --help >/dev/null 2>&1; then
    HF_CLI=(hf download)
elif command -v huggingface-cli >/dev/null 2>&1 && huggingface-cli --help >/dev/null 2>&1; then
    HF_CLI=(huggingface-cli download)
elif command -v uvx >/dev/null 2>&1; then
    HF_CLI=(uvx --from huggingface_hub hf download)
else
    echo "ERROR: no working 'hf', 'huggingface-cli', or 'uvx' found in PATH." >&2
    echo "Install with: uv tool install huggingface_hub" >&2
    exit 1
fi

# cache_file <repo> <filename>
# Ensures <filename> is present in $HUB for <repo> via the HF CLI.
cache_file() {
    local repo="$1" file="$2"
    HF_HUB_CACHE="$HUB" "${HF_CLI[@]}" "$repo" "$file" --cache-dir "$HUB" >/dev/null
    echo "cached: $repo/$file"
}

cache_file AtomicChat/Muse-Glimmer-1.5-30B-Uncensored-GGUF Muse-Glimmer-1.5-30B-Uncensored-Q4_K_M.gguf
cache_file unsloth/Qwen3-4B-Instruct-2507-GGUF Qwen3-4B-Instruct-2507-Q4_K_M.gguf
cache_file unsloth/Qwen3-Coder-30B-A3B-Instruct-GGUF Qwen3-Coder-30B-A3B-Instruct-Q4_K_M.gguf

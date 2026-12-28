#!/usr/bin/env bash
# Populate the native llama.cpp cache ($LLAMA_CACHE, default
# ~/.cache/llama.cpp) using `uvx --from huggingface_hub hf download`.
#
# Models are auto-discovered by llama-server router mode from /llama-cache.
set -euo pipefail

cd "$(dirname "$0")/.."
HUB="${LLAMA_CACHE:-$HOME/.cache/llama.cpp}"
mkdir -p "$HUB"

# cache_file <repo> <filename>
# Ensures <filename> is present in $HUB for <repo> via the HF CLI.
cache_file() {
    local repo="$1" file="$2"
    HF_HUB_CACHE="$HUB" uvx --from huggingface_hub hf download "$repo" "$file" --cache-dir "$HUB" >/dev/null
    echo "cached: $repo/$file"
}

cache_file AtomicChat/Muse-Glimmer-1.5-30B-Uncensored-GGUF Muse-Glimmer-1.5-30B-Uncensored-Q4_K_M.gguf
cache_file unsloth/Qwen3-4B-Instruct-2507-GGUF Qwen3-4B-Instruct-2507-Q4_K_M.gguf
cache_file unsloth/Qwen3-Coder-30B-A3B-Instruct-GGUF Qwen3-Coder-30B-A3B-Instruct-Q4_K_M.gguf

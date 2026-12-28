#!/usr/bin/env bash
# Download a GGUF model from Hugging Face into $LLAMA_CACHE (default ~/.cache/llama.cpp).
set -euo pipefail

CACHE="${LLAMA_CACHE:-$HOME/.cache/llama.cpp}"
REPO=""
FILE=""

if [[ $# -eq 1 && "$1" == hf://*/*/* ]]; then
    trimmed="${1#hf://}"
    org="${trimmed%%/*}"
    rest="${trimmed#*/}"
    name="${rest%%/*}"
    REPO="${org}/${name}"
    FILE="${rest#*/}"
elif [[ $# -eq 2 ]]; then
    REPO="$1"
    FILE="$2"
else
    echo "Usage: llama-pull.sh <org/repo> <file.gguf>" >&2
    echo "       llama-pull.sh hf://<org/repo>/<file.gguf>" >&2
    exit 1
fi

mkdir -p "$CACHE"
HF_HUB_CACHE="$CACHE" uvx --from huggingface_hub hf download "$REPO" "$FILE" --cache-dir "$CACHE"

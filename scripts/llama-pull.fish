#!/usr/bin/env fish
# Download a GGUF model from Hugging Face into $LLAMA_CACHE (default ~/.cache/llama.cpp).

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
    echo "Usage: llama-pull.fish <org/repo> <file.gguf>" >&2
    echo "       llama-pull.fish hf://<org/repo>/<file.gguf>" >&2
    exit 1
end

mkdir -p "$cache"
env HF_HUB_CACHE="$cache" uvx --from huggingface_hub hf download "$repo" "$file" --cache-dir "$cache"

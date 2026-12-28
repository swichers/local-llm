# syntax=docker/dockerfile:1
# Multi-stage build: llama.cpp with CUDA backend for the local NVIDIA GPU.
# Builder compiles from a pinned llama.cpp tag; runtime carries only the
# installed binaries + CUDA runtime libs. No llama.cpp install needed on host.

# Pinned build baseline: CUDA 13.5.1 / Ubuntu 24.04 (GCC 13.3) and
# llama.cpp commit 4ad6576f (2026-12-23). Override via .env if needed.
ARG CUDA_VERSION=13.5.1
ARG UBUNTU_VERSION=24.04
ARG LLAMA_CPP_REF=4ad6576f7e67ee72ca812e6619a0333302aafc8f
# RTX 4090 is compute capability 8.9. Building only for this arch keeps
# compile time and image size down. Change if targeting a different GPU.
ARG CMAKE_CUDA_ARCHITECTURES=89

# ---------------------------------------------------------------------------
# Builder
# ---------------------------------------------------------------------------
FROM nvidia/cuda:${CUDA_VERSION}-devel-ubuntu${UBUNTU_VERSION} AS builder

ARG LLAMA_CPP_REF
ARG CMAKE_CUDA_ARCHITECTURES

RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt,sharing=locked \
    apt-get update \
    && apt-get install -y --no-install-recommends \
        git cmake ninja-build build-essential pkg-config \
        libcurl4-openssl-dev ca-certificates \
    && cp /usr/local/cuda/lib64/stubs/libcuda.so /usr/lib/x86_64-linux-gnu/ \
    && ldconfig

WORKDIR /src
# Partial clone + checkout by full SHA (shallow fetch by SHA is refused).
RUN git clone --filter=blob:none --no-checkout \
        https://github.com/ggml-org/llama.cpp.git . \
    && git checkout "${LLAMA_CPP_REF}" \
    && cmake -B build \
        -DCMAKE_BUILD_TYPE=Release \
        -DGGML_CUDA=ON \
        -DGGML_NCCL=OFF \
        -DCMAKE_EXE_LINKER_FLAGS=-L/usr/local/cuda/lib64/stubs \
        -DCMAKE_SHARED_LINKER_FLAGS=-L/usr/local/cuda/lib64/stubs \
        -DLLAMA_BUILD_TESTS=OFF \
        -DLLAMA_BUILD_EXAMPLES=OFF \
        -DCMAKE_CUDA_ARCHITECTURES="${CMAKE_CUDA_ARCHITECTURES}" \
    && cmake --build build --config Release -j"$(nproc)" \
    && cmake --install build --prefix /opt/llama.cpp

# ---------------------------------------------------------------------------
# Runtime
# ---------------------------------------------------------------------------
FROM nvidia/cuda:${CUDA_VERSION}-runtime-ubuntu${UBUNTU_VERSION}

RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt,sharing=locked \
    apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates curl libgomp1 tini \
    && groupadd --system --gid 1001 llama \
    && useradd --system --uid 1001 --gid llama --home-dir /nonexistent llama

COPY --from=builder --link --chown=1001:1001 /opt/llama.cpp /opt/llama.cpp

ENV PATH=/opt/llama.cpp/bin:$PATH \
    LD_LIBRARY_PATH=/opt/llama.cpp/lib

USER llama
WORKDIR /app
EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=10s --start-period=180s --retries=5 \
    CMD curl -fsS http://localhost:8080/health || exit 1

ENTRYPOINT ["tini", "--", "llama-server"]
CMD ["--host", "0.0.0.0", "--port", "8080"]

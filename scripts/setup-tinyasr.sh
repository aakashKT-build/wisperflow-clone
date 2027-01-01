#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ "$(uname -s)-$(uname -m)" != Darwin-arm64 ]]; then
    echo "This TinyASR setup requires macOS on Apple Silicon." >&2
    exit 1
fi

source_revision=82df8aaa266baacd80f54f80459028dd24e55b31
model_revision=688bb321efd4609a4ff1378647faba0a6ce4e48e
source_dir=.localflow/tinyasr-source
models_dir=.localflow/models
mkdir -p "$source_dir" "$models_dir" .localflow/lib

if [[ ! -d "$source_dir/.git" ]]; then
    git -C "$source_dir" init -q
    git -C "$source_dir" remote add origin https://github.com/dkaraush/tinyasr.git
    git -C "$source_dir" config remote.origin.promisor true
    git -C "$source_dir" config remote.origin.partialclonefilter blob:none
fi
if [[ "$(git -C "$source_dir" rev-parse --verify HEAD 2>/dev/null || true)" != "$source_revision" ]]; then
    git -C "$source_dir" sparse-checkout set src include
    git -C "$source_dir" fetch --depth=1 --filter=blob:none origin "$source_revision"
    git -C "$source_dir" checkout --detach FETCH_HEAD
fi

cargo build --offline --release --features c-api --target aarch64-apple-darwin \
    --manifest-path "$source_dir/Cargo.toml" --target-dir .localflow/cargo-target
cp .localflow/cargo-target/aarch64-apple-darwin/release/libtinyasr.a .localflow/lib/

staging_dir="$(mktemp -d "$models_dir/.download.XXXXXX")"
trap 'rm -rf -- "$staging_dir"' EXIT

prepare_model() {
    local asset="$1" digest="$2" archive="$models_dir/$1.gz"
    if ! printf '%s  %s\n' "$digest" "$archive" | shasum -a 256 --check --status 2>/dev/null; then
        curl --fail --location --silent --show-error --retry 2 \
            "https://huggingface.co/TelegramMessenger/TinyASR/resolve/$model_revision/models/$asset.gz" \
            --output "$staging_dir/$asset.gz"
        printf '%s  %s\n' "$digest" "$staging_dir/$asset.gz" | shasum -a 256 --check --status
        mv "$staging_dir/$asset.gz" "$archive"
    fi
    gzip -dc "$archive" > "$staging_dir/$asset"
    mv "$staging_dir/$asset" "$models_dir/$asset"
}

prepare_model en-ru-uk.tzf 5215d4e6c90b9c119f1267862d83833ba5b6ea9c28c5df4ebefe4265e26f2f53
prepare_model silero_vad.onnx 4f4fd094f7d05a852d037c5c190c91fd2c0b87047f4f788da63ad7322e7fbc13
echo "TinyASR library and models are ready in .localflow."

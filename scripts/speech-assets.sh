#!/bin/bash
# Apple Silicon only. These files stay under .work and are never packaged.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .work/speech
cd .work/speech
fetch() {
    local tag=$1 file=$2 digest=$3
    local archive="$file.tar.bz2"
    if ! test -f "$archive"; then
        curl -fLSs --retry 4 --connect-timeout 20 "https://github.com/k2-fsa/sherpa-onnx/releases/download/$tag/$archive" -o "$archive"
    elif ! echo "$digest  $archive" | shasum -a 256 -c - >/dev/null 2>&1; then
        curl -fLSs -C - --retry 4 "https://github.com/k2-fsa/sherpa-onnx/releases/download/$tag/$archive" -o "$archive"
    fi
    echo "$digest  $archive" | shasum -a 256 -c -
    tar -xjf "$archive"
}
fetch v1.13.8 sherpa-onnx-v1.13.8-osx-arm64-shared b10e5c7e2c30ea03de9c442655d14860d9edc475c6251d58a8f5f06e913a1d56
fetch tts-models vits-piper-en_US-amy-low-int8 93070ac9fadf512e56c46bdd0c5d2ce96b424fdc4e683d560167410bd2c4df7d
fetch tts-models vits-piper-en_US-ryan-low-int8 659a39069edef4f0a64fa16119fa1e36c9b9644839a61aed73872f16c2e7ecb2
fetch asr-models sherpa-onnx-whisper-tiny.en 2bd6cf965c8bb3e068ef9fa2191387ee63a9dfa2a4e37582a8109641c20005dd
fetch asr-models sherpa-onnx-streaming-zipformer-en-20M-2023-02-17 9c559283e8498d3fe95913c79ca1cb454bb26281ac2b102b41306c7d752765d9

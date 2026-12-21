set -eo pipefail
host=arm64-apple-ios-simulator
key=ios-$1
dir=cross-build
flags=()
if [[ $1 == free-threading ]]; then
    flags=(--abiflags t)
    dir=cross-build-t
fi
framework=$dir/$host/Platforms/Apple/iOS/Frameworks/arm64-iphonesimulator
if [[ $2 != test ]]; then
    python3 Platforms/Apple build iOS build "${flags[@]}"
    python3 Platforms/Apple build iOS "$host" "${flags[@]}"
    python=$dir/build/python
    if [[ ! -f $python ]]; then python=$dir/build/python.exe; fi
    # Otherwise regrtest prints the file limit change into the module list.
    if [[ $(ulimit -Sn) -lt 1024 ]]; then ulimit -Sn 1024; fi
    "$python" -m test --list-tests > modules.txt
    tar -cf "$key.tar" "$framework" modules.txt
    buildkite-agent artifact upload "$key.tar"
else
    buildkite-agent artifact download "$key.tar" . --step "$key"
    tar -xf "$key.tar"
    python3 Platforms/Apple/testbed clone --platform iOS --framework "$PWD/$framework" simulator
    python3 .buildkite/shard.py --ios --fast-ci --single-process --no-randomize \
        --pythoninfo --timeout=-1 --dont-add-python-opts
fi

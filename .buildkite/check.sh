set -eo pipefail
export GITHUB_WORKSPACE=$PWD GITHUB_ENV=/work/env TERM=linux
export PATH="/usr/lib/ccache:$PATH"
export OPENSSL_VER=3.5.10 MULTISSL_DIR="$PWD/multissl"
export OPENSSL_DIR="$MULTISSL_DIR/openssl/$OPENSSL_VER"
touch "$GITHUB_ENV"

# Run named shell steps from the pinned workflow, without evaluating Actions expressions.
step() {
    local script
    script=$(python3 - "$@" <<'PY'
import os, sys, yaml
file, job, name = sys.argv[1:]
with open(f"{os.environ['GITHUB_WORKSPACE']}/.github/workflows/{file}.yml") as f:
    steps = yaml.safe_load(f)['jobs'][job]['steps']
run, = [s['run'] for s in steps if s.get('name') == name]
if '${{' in run:
    sys.exit(f'Unsupported expression in {name}')
# The outer job sets and verifies this on its VM before starting Docker.
run = run.replace('sudo sysctl -w vm.mmap_rnd_bits=28', '')
print(run)
PY
    )
    echo "--- $3"
    bash -eo pipefail -c "$script"
    while IFS= read -r line; do export "${line?}"; done < "$GITHUB_ENV"
}

ssl_library() {
    python3 Tools/ssl/multissltests.py --steps=library --base-directory "$MULTISSL_DIR" --openssl "$OPENSSL_VER" --system Linux "$@"
}

case $CONFIGURATION in
    c-api) python Tools/check-c-api-docs/main.py ;;
    generated)
        for name in 'Configure CPython' 'Build CPython' 'Check for changes' 'Check exported libpython symbols' 'Check limited ABI symbols' 'Check for unsupported C global variables'; do
            step build check-generated-files "$name"
        done ;;
    cross)
        export BUILD_DIR=/work/build
        for name in 'Configure host build' 'Install host Python' 'Run test subset with host build' 'Configure cross build' 'Install cross Python' 'Check native extension modules with a build Python' 'Display build info' 'Run test subset with cross build'; do
            step build cross-build-linux "$name"
        done ;;
    installed)
        export PYTHONSTRICTEXTENSIONBUILD=1
        for name in 'Set install dir' 'Configure CPython' 'Build CPython' 'Install CPython' 'Set installed interpreter' 'Display build info' 'Test the installed Python'; do
            step reusable-install build-install-test "$name"
        done ;;
    lazy)
        export EXCLUDE_FILE=Lib/test/lazy_imports_all_exclude.txt
        for name in 'Configure CPython' 'Build CPython' 'Display build info' 'Verify lazy imports are fully enabled' 'Build test list (all tests minus the known-failing exclusions)'; do
            step reusable-test-lazy-imports-all test-lazy-imports-all "$name"
        done
        # Keep file and directory inode checks on the same filesystem.
        xvfb-run xargs -a run_tests.txt ./python -X lazy_imports=all -m test --fast-ci --timeout=900 --tempdir=/tmp < /dev/null
        step reusable-test-lazy-imports-all test-lazy-imports-all 'Verify excluded tests still need exclusion' ;;
    openssl-*|aws-lc-*)
        export SSLLIB_NAME=openssl
        if [[ $CONFIGURATION == aws-lc-* ]]; then export SSLLIB_NAME=aws-lc; fi
        version=${CONFIGURATION#"$SSLLIB_NAME"-}
        export SSLLIB_VER=${version%-fips}
        export SSLLIB_DIR="$MULTISSL_DIR/$SSLLIB_NAME/$SSLLIB_VER"
        export LD_LIBRARY_PATH="$SSLLIB_DIR/lib"
        ssl_step() { step reusable-ubuntu-ssltests build-ubuntu-ssltests-reusable "$1"; }
        ssl_step 'Install SSL Library'
        ssl_step 'Configure CPython'
        ssl_step 'Build CPython'
        if [[ $version == *-fips ]]; then
            ssl_step 'Enable FIPS mode for the tests'
            ssl_step 'Verify FIPS mode is enabled'
        fi
        ssl_step 'Display build info'
        ssl_step 'Verify python is linked to the right lib'
        ssl_step 'SSL tests' ;;
    standard|free-threading|bolt|hypothesis)
        export PYTHONSTRICTEXTENSIONBUILD=1 LD_LIBRARY_PATH="$OPENSSL_DIR/lib"
        if [[ $PHASE == test ]]; then
            cd /work/cpython-builddir
            tests=()
            if [[ $CONFIGURATION == standard && $(uname -m) == aarch64 ]]; then tests=(-u cpu); fi
            xvfb-run ./python ../cpython-ro-srcdir/.buildkite/shard.py --fast-ci --timeout= "${tests[@]}"
            exit 0
        fi
        ssl_library
        mkdir /work/cpython-builddir /work/cpython-ro-srcdir
        cp -a . /work/cpython-ro-srcdir/
        chmod -R a-w /work/cpython-ro-srcdir
        export CPYTHON_BUILDDIR=/work/cpython-builddir
        cd "$CPYTHON_BUILDDIR"
        opts=(--config-cache --with-pydebug --enable-slower-safety --with-openssl="$OPENSSL_DIR")
        if [[ $CONFIGURATION != hypothesis ]]; then opts+=(--enable-safety); fi
        if [[ $CONFIGURATION == free-threading ]]; then opts+=(--disable-gil); fi
        if [[ $CONFIGURATION == bolt ]]; then
            PATH="$(llvm-config-21 --bindir):$PATH"
            opts+=(--enable-bolt)
        fi
        PROFILE_TASK='-m test --pgo --ignore test_unpickle_module_race' ../cpython-ro-srcdir/configure "${opts[@]}"
        make -j4 --output-sync 2>&1 | tee compiler_output_ubuntu.txt
        make pythoninfo
        if [[ $CONFIGURATION == standard || $CONFIGURATION == bolt ]]; then
            python "$GITHUB_WORKSPACE/Tools/build/check_warnings.py" --compiler-output-file-path=compiler_output_ubuntu.txt \
                --warning-ignore-file-path "$GITHUB_WORKSPACE/Tools/build/.warningignore_ubuntu" --compiler-output-type=gcc \
                --fail-on-regression --fail-on-improvement --path-prefix=../cpython-ro-srcdir/
        fi
        chmod -R u+w /work/cpython-ro-srcdir
        if [[ $CONFIGURATION == hypothesis ]]; then
            step build test-hypothesis 'Create hypothesis venv'
            step build test-hypothesis 'Run tests'
        else
            tar -C /work --exclude=.git --exclude=.ccache --exclude=cpython-ro-srcdir/multissl \
                -cf "$GITHUB_WORKSPACE/$CONFIGURATION.tar" cpython-builddir cpython-ro-srcdir src/multissl src/.buildkite src/.github
        fi ;;
    *San*)
        export CC=clang CXX=clang++ SAN_LOG_OPTION="log_path=$PWD/san_log" SUPPRESSIONS_SUFFIX=''
        flags=(--with-pydebug)
        tests=()
        case $CONFIGURATION in
            ASan) flags+=(--with-address-sanitizer --without-pymalloc) ;;
            TSan*) flags+=(--with-thread-sanitizer); tests+=(--tsan) ;;
            UBSan) flags+=(--with-undefined-behavior-sanitizer --with-strict-overflow) ;;
            MSan) flags=(--with-memory-sanitizer --with-assertions) ;;
        esac
        if [[ $CONFIGURATION == TSan-free-threading ]]; then
            flags+=(--disable-gil); export SUPPRESSIONS_SUFFIX=_free_threading
        fi
        if [[ $CONFIGURATION == TSan* || $CONFIGURATION == ASan ]]; then
            flags+=(--with-openssl="$OPENSSL_DIR" --with-openssl-rpath=auto)
        fi
        step reusable-san build-san-reusable "${CONFIGURATION%%-*} option setup"
        trap 'find . -name "san_log.*" -exec head -n 1000 {} +' EXIT
        if [[ $PHASE == build ]]; then
            case $CONFIGURATION in
                ASan) ssl_library ;;
                TSan*) ssl_library --tsan ;;
            esac
            ./configure --config-cache OPT='-O2 -g' "${flags[@]}"
            make -j4
            make pythoninfo
        else
            ./python .buildkite/shard.py "${tests[@]}" -j4 -W --timeout=900 --slowest --peak-memory-usage --tempdir=/tmp
            if [[ $CONFIGURATION == TSan-free-threading && $BUILDKITE_PARALLEL_JOB == 0 ]]; then
                step reusable-san build-san-reusable 'Parallel tests'
            fi
        fi ;;
    wasi)
        curl -fsSL https://github.com/WebAssembly/wasi-sdk/releases/download/wasi-sdk-34/wasi-sdk-34.0-arm64-linux.tar.gz | tar xz -C /work
        curl -fsSL https://github.com/bytecodealliance/wasmtime/releases/download/v48.0.2/wasmtime-v48.0.2-aarch64-linux.tar.xz | tar xJ -C /work
        export WASI_SDK_PATH=/work/wasi-sdk-34.0-arm64-linux PATH="/work/wasmtime-v48.0.2-aarch64-linux:$PATH"
        for name in 'Configure build Python' 'Make build Python' 'Display build info of the build Python' 'Configure host/WASI Python' 'Make host/WASI Python' 'Display build info of the host/WASI Python' Test; do
            step reusable-wasi build-wasi-reusable "$name"
        done ;;
    emscripten)
        curl -fsSL https://nodejs.org/dist/latest-v24.x/SHASUMS256.txt -o /work/node-sha
        node=$(awk '/-linux-x64.tar.xz$/ {print $2}' /work/node-sha)
        curl -fsSL "https://nodejs.org/dist/latest-v24.x/$node" | tar xJ -C /work
        export PATH="/work/${node%.tar.xz}/bin:$PATH" PY_EMSDK_CACHE=/work/emsdk-cache
        sudo env PATH="$PATH" npx -y playwright install-deps
        for name in 'Install Emscripten' 'Configure build Python' 'Make build Python' 'Display build info of the build Python' 'Make dependencies' 'Configure host/Emscripten Python' 'Make host/Emscripten Python' 'Display build info of the host/Emscripten Python' Test 'Test Repl' 'Test embedding'; do
            if [[ $name == 'Make dependencies' ]]; then python3 Platforms/emscripten make-dependencies
            else step reusable-emscripten build-emscripten-reusable "$name"; fi
        done ;;
    docs|doctest|epub|html-ids)
        export branch_base=origin/main branch_pr=HEAD
        case $CONFIGURATION in
            docs)
                step reusable-docs build-doc 'Install build dependencies'
                # The workflow checks nitpicky warnings against the baseline separately.
                make -C Doc PYTHON=../python SPHINXERRORHANDLING='' \
                    SPHINXOPTS='--quiet --nitpicky --warning-file sphinx-warnings.txt' html
                step reusable-docs build-doc 'Check warnings'
                step reusable-docs build-doc 'Build list of changes'
                python Doc/tools/check-html-ids.py collect Doc/build/html -o html-ids-head.json.gz ;;
            doctest)
                for name in 'Configure CPython' 'Build CPython' 'Install build dependencies' 'Run documentation doctest'; do step reusable-docs doctest "$name"; done ;;
            epub)
                python -m venv --system-site-packages /work/epub
                export PATH="/work/epub/bin:$PATH"
                step reusable-docs check-epub 'Install build dependencies'
                make -C Doc/ PYTHON=../python epub
                epubcheck Doc/build/epub/Python.epub &> Doc/epubcheck.txt || cat Doc/epubcheck.txt
                python Doc/tools/check-epub.py ;;
            html-ids)
                git worktree add /tmp/merge-base "$(git merge-base HEAD origin/main)" --detach
                mv html-ids-head.json.gz /tmp/
                for name in 'Install build dependencies' 'Build HTML documentation' 'Collect HTML IDs' 'Check for removed HTML IDs'; do step reusable-check-html-ids check-html-ids "$name"; done ;;
        esac ;;
    *) exit 2 ;;
esac

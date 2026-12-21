set -eo pipefail
export HOMEBREW_NO_ANALYTICS=1 HOMEBREW_NO_AUTO_UPDATE=1
export HOMEBREW_NO_INSTALL_CLEANUP=1 HOMEBREW_NO_INSTALLED_DEPENDENTS_CHECK=1
export PYTHONSTRICTEXTENSIONBUILD=1 TERM=linux
brew bundle --no-upgrade --file=Misc/Brewfile
brew install make ccache
PATH="$(brew --prefix ccache)/libexec:$PATH"
export CCACHE_DIR="$PWD/.ccache" CCACHE_BASEDIR="$PWD" CONFIGURATION="mac-$1"
buildkite-agent cache restore --name compiler
mkdir -p .ccache multissl
flags=()
if [[ $1 == free-threading ]]; then flags+=(--disable-gil); fi
MACOSX_DEPLOYMENT_TARGET=10.15 GDBM_CFLAGS="-I$(brew --prefix gdbm)/include" \
    GDBM_LIBS="-L$(brew --prefix gdbm)/lib -lgdbm" \
    ./configure --config-cache --with-pydebug --enable-slower-safety --enable-safety \
    "${flags[@]}" --with-tail-call-interp --prefix=/opt/python-dev \
    --with-openssl="$(brew --prefix openssl@3.5)"
gmake -j8
ccache -s
buildkite-agent cache save --name compiler
make pythoninfo
make ci

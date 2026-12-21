set -eu
if [[ $1 == x86_64 ]]; then
    python3 -c 'import fcntl; print("KVM VM descriptor", fcntl.ioctl(open("/dev/kvm", "r+b"), 0xAE01, 0))'
fi
export ANDROID_HOME=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}
for sdk in "$HOME/Library/Android/sdk" "$HOME/Android/Sdk" /usr/local/lib/android/sdk /opt/android-sdk; do
    if [[ -z $ANDROID_HOME && -d $sdk ]]; then export ANDROID_HOME=$sdk; fi
done
: "${ANDROID_HOME:?An Android SDK with accepted licences is required}"
for licence in android-sdk-license android-sdk-arm-dbt-license; do
    test -s "$ANDROID_HOME/licenses/$licence" || { echo "Missing $licence"; exit 1; }
done
if [[ $1 == aarch64 ]]; then
    # The upstream Mac job builds the package without running the emulator.
    export GITHUB_ACTIONS=true
fi
python3 Platforms/Android ci --fast-ci "$1-linux-android"

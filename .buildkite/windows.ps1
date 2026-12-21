param([string]$arch, [string]$mode, [string]$phase)
$ErrorActionPreference = 'Stop'
$dir = if ($arch -eq 'x64') { 'amd64' } else { 'win32' }
$flags = @('-e', '-v', '-d', '-p', $arch)
$exe = 'python_d.exe'
if ($mode.EndsWith('t')) {
    $flags += '--disable-gil'
    $dir += 't'
}
$python = ".\PCbuild\$dir\$exe"
$key = "win-$arch-$mode"
if ($phase -eq 'test') {
    buildkite-agent artifact download "$key.tar" . --step $key
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
    tar -xf "$key.tar"
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
    # rt.bat defaults to amd64 when invoked without a platform by test_regrtest.
    if ($arch -eq 'Win32') { $env:PREFIX = "$PWD\PCbuild\win32" }
    # Give the interpreter a console instead of the agent's NUL input device.
    $process = Start-Process $python -ArgumentList '.buildkite/shard.py','--fast-ci' `
        -RedirectStandardOutput stdout.log -RedirectStandardError stderr.log -Wait -PassThru
    Get-Content stdout.log,stderr.log
    exit $process.ExitCode
} else {
    & .\PCbuild\build.bat @flags
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
    & $python -m test.pythoninfo
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
    tar -cf "$key.tar" "PCbuild/$dir" Lib
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
    buildkite-agent artifact upload "$key.tar"
}
exit $LASTEXITCODE

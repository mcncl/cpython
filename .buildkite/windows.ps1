param([string]$arch, [string]$mode, [string]$phase)
$ErrorActionPreference = 'Stop'
$dir = if ($arch -eq 'x64') { 'amd64' } else { 'win32' }
$flags = @('-e', '-v', '-p', $arch)
$exe = 'python.exe'
if ($mode.StartsWith('debug')) {
    $flags += '-d'
    $exe = 'python_d.exe'
} else {
    $flags += @('--tail-call-interp', '-c', 'Release')
}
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
    & $python .buildkite/shard.py --fast-ci
} else {
    if ($mode.StartsWith('tail')) {
        $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
        $vs = & $vswhere -products '*' -prerelease -latest -version '[18.0,)' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
        if (!$vs) { throw 'Tail calls require Visual Studio 2026 with v145' }
        $env:MSBUILD = "$vs\MSBuild\Current\Bin\MSBuild.exe"
    }
    & .\PCbuild\build.bat @flags
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
    & $python -m test.pythoninfo
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
    tar -cf "$key.tar" "PCbuild/$dir" Lib
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
    buildkite-agent artifact upload "$key.tar"
}
exit $LASTEXITCODE

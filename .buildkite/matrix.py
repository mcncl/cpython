import json


steps = []


def job(label, queue, command, **options):
    steps.append(dict(label=label, agents={'queue': queue}, command=command,
                      timeout_in_minutes=60, **options))


for arch, queue in [('x86_64', 'linux-medium'), ('aarch64', 'mac-medium')]:
    job(f'Android {arch}', queue, f'bash .buildkite/android.sh {arch}')

for arch, mode in [('Win32', 'debug'), ('x64', 'debug'), ('x64', 'tail')]:
    for suffix in (['', 't'] if arch == 'x64' else ['']):
        key = f'win-{arch}-{mode}{suffix}'
        cmd = f'powershell -NoProfile -File .buildkite/windows.ps1 {arch} {mode}{suffix}'
        job(key, 'windows-medium', cmd, key=key)
        job(key + ' tests %n', 'windows-medium', cmd + ' test',
            depends_on=key, parallelism=5)

for queue in ['linux-medium', 'linux-arm-medium']:
    job('Ubuntu 26.04 dependencies ' + queue, queue,
        'docker run --rm -v "$$PWD:/src:ro" -w /src ubuntu:26.04 '
        'bash .github/workflows/posix-deps-apt.sh')

print(json.dumps({'steps': steps}))

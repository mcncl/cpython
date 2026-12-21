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

for mode in ['standard', 'free-threading']:
    job(f'iOS {mode}', 'mac-medium', 'python3 Platforms/Apple ci iOS --fast-ci'
        + (' --abiflags t' if mode == 'free-threading' else ''))
    job(f'macOS {mode}', 'mac-medium', f'bash .buildkite/mac.sh {mode}')

for queue, checks in {
    'linux-arm-medium': ['standard', 'free-threading', 'installed', 'wasi'],
    'linux-medium': [
        'standard', 'free-threading', 'bolt', 'generated', 'autoconf',
        'c-api', 'cross', 'hypothesis', 'lazy', 'emscripten',
        'docs', 'doctest', 'epub', 'html-ids',
        'ASan', 'MSan', 'UBSan', 'TSan', 'TSan-free-threading',
        'openssl-1.1.1w', 'openssl-3.5.10', 'openssl-4.0.4',
        'openssl-3.5.10-fips', 'openssl-4.0.4-fips', 'aws-lc-5.15.0',
    ],
}.items():
    for check in checks:
        label = queue + '-' + check
        job(label, queue, f'bash .buildkite/linux.sh {check}', key=label.replace('.', '-'),
            depends_on=['linux-medium-docs'] if check == 'html-ids' else [])

print(json.dumps({'steps': steps}))

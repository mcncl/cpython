"""Partition the test list from this interpreter, including split packages."""
import os
import subprocess
import sys
from pathlib import Path


def main():
    index = int(os.environ['BUILDKITE_PARALLEL_JOB'])
    count = int(os.environ['BUILDKITE_PARALLEL_JOB_COUNT'])
    ios = sys.argv[1:2] == ['--ios']
    if ios:
        cmd = [sys.executable, 'simulator', 'run', '--verbose', '--', 'test', *sys.argv[2:]]
    else:
        cmd = [sys.executable, '-m', 'test', *sys.argv[1:]]

    def discover(names):
        # CI re-exec prints its command to stdout before the test list.
        output = subprocess.check_output(
            [*cmd, '--dont-add-python-opts', '--list-tests', *names], text=True)
        return sorted(output.splitlines())

    # --fast-ci randomises the order independently on every agent.
    tests = Path('modules.txt').read_text().splitlines() if ios else discover([])
    for name in tests:
        if not name.startswith(('test_', 'test.')):
            sys.exit(f'Unexpected output from test discovery: {name!r}')
    if len(tests) < count or len(set(tests)) != len(tests):
        sys.exit('Empty shard or duplicate module in discovery')
    if ios:
        # Keep consecutive tests together in the single-process simulator.
        selected = tests[len(tests) * index // count:len(tests) * (index + 1) // count]
    else:
        selected = tests[index::count]
    # --fromfile only reads the first test_* component of a dotted name.
    if not ios and discover(selected) != selected:
        sys.exit('regrtest changed the selected modules')
    print(f'Shard {index + 1}/{count}: {len(selected)}/{len(tests)}', flush=True)
    print('Selected:', *selected, flush=True)
    sys.exit(subprocess.call([*cmd, *selected]))


if __name__ == '__main__':
    main()

"""Partition the test list from this interpreter, including split packages."""
import os
import subprocess
import sys


def main():
    index = int(os.environ['BUILDKITE_PARALLEL_JOB'])
    count = int(os.environ['BUILDKITE_PARALLEL_JOB_COUNT'])
    cmd = [sys.executable, '-m', 'test', *sys.argv[1:]]

    def discover(names):
        # CI re-exec prints its command to stdout before the test list.
        output = subprocess.check_output(
            [*cmd, '--dont-add-python-opts', '--list-tests', *names], text=True)
        return sorted(output.splitlines())

    # --fast-ci randomises the order independently on every agent.
    tests = discover([])
    if len(tests) < count or len(set(tests)) != len(tests):
        sys.exit('Empty shard or duplicate module in discovery')
    selected = tests[index::count]
    # --fromfile only reads the first test_* component of a dotted name.
    if discover(selected) != selected:
        sys.exit('regrtest changed the selected modules')
    print(f'Shard {index + 1}/{count}: {len(selected)}/{len(tests)}', flush=True)
    sys.exit(subprocess.call([*cmd, *selected]))


if __name__ == '__main__':
    main()

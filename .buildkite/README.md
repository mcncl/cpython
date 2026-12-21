# CPython full-build benchmark

Upload `.buildkite/pipeline.yml` from a Linux x64 agent. The matrix runs
without a changed-file filter. A failed command fails the build. The build
result replaces the GitHub branch protection aggregation job.

The matrix targets 36 configurations from `build.yml`. Shards and pipeline
uploads count towards runtime and compute, not the configuration count.

| Queue | Configurations |
| --- | --- |
| `linux-medium` (25) | Ubuntu debug, free-threading and BOLT; OpenSSL 1.1.1w, 3.5.10 and 4.0.4, FIPS on 3.5.10 and 4.0.4, AWS-LC 5.15.0; ASan, MSan, UBSan, TSan and free-threaded TSan; Emscripten; cross build; lazy imports; Hypothesis; Autoconf; generated files; C API docs; HTML, HTML IDs, EPUB and doctest |
| `linux-arm-medium` (4) | Ubuntu debug with CPU tests, free-threading, installed Python and WASI |
| `mac-medium` (4) | macOS and iOS, each with and without the GIL |
| `windows-medium` (3) | Switch-case debug: Win32 and x64, plus free-threaded x64 |

Intel Mac and Windows ARM64/ARM64EC require other hardware. CIFuzz uses
Google's OSS-Fuzz GitHub actions and GitHub SARIF uploads. This pipeline
excludes CIFuzz, both Android builds (no licensed SDK) and both Windows
tail-call builds (Visual Studio 2022 lacks the v145 toolset).

## Host requirements

Apple jobs need Xcode, an iOS simulator and Homebrew.
Linux jobs use Docker and Ubuntu 26.04. The TSan
and MSan jobs set `vm.mmap_rnd_bits` on disposable job VMs.

## Validation status

This is an experimental port. The complete matrix has not passed.
Each Windows build feeds five test shards. Each iOS build feeds two
so both modes can share four Macs. The sanitizer, Ubuntu
debug, free-threaded Ubuntu and BOLT builds each feed four shards.
The iOS shards use a common module list from the build Python.
Windows and Linux shards check their selections with regrtest before
running them. `--fromfile` would truncate split package names. The extra
free-threaded TSan parallel suite runs once, on the first shard.

The compiler cache stores ccache entries, not build trees. Each job runs
configure and make again, so restored object timestamps cannot cause make
to omit work. Only compare successful runs with the same set of checks.

# CPython full-build benchmark

Upload `.buildkite/pipeline.yml` from a Linux x64 agent. The matrix runs
without a changed-file filter. A failed command fails the build. The build
result replaces the GitHub branch protection aggregation job.

The matrix targets the following checks from `build.yml`:

| Queue | Configurations |
| --- | --- |
| `linux-medium` | Ubuntu debug, free-threading and BOLT; six SSL builds including FIPS; five sanitizer builds; Android x86_64; Emscripten; cross build; lazy imports; Hypothesis; Autoconf; generated files; C API docs; HTML, HTML IDs, EPUB and doctest |
| `linux-arm-medium` | Ubuntu debug with CPU tests, free-threading, installed Python and WASI |
| `mac-medium` | macOS and iOS, each with and without the GIL; Android aarch64 package |
| `windows-medium` | Win32 debug; x64 debug and tail-call release, each with and without the GIL |

Intel Mac and Windows ARM64/ARM64EC require other hardware. CIFuzz uses
Google's OSS-Fuzz GitHub actions and GitHub SARIF uploads. This pipeline
does not run CIFuzz. As in the upstream workflow, Linux runs the Android
emulator and macOS builds the Android package only.

## Host requirements

Both Android jobs need an Android SDK with accepted licences and the
command-line tools. Linux also needs KVM and Java. Windows tail calls need
Visual Studio 2026 with the v145 C++ toolset. Apple jobs need Xcode, an iOS
simulator and Homebrew. Linux jobs use Docker and Ubuntu 26.04. The TSan
and MSan jobs set `vm.mmap_rnd_bits` on disposable job VMs.

## Validation status

This is an experimental port. The complete matrix has not passed.
Windows builds each configuration once. Five agents download the same
artifact and partition the sorted module list. Each agent checks that
regrtest selects exactly the requested modules before it runs them.
`--fromfile` would truncate split package names. Other platforms still run
their suites in one job per configuration.

The compiler cache stores ccache entries, not build trees. Each job runs
configure and make again, so restored object timestamps cannot cause make
to omit work. Only compare successful runs with the same set of checks.

# Package Companion

Package Companion manages catalog packages for Free Pascal and Lazarus from
the command line. Its plain FPC engine has no GUI dependencies.

Build with Free Pascal 3.3.1 and its RTL and FCL packages, including
`fpsha256`. HTTPS uses the system OpenSSL libraries and certificate store.

```sh
./build.sh
# Choose a compiler explicitly when needed
FPC=/path/to/fpc ./build.sh
# Copy bin/paspkg to a folder on PATH
```

The product and command names are defined in `src/pcCommon.pas`.

## Commands

```sh
paspkg site add https://example.org
paspkg site list
paspkg site remove https://example.org
paspkg refresh
paspkg search graphics units
paspkg show repo
paspkg builds
paspkg list --build my-build
paspkg install repo --build my-build --dry-run
paspkg install repo --lazarus /path/to/lazarus --config /path/to/config --compile
paspkg install repo --build my-build --install-ide
paspkg install repo --fpc
paspkg list --fpc
paspkg outdated
paspkg update repo
paspkg update
paspkg remove repo --build my-build
paspkg remove repo --fpc
```

`builds` lists discovered build IDs and compilers. Discovery reads
LazAssPicker settings, configured scan roots, desktop launchers on Linux,
and PATH. A single Lazarus build is selected by default. With several
builds, choose one explicitly. With none, compiler-only use is selected.
An entry name, package name, or catalog key selects a whole entry. Resolve
an ambiguous name with a quoted `"https://example.org|github.com/owner/repo"`.

`--compile` compiles packages without `--build-all`. `--install-ide` adds
design packages and rebuilds the chosen IDE after confirmation. `--yes`
skips that confirmation. `--dry-run` prints planned actions and commands
without fetching, writing files, or running lazbuild.

`site list`, `search`, `show`, `builds`, `list`, and `outdated` accept
`--json`. Exit codes are 0 for success, 1 for a failed operation, and 2 for
bad usage. Reading commands use the cached index. Run `refresh` to check
for newer releases before `outdated` or `update`.

## Files and removal

On Linux, settings, index caches, and package files use the XDG config,
cache, and data folders. `--packages-root /path/to/packages` changes the
package destination for that invocation. Reuse it for later commands.
Archives are checked against their pinned size and SHA-256, then unpacked
under `<packages root>/<entry name>/<first 12 commit digits>/`. Each release
has a JSON manifest with its origin and recorded users.

Compiler-only installs write `fpc-units.cfg` under the packages root and
print the `#INCLUDE` line to add to your compiler configuration. Unit paths
use `-Fu` and include paths use `-Fi`. Target macros map to `$FPCCPU` and
`$FPCOS`. Paths with unmapped Lazarus macros are reported and omitted.
Packages that require LCL still need that dependency to be available.

Lazarus changes go through the selected build's lazbuild. Its command line
has no link-removal operation. When a package remains linked or installed
in the IDE, `remove` retains the files and explains how to remove the link
and IDE installation in Lazarus. Run `remove` again afterward. Updates put
the new release beside the old one and retain files that remain linked.
Removal does not automatically remove dependencies.

A lock prevents simultaneous package changes under the same packages root.
After an interrupted process, remove its `.paspkg-lock` directory only after
confirming that no package operation is running.

Linux builds and offline behavior are checked, including a real package
link and compile using an isolated Lazarus configuration. Windows and macOS
are untested. Windows shortcut discovery and macOS application discovery
are not implemented. Live HTTP and HTTPS interoperability and a full IDE
rebuild have not been tested.

License: 0BSD.

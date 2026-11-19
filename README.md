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
paspkg site add https://example.org --all
paspkg site list
paspkg site remove https://example.org
paspkg site token https://example.org <token>
paspkg refresh
paspkg search graphics units
paspkg show repo
paspkg builds
paspkg builds add --lazarus /path/to/lazarus --config /path/to/config --name "My build"
paspkg builds remove "My build"
paspkg list --build my-build
paspkg install repo --build my-build --dry-run
paspkg install repo --build my-build --dry-run --json
paspkg install repo --lazarus /path/to/lazarus --config /path/to/config --compile
paspkg install repo --build my-build --compile --allow-commands --report
paspkg install repo --build my-build --install-ide
paspkg install repo --fpc
paspkg list --fpc
paspkg outdated
paspkg update repo
paspkg update
paspkg remove repo --build my-build
paspkg remove repo --fpc
paspkg report
```

An entry name, package name, or catalog key selects a whole entry. Resolve
an ambiguous name with a quoted `"https://example.org|github.com/owner/repo"`.

`--compile` compiles packages without `--build-all`. `--install-ide` adds
design packages and rebuilds the chosen IDE after confirmation. `--yes`
skips that confirmation. `--widgetset <name>` is passed to lazbuild.
`--dry-run` prints planned actions and commands without fetching, writing
files, or running lazbuild. With `--json` an install dry run prints the
plan as data.

`site list`, `search`, `show`, `builds`, `list`, and `outdated` accept
`--json`. Exit codes are 0 for success, 1 for a failed operation, and 2 for
bad usage. Reading commands use the cached index. Run `refresh` to check
for newer releases before `outdated` or `update`.

`site add <url> --all` asks that site for its whole index, including
entries the site has not reviewed. `search` and `show` mark those entries
with "(not reviewed)". `show` also prints the build results the site has
collected, one line per environment.

## Finding Lazarus builds and compilers

`builds` lists every Lazarus build and compiler it can find, with a line
that says where each one was found. A single Lazarus build is selected by
default. With several builds, choose one with `--build`. With none,
compiler-only use is selected.

A build is a Lazarus folder together with a config folder. The same pair
is listed once, even when it is reached through a link. These places are
searched:

- Builds added by hand with `builds add`. Remove one with `builds remove`.
- Profiles and scan folders saved by LazAssPicker.
- fpcupdeluxe folders in the home folder, and the install folder named by
  an `fpcupdeluxe.ini` in the home folder or one level below it.
- On Linux `/usr/lib/lazarus`, `/usr/share/lazarus`, `/usr/lib64/lazarus`,
  `/opt/lazarus*`, `~/lazarus`, and Flatpak and Snap application folders.
- Desktop launchers on Linux, and the folders on PATH.
- Config folders (`~/.lazarus*`, `config_lazarus` in the home folder or one
  level below it). The `environmentoptions.xml` in a config folder names
  its Lazarus folder and compiler.

The config folder of a found build is the one named by `--pcp` in a
`lazarus.cfg` inside the Lazarus folder, then a `config_lazarus` folder
beside the Lazarus folder, then `~/.lazarus`.

Compilers are found on PATH, in `/usr/lib/fpc`, `/usr/local/lib/fpc`, and
`~/.fpc*` folders, and from the builds that use them. Each one is listed
with its version, its target, and the `fpc.cfg` it reads. That file is
worked out from the compiler's search order without the current folder,
which the compiler checks first.

The search only runs a found compiler with `-iV`, `-iTP`, and `-iTO`, and
a found lazbuild with `--version` when its version file is missing. Each
runs inside its own folder with a time limit.

## Build commands inside a package

A package file can name a command that Lazarus runs before or after it
compiles the package. Before `--compile` or `--install-ide` lets lazbuild
compile such a package, the commands and the packages they come from are
printed and you are asked to confirm. `--yes` does not answer that
question. `--allow-commands` does. Commands in linked packages that the
new package requires are shown too, because lazbuild compiles them as
well. `--dry-run` prints the commands when the package files are already
downloaded. A compiler-only install never runs them.

## Reporting a result

Nothing is sent unless you ask. After `--compile` or `--install-ide`
finishes, the result is kept in `results.json` in the data folder: the
site, entry, commit, package, outcome, Lazarus and compiler versions,
target, widgetset, and for a failure the last 8000 bytes of output.

`install ... --report` sends the results of that run to the catalog site.
`report` sends the kept results that were not sent yet. Both need your own
API token from the site. Store it with `site token <url> <token>`. A token
of `-` is read from standard input, which keeps it out of the shell
history. The token is kept in `settings.json` in the config folder, readable
by you only, and is never printed. Without a token nothing is sent. A
result the site does not accept is kept for a later `report`.

## What it does to your Lazarus

- It changes a Lazarus build only by running that build's own lazbuild:
  to add a package link, compile a package, add a package to the IDE
  install list, and rebuild the IDE.
- It never edits a file in a Lazarus folder or a Lazarus config folder.
- It never edits `fpc.cfg`. A compiler-only install writes its own
  `fpc-units.cfg` and prints the `#INCLUDE` line for you to add.
- It never removes a package link. `remove` tells you how to do that in
  Lazarus.
- Package files are unpacked under its own packages root.
- Its own settings, index caches, and kept results are in its own folders.

## Files and removal

On Linux, settings, index caches, package files, and kept results use the
XDG config, cache, and data folders. `--packages-root /path/to/packages` changes the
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
are untested. On Windows the search also reads `C:\lazarus`, the uninstall
entries of the Lazarus installer, Start menu shortcuts, and fpcupdeluxe
folders on the system drive. On macOS it reads `/Applications/Lazarus` and
`/Applications/Lazarus.app`. That code has not been run on those systems.
Live HTTP and HTTPS interoperability, sending a report to a live site, and
a full IDE rebuild have not been tested.

License: 0BSD.

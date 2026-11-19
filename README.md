# Package Companion

Package Companion finds packages for the Lazarus and Free Pascal you already
have and installs them through each build's own lazbuild. It has a window
for exploring a catalog and a command line that does the same work. The
engine under both is plain FPC with no GUI dependencies.

Build with Free Pascal 3.3.1 and its RTL and FCL packages, including
`fpsha256`. On Windows HTTPS uses the TLS and the certificate store of
Windows itself, so no OpenSSL files are needed there. On Linux and macOS it
uses the system OpenSSL libraries and certificate store.

```sh
./build.sh
# Choose a compiler explicitly when needed
FPC=/path/to/fpc ./build.sh
# Copy bin/paspkg to a folder on PATH
```

The product and command names are defined in `src/pcCommon.pas`.

## The window

The window is a package explorer. The list shows each package with its
version, summary and rating, and badges that say whether it was reported to
build with your installation ("works with yours", "fails with yours", "not
tested with yours"), on how many setups it builds or fails, and whether the
site has reviewed it. Search filters as you type. The filter beside it shows
what works with your installation, everything, what is not tested with it,
or what fails with it. The list can be sorted by name, rating, stars, or
newest release.

Select a package to see it. "About" is its front page: one line that says
whether it builds with your installation, the release with its date, commit
and download size, the license, the ratings, and a card for each package
file with what it requires. A requirement is marked as present in your
installation, to be fetched from the catalog, or missing. When a package
file names a build command or sets compiler options of its own, the card
says so once the archive is on your disk. Mail addresses in license and
author text are not shown. "Readme" shows the package's README. Links open
in your browser. Pictures are loaded only when you check "Show pictures",
and only from https addresses. A picture the catalog site keeps itself is
read from that site. "Tested with" lists the build reports, one row per
environment, with the rows that match your installation in bold.

Where a package installs is chosen on the install button. The arrow beside
it lists every Lazarus build and compiler that was found, and lets you add
a build by its folder or from an `fpcupdeluxe.ini`, look again, or manage
the list. "Install" downloads the package and adds its link. "Install and
compile" also compiles it. "Install into the IDE..." adds design-time
packages and rebuilds that IDE after you confirm. For a compiler alone the
button reads "Add to compiler paths".

The "Installed" tab lists what the chosen installation has from the
catalog, with "Update", "Update all", "Remove" and "Send build reports".
"Sites..." holds the catalog sites and your API token for each. Every step
and every lazbuild command is written to the log at the bottom.

Keys: Ctrl+F puts the cursor in the search box, Escape clears it, and Down
moves from it into the list. F5 reads the catalog again. Enter on a package
asks to install it. Delete on an installed package asks to remove it. Every
button is reached with Tab. The window has no letter shortcuts, so a key
pressed in the list never starts an install.

After a compiler-only install the window shows the `#INCLUDE` line for your
`fpc.cfg` and can copy it.

### Building the window

The window needs Lazarus with two packages of the same author installed as
package links (open each `.lpk` once in Lazarus, or run
`lazbuild --add-package-link <file.lpk>`):

- LazInk, which shows the README: https://github.com/TonyStone31/LazInk
- InfoBarToast, which shows the notices: https://github.com/TonyStone31/InfoBarToast

```sh
./build-window.sh
# Choose a lazbuild and pass it options when needed
LAZBUILD=/path/to/lazbuild ./build-window.sh --pcp=/path/to/config
```

This builds `bin/paspkg-gui`. `lazbuild companion.lpi` builds it as well.
On macOS `./build-macos.sh` builds it for Cocoa and puts it into
`dist/Package Companion.app`. The project compiles `companion.rc` with the
resource compiler of FPC 3.3.1 (`-FF`). FPC 3.2 does not have it.
`build-window.sh` also writes `companion.rc`, the list of pictures and the
version compiled into the program. `companion.manifest` is the Windows
manifest listed there: themed controls and sharp text on dense screens. Run it after changing `VERSION` or a
picture in `images/` or `icons/`. The pictures `images/empty-96.png`,
`images/building-96.png` and `images/installed-96.png` are optional, as are
their `-192` versions for dense screens and `icons/companion.ico`, the icon
Windows shows for the program file. The
window's name is the command's name plus `WindowSuffix` in
`src/pcCommon.pas`. The script stops when `companion.lpi` names another
target.

## Commands

```sh
paspkg site add https://example.org
paspkg site add https://example.org --all
paspkg site list
paspkg site remove https://example.org
paspkg site token https://example.org <token>
paspkg refresh
paspkg search graphics units
paspkg search --works --build my-build
paspkg search json --untested
paspkg show repo
paspkg builds
paspkg builds add --lazarus /path/to/lazarus --config /path/to/config --name "My build"
paspkg builds add --fpcupdeluxe /path/to/fpcupdeluxe.ini
paspkg builds remove "My build"
paspkg list --build my-build
paspkg install repo --build my-build --dry-run
paspkg install repo --build my-build --dry-run --json
paspkg install repo --lazarus /path/to/lazarus --config /path/to/config --compile
paspkg install repo --build my-build --compile --allow-commands --report
paspkg install repo --build my-build --install-ide
paspkg install repo --build my-build --allow-unreviewed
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

`search --works`, `--untested` and `--fails` list entries by what the site's
build reports say for the chosen build: a report counts when it was made
with the same Lazarus and FPC versions, and with the same system, processor
and widgetset where both sides name them. When no report has exactly those
versions, reports with the same major and minor versions are used and a
line says so. With one of these the search words may be left out.

An entry of the index that cannot be used is left out and named with the
reason: one with control characters in its key, tag, package names or
dependency names, or without a commit and SHA-256 for its release. The rest
of the index is kept. A name that is not a folder name ("Synopse PDF") is
fine. The entry keeps its name and its files go into a folder made from it.

## What the questions cover, and what they do not

Installing a package means compiling code somebody else wrote. Three
questions are asked before that happens. `--yes` answers none of them.

- An entry the site has not reviewed, and a dependency that comes from
  another site than the package you asked for, are named before anything is
  downloaded. `--allow-unreviewed` answers yes. A dependency is looked for
  in the package's own site first.
- Before lazbuild compiles, every package file in the downloaded archive is
  read, not only the ones the index lists. A build command, a compiler
  program of its own and build macros (which can add any compiler option)
  are printed and need your yes. `--allow-commands` gives it. Custom
  compiler options are printed too.
- Some package files are refused outright: options that name the folder or
  program of a tool the compiler runs (`-FD`, `-FC`, `-FR`, `-XP`, `-e`),
  options that name a file to write or to read options from (`-o`, `-Fe`,
  `-FW`, `@file`), an output folder outside the package's own folder, a
  required package file outside the archive, and a build command with
  control characters in it.

What these questions do not cover:

- Compiling runs the compiler on the package's source. Source code can make
  the compiler read any file you can read, and the compiled files are
  written where the package's options say inside its folder. Once you allow
  build macros or a compiler program, they can change that.
- `--install-ide` links the package's code into the IDE. That code runs
  with your rights the next time Lazarus starts. No question here can make
  that safe. Install into the IDE only what you would run as a program.
- A link without `--compile` runs nothing now. Lazarus compiles the package
  later, when a project uses it, and runs its build commands then.
- The site decides which archive and which checksum the index names. The
  checksum proves the download is the file the site meant, not that the
  file is harmless.

## Finding Lazarus builds and compilers

`builds` lists every Lazarus build and compiler it can find, with a line
that says where each one was found. A single Lazarus build is selected by
default. With several builds, choose one with `--build`. With none,
compiler-only use is selected.

A build is a Lazarus folder together with a config folder. The same pair
is listed once, even when it is reached through a link. These places are
searched:

- Builds added by hand with `builds add`. Remove one with `builds remove`.
  `builds add --fpcupdeluxe <ini file>` adds the Lazarus build in the
  install folder that file names, with the `config_lazarus` folder beside
  it and the compiler in its `fpc` folder.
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

The search runs nothing it finds. Versions are read from files: the
Lazarus version file, the folder a compiler lies in (`lib/fpc/3.2.2`,
`bin/x86_64-linux`), and the version file of compiler sources beside it. A
version that cannot be read this way is shown as unknown. A build you added
with `builds add`, name with `--lazarus`, or install into is asked: its
compiler with `-iV`, `-iTP`, and `-iTO`, and its lazbuild with `--version`
when its version file is missing. Each runs inside its own folder with a
time limit, and the answer is kept until that program changes. When one
build is selected by default, a line names it before it is used. The
folder the program itself lies in is not searched.

## Build commands inside a package

A package file can name a command that Lazarus runs before or after it
compiles the package. Before `--compile` or `--install-ide` lets lazbuild
compile such a package, the commands and the packages they come from are
printed and you are asked to confirm. `--yes` does not answer that
question. `--allow-commands` does. Commands in linked packages that the
new package requires are shown too, because lazbuild compiles them as
well. `--dry-run` prints the commands when the package files are already
downloaded, and with `--json` the plan lists each one with its kind
(`command`, `compiler`, `conditionals`, `options`). A compiler-only install
never runs them. The section "What the questions cover" above says what
else is read and refused.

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

A token is stored and sent only for an https site. The exception is a test
site on this computer or a private network (localhost, 10.x, 172.16 to
172.31, 192.168.x), which gets a warning instead. `site add` warns about
any site that is not https. A request that starts on https is never sent
on to an http address.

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
XDG config, cache, and data folders. On Windows they are in
`%LOCALAPPDATA%\paspkg`. On macOS they are in
`~/Library/Application Support/paspkg` and `~/Library/Caches/paspkg`. `--packages-root /path/to/packages` changes the
package destination for that invocation. Reuse it for later commands.
Archives are checked against their pinned size and SHA-256, then unpacked
under `<packages root>/<entry folder>/<first 12 commit digits>/`. The entry
folder is the entry's name with every character other than letters,
digits, dot, dash and underscore replaced by a dash. Each release has a
JSON manifest with its origin, its real name and its recorded users.
`update` links again only the packages a build was using.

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
confirming that no package operation is running. Settings, the site list
and kept results are changed under a second, short lock, so two copies
running at once do not lose each other's changes.

Text from a site, an archive or a program that ran is printed with its
control characters shown as codes such as `\x1B`, on the command line and
in the window's log.

Linux builds and offline behavior are checked, including a real package
link and compile using an isolated Lazarus configuration. On Windows 11 the
command line and the window were built with FPC 3.3.1 and Lazarus trunk and
run: discovery of an fpcupdeluxe install, a package link and compile through
that install's lazbuild with a configuration folder of its own, HTTPS with
a certificate that is trusted and one that is not, and the window at 125%
scaling. On macOS 15 (Intel) the command line was built with FPC 3.2.4 and
run, and the window was built with Lazarus 4.8 for Cocoa from a resource
file compiled elsewhere, and run in light and dark appearance.

On Windows the search also reads `C:\lazarus`, the uninstall entries of the
Lazarus installer, Start menu shortcuts, and fpcupdeluxe folders on the
system drive. On macOS it reads `/Applications/Lazarus` and
`/Applications/Lazarus.app`. The uninstall entries and a shortcut made by
Windows itself were not available to check against. On macOS, HTTPS to a
public site was not tried. On Windows the settings file with the tokens is
protected by the permissions of your profile folder only. Windows at 150%
scaling, sending a report to a live site and a full IDE rebuild have not
been tested.
The window was checked on Linux with GTK3 at normal and 150% text size, in
a light and a dark theme, against a catalog site on a local network.

License: 0BSD.

# PasPackageBroker manual

PasPackageBroker, PPB for short, finds packages for the Lazarus and Free
Pascal you already have and installs them through each build's own
lazbuild. It has a window for exploring a catalog, `PasPackageBroker`, and
a command line that does the same work, `ppb`. The
engine under both is plain FPC with no GUI dependencies.

Want to fix or add something? [CONTRIBUTING.md](CONTRIBUTING.md) is a short
map of the code.

Build with Free Pascal and its RTL and FCL packages, and three libraries
by Ugochukwu Mmaduekwe that check the signature of a catalog site's
index: [CryptoLib4Pascal](https://github.com/Xor-el/CryptoLib4Pascal),
[HashLib4Pascal](https://github.com/Xor-el/HashLib4Pascal) and
[SimpleBaseLib4Pascal](https://github.com/Xor-el/SimpleBaseLib4Pascal)
(MIT license). Clone them beside this folder, or set `CRYPTOLIB4PASCAL`,
`HASHLIB4PASCAL` and `SIMPLEBASELIB4PASCAL` to their folders. They compile
into the program: only the units the Ed25519 check uses are built, and
nothing has to be installed in Lazarus for them. A release zip carries
their license texts in its `licenses` folder.

| Compiler | Command line | Window |
| --- | --- | --- |
| FPC 3.3.1 (trunk) | builds on Linux, Windows and macOS | builds with Lazarus trunk |
| FPC 3.2.4 | builds on Linux and macOS | builds with Lazarus 4.8, from the `paspackagebroker.res` in the repository |
| FPC 3.2.2 | does not build: it has no `fpsha256` unit and its `TFPHTTPClient` has no `VerifySSLCertificate` | does not build, for the same reasons |

FPC 3.2.4 was used on macOS only. On Windows the program needs FPC 3.3.1
or newer: HTTPS there uses the TLS and the certificate store of Windows
itself, through a unit that came with FPC 3.3.1, so nothing has to be put
beside the program. An older compiler stops with a message on Windows. The
Windows release is built with FPC 3.3.1 and Lazarus trunk. On Linux and
macOS HTTPS uses the system's OpenSSL libraries and certificate store.

```sh
./build.sh
# Choose a compiler explicitly when needed
FPC=/path/to/fpc ./build.sh
# Copy bin/ppb to a folder on PATH
```

The product and command names are defined in `src/pccommon.pas`.

## The window

On the first start the window offers "Add the pascal.chat catalog", which
adds https://pascal.chat, and "Add another site...". A new site lists the
packages it has reviewed. "Show packages not reviewed yet" under the list
and "Also list packages not reviewed yet" in the Sites dialog are the same
choice, and bring in the rest.

The window is a package explorer. The list shows each package with its
version, summary and rating, and badges that say whether it was reported to
build with your installation ("works with yours", "fails with yours", "not
tested with yours"), on how many setups it builds or fails, and whether the
site has reviewed it. A release its site withdrew has a red "withdrawn"
badge, and "contains programs" one whose archive holds program or script
files. Search filters as you type. With "by unit" checked beside the search
box, the text is a unit name: the sites are asked which packages have that
unit, and each package found names it ("has unit BGRABitmap"). The filter
beside it shows
what works with your installation, everything, what is not tested with it,
or what fails with it. The category box narrows the list to one category
of the index, each with the number of packages the other choices leave.
The list can be sorted by name, rating, stars, or newest release.
Projects the site counts as applications are left out of the list, the
search and the counts: they are programs, and the package files in them
are mostly copies of other projects' packages. "Show applications" beside
the filters lists them too, and their About page says what they are. When
a site does not say what kind a project is, it is listed. When the row is
too narrow for every badge, "not reviewed" and "contains programs" (or
"programs") keep their room and the others give way.

Select a package to see it. "About" is its front page: one line that says
whether it builds with your installation, which virus scanners of the site
looked at its archive and how many program files it holds (with "Show the
list" for their paths), the release with its date, commit
and download size, the license, the categories (a click on one narrows the
list to it), the ratings, and a card for each package
file with what it requires. A requirement is marked as present in your
installation, to be fetched from the catalog, or missing. When a package
file names a build command or sets compiler options of its own, the card
lists them once the archive is on your disk. The rating line also says how
often the package was installed in the last 30 days. "Other versions..."
on the release line lists the releases the site knows, with tag, date,
commit and whether each can be installed. Choosing one installs that
release with the same questions as any install. A withdrawn release is
refused, with the site's note. For a package the site has not reviewed, the
page says how many members asked for it to be offered, and "Ask on the
site" opens its page there. Mail addresses in license and
author text are not shown. "Readme" shows the package's README. Links open
in your browser. Pictures are loaded only when you check "Show pictures",
and only from https addresses. A picture the catalog site keeps itself is
read from that site. "Tested with" lists the build reports, one row per
environment, with the rows that match your installation in bold.

Where a package installs is chosen on the install button. The arrow beside
it lists every Lazarus build and compiler that was found, and lets you add
a build by its folder or from an `fpcupdeluxe.ini`, look again, or manage
the list. "Install" downloads the package and adds its link, so your
projects can use its units. "Install and compile" also compiles it, to show
whether it builds with yours. "Install into the IDE..." adds design-time
packages and rebuilds that IDE after you confirm, so their components show
on the palette. For a package with parts for the form designer that button
comes first and in bold, and a line under the buttons says why. For a compiler alone the
button reads "Add to compiler paths". The last item of the arrow's menu,
"Install from a file, folder or address...", installs a zip file, a folder
or the address of a zip that no catalog lists. The dialog says that nobody
checked it. When the source holds several package files you tick the ones
to install.

The "Installed" tab lists what the chosen installation has, with "Update",
"Update all", "Remove" and "Send build reports". Badges mark a package that
was withdrawn, is no longer on its site, is held, or came from outside the
catalog ("unlisted"). "Hold" keeps a package at its release, and "Update
all" skips it until you press "Release hold". "Roll back" links the release
an update replaced while that release is still on disk. "Clean up..." shows
what nothing uses any more and how much space it takes, and removes it only
after you press "Remove".

After a refresh a notice names every installed package its site withdrew or
no longer offers. "Show" goes to it, and "Update" installs the release the
site offers now.

The heading of the "Installed" tab names the installation it shows, and
"Change" beside it switches to another. Under the list are "Save
portfolio..." and "Install from a portfolio...". A portfolio is the list of
packages you hold, with their exact versions, in a file. See "Portfolios"
below. Saving shows the list first. Installing shows, for the installation
on its button, how each package of the file stands: whether it is known to
build there, and whether it is installed already. The arrow beside the
button chooses another installation, and the list is worked out again for
it. "Add to a portfolio file..." on a package's About page adds that one
package to a file. The last file is remembered.

If you publish a component yourself, "Publishing your own component?" in
the Sites dialog opens the directions on the catalog site.

"Sites..." holds the catalog sites, your API token for each, and the choice
whether installs are counted. After your first install from a catalog a
notice asks once: "Count this install for the package's popularity? Nothing
about you is sent or kept." Nothing is sent before you say yes. "Check
setup..." in the same dialog lists what the program found when it looked at
its folders, its sites and your installations, each line marked ok, warning
or problem, with a button that copies the list.

A question about something you pressed, such as installing a package the
site has not reviewed or removing one, takes the place of the row of
buttons it came from until you answer it. So does a failure. A question
is about the installation it was asked for: choosing another one, or
starting another step, withdraws it, and the log says so. The log at the
bottom has every step, every lazbuild command and lazbuild's own output as
it comes, a line each, colored by kind: errors red, warnings and questions
amber, results green, commands and downloads teal, compiler output gray with
its errors, warnings and hints in their colors. Copying from it gives plain
text. "Send log..." beside it sends the end of the log to a catalog site, so
the people who look after the catalog can see what went wrong: the dialog
shows the exact text first, with your home folder written as `~` (also
right after a compiler switch, as in `-Fu~/units`) and stored
tokens taken out, and you can cut anything from it. Your note and the line
about the system are cleaned the same way. The dialog names everything
else that goes with it: the program's name and version, the system line
(operating system, processor, window system and the chosen installation),
and your API token for that site when one is stored. What you cut stays
cut when you choose another site. After a step fails the window offers the
same, with a note filled in. "Don't ask again" stops the offer, and the
Sites dialog turns it back on.

Keys: F1 or "About" at the top right shows the version, the license and
where to report a fault. Ctrl+F puts the cursor in the search box, Escape clears it, and Down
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

This builds `bin/PasPackageBroker`. `lazbuild paspackagebroker.lpi` builds it as well;
it finds the three libraries the same way as `build.sh`.
`RELEASE=1 ./build-window.sh` uses the project's Release build mode:
optimized, without debug information, and stripped.
On macOS `./build-macos.sh` builds it for Cocoa and puts it into
`dist/PasPackageBroker.app`. The program links `paspackagebroker.res`, which
holds the pictures and the version and is kept in the repository, so a
compiler that cannot turn a `.rc` file into a resource (FPC 3.2.4 has no
`-FF`) still builds the window.
`build-window.sh` writes `paspackagebroker.rc`, the list of pictures and the
version, and compiles it into `paspackagebroker.res` again when something changed,
with the `fpcres` program (it reads `.rc` files in FPC 3.2.2 as well). It
looks for `fpcres` on PATH and beside `$FPC`; `FPCRES=/path/to/fpcres`
names one. Without one the script says so and builds with the
`paspackagebroker.res` that is there; with `RELEASE=1` it stops instead, so a
release never carries old pictures or an old version. `paspackagebroker.manifest` is the Windows
manifest listed there: themed controls and sharp text on dense screens. Run it after changing `VERSION` or a
picture in `images/` or `icons/`. `images/README.md` lists every picture
and where the window shows it. All but the version are optional: a picture
that is missing leaves its place empty. `icons/ppb.ico` is the icon Windows
shows for the program file, and `icons/ppb.png` is the icon of the window
and of the macOS bundle. The
window's file name is `WindowName` in `src/pccommon.pas`, where the
product and command names are too. The script stops when
`paspackagebroker.lpi` names another target.

## Commands

```sh
ppb site add https://example.org
ppb site add https://example.org --all
ppb site add https://example.org --key <base64 public key>
ppb site add http://192.168.1.20:8080 --allow-unsigned
ppb site list
ppb site remove https://example.org
ppb site token https://example.org <token>
ppb refresh
ppb search graphics units
ppb search --works --build my-build
ppb search json --untested
ppb search --category Networking
ppb search --all-kinds
ppb search --kind application
ppb show repo
ppb builds
ppb builds add --lazarus /path/to/lazarus --config /path/to/config --name "My build"
ppb builds add --fpcupdeluxe /path/to/fpcupdeluxe.ini
ppb builds remove "My build"
ppb list --build my-build
ppb install repo --build my-build --dry-run
ppb install repo --build my-build --dry-run --json
ppb install repo --lazarus /path/to/lazarus --config /path/to/config --compile
ppb install repo --build my-build --compile --allow-commands --report
ppb install repo --build my-build --install-ide
ppb install repo --build my-build --allow-unreviewed
ppb install repo --build my-build --allow-expired
ppb install repo --build my-build --replace-links
ppb install repo --build my-build --provider laz_synapse=github.com/owner/synapse
ppb install github.com/owner/repo --build my-build
ppb install repo --fpc
ppb install repo@v1.2.0 --build my-build
ppb install --from https://example.org/thing.zip --build my-build
ppb install --from ./thing.zip --package ThingPkg --allow-unlisted --fpc
ppb install --from ../some/folder --name Thing --fpc
ppb list --fpc
ppb versions repo
ppb which SynEdit
ppb outdated
ppb update repo
ppb update
ppb hold repo
ppb unhold repo
ppb rollback repo --build my-build
ppb remove repo --build my-build
ppb remove repo --fpc
ppb audit
ppb portfolio init
ppb portfolio add repo
ppb portfolio add repo@v1.2.0
ppb portfolio check --build my-build
ppb portfolio install --build my-build --compile
ppb portfolio save --build my-build --file mine.json
ppb portfolio install --file mine.json --build other-build
ppb clean --dry-run
ppb clean --all-versions
ppb doctor
ppb config count-installs off
ppb providers --build my-build
ppb providers forget laz_synapse --build my-build
ppb report
```

A catalog key, an entry name or a package name selects an entry, looked
for in that order: the key says exactly which entry, an entry's own name
comes next, and a package name last. When several entries answer to a
name, the command stops and lists them, each with its key, name, stars,
whether the site reviewed it and, when an installation is chosen, whether
it works with that one. Name the one you mean by its key
(`ppb install github.com/owner/repo`). When two sites use the same key,
put the site in front: a quoted
`"https://example.org|github.com/owner/repo"`.

### A package that several projects carry

Many projects keep a copy of a common package in their own repository, so
a required package can be offered by dozens of entries. A requirement is
met without a question only by a project the site has reviewed, by what
your Lazarus already links, or by a choice of your own. The install says
for every requirement where it comes from and whether that project is
reviewed:

```
Requirement laz_synapse: from synapse (github.com/owner/synapse), reviewed by its site; 46 other projects carry a copy. Chosen because the project is named for the package. Name another with --provider laz_synapse=<key>
```

When only projects the site has not reviewed carry it, nothing is taken
by itself. The window asks in place of the install buttons which project
to take; the command line stops and lists them. Each is listed with its
key, stars, whether it builds or fails with your installation, and
whether it is named for the package or carries a copy, the first in the
order below first:

```
Only projects their site has not reviewed carry laz_synapse, which myapp needs. Nothing was fetched or linked. The projects:
  github.com/owner/laz_synapse  laz_synapse  210 stars  not tested with this installation  named for the package  (first in the usual order)
  github.com/other/book-examples  book-examples  52 stars  builds with this installation  carries a copy
```

The answer, or a project named with `--provider <package>=<key>`, is kept
for that installation, so it is asked once. A project named later replaces
it. `ppb providers` lists what is kept for an installation, `ppb providers
forget <package>` takes one back, and in the window "Ask again" under the
requirement on the About page does the same. In an update the question
names the installation it is for, and the answer is kept for that one. `--provider` can be given more
than once. When only projects the site has not reviewed carry it,
`--allow-unreviewed` takes the first in the order and the log says which
and why. It allows projects that are not reviewed, nothing more: the
questions about a home below are not answered by it. The JSON plan lists each requirement under
`requirements`, those from the catalog under `provider_choices`, and the
open questions under `provider_questions`.

The order: a reviewed entry before one that is not, and an entry of the
same site as the package you asked for before one of another site. Then
never one whose build reports fail with your installation while another
works. Then the project that is named for the package (`synapse` for
`laz_synapse`: `laz`, `lazarus`, `pkg`, `package` and `dsgn` at either
end are set aside). Then the one with the most stars. Then one that works
with your installation before an untested one. Then the one with more
ratings, interest and installs.

A site can name the home of a package name: the project the package
belongs to (`homes` in its index, and `home` on each package file). A
requirement on a name with a home is met only from that home, whatever
other projects carry a copy, and the log says "Chosen because the site
names it the package's home". Your own choice, `--provider` or an answer
kept from before, still comes first. When the home is not in the index
you have (the whole index is not read, or the home has no release that
new), the copies are offered in the question above and none is taken by
itself. A home the site has not reviewed is asked about like any other
project, with the home as the only choice. A name the site decided has no
home (`nohome` in its index), and a name the site has not decided about
yet (in neither `homes` nor `nohome` of an index that names homes), is
never met by itself either: you choose the project, reviewed or not. An
index that names no homes at all is read as before, and its names are
chosen as described here. `ppb show` and the About page mark a package
file that is a copy and name its home ("a copy: its home is
github.com/owner/repo"), and a package name that several projects carry
finds its home.

An application is offered for a requirement only when no other project
carries it, and then it is always asked about, reviewed or not, with
"an application" beside it; `--allow-unreviewed` does not take it, only
an answer or `--provider` does. A project whose own requirements cannot be
met is not offered: the log names it with the reason, and the next one in
the order is offered first.

### A package your Lazarus already has

When a package to be linked has the same name as one your Lazarus already
links from a folder of your own, the install names it with its version and
path and asks whether the catalog's copy should take its place. The
default is no. `--yes` does not answer this, `--replace-links` does.
Without a yes that package stays as it is, counts as present for whatever
requires it, and the rest goes ahead. A package that ships with Lazarus is
never replaced. The JSON plan lists these as `replaces_link`, with the old
path and version. Installs from a portfolio, updates and `--from` installs
ask the same way. A link into this program's own packages folder is its
own and is replaced without a question, as in an update.

### What an install prints

First the plan: one line for each release (download, checksum and folder,
or that the release is on disk already), what was chosen and what is
asked. Then what happens: one line when a release was fetched and checked,
and each lazbuild command as it runs. `--dry-run` prints the plan and the
commands and does nothing. The line about sending a report appears once,
and only after a compile or an IDE install left a result.

`--compile` compiles packages without `--build-all`. `--install-ide` adds
design packages and rebuilds the chosen IDE after confirmation. `--yes`
skips that confirmation. `--widgetset <name>` is passed to lazbuild.
`--dry-run` prints planned actions and commands without fetching, writing
files, or running lazbuild. With `--json` an install dry run prints the
plan as data.

`site list`, `search`, `show`, `builds`, `list`, `outdated`, `versions`,
`which`, `audit`, `portfolio check`, `clean`, `doctor` and `config` accept
`--json`. Exit codes are 0 for success, 1 for a failed operation, and 2 for
bad usage. `audit`, `portfolio check` and `doctor` also exit 1 when they find
something, so a script can test them. Reading commands use the cached
index. Run `refresh` to check for newer releases before `outdated` or
`update`.

`site add <url> --all` asks that site for its whole index, including
entries the site has not reviewed. `search` and `show` mark those entries
with "(not reviewed)". `show` also prints the build results the site has
collected, one line per environment. `show` and the window say which
scanners looked at the archive and how many program files it holds. `search --json` and
`show --json` carry the site's `scans`, `programs` and `program_files`.
An entry the site has not reviewed and a project offered for a requirement
say "contains N program files" in the questions about them.

`search --works`, `--untested` and `--fails` list entries by what the site's
build reports say for the chosen build: a report counts when it was made
with the same Lazarus and FPC versions, and with the same system, processor
and widgetset where both sides name them. When no report has exactly those
versions, reports with the same major and minor versions are used and a
line says so. With one of these the search words may be left out.
`search --category <name>` lists the entries of one category, letter case
aside, and can be combined with words and with a tested filter. Categories
are shown in words, "Data controls" for the site's `DataControls`, and
either name is accepted. A category no entry has is answered with the list
of those there are.
`search` leaves out the entries the site calls applications.
`--all-kinds` takes them in, and `--kind <package|library|application|other|unknown>`
lists one kind only (`unknown` also takes the entries whose site does not
say). `show` finds an application by its name and prints its kind; a
package name finds an application only when no other project has a
package of that name. `--json` output carries the site's `kind`.
`ppb --version` prints the name and the version.

An entry of the index that cannot be used is left out and named with the
reason: one with control characters in its key, tag, package names or
dependency names, or without a commit and SHA-256 for its release. The rest
of the index is kept. A name that is not a folder name ("Synopse PDF") is
fine. The entry keeps its name and its files go into a folder made from it.

## Portfolios

A portfolio is the list of packages you hold, with their exact versions,
saved in a file. The file is called `ppb.json` unless you name another. It
records each package's catalog site, the exact release and the checksum of
its archive, so the same file always installs the same thing.

It is for three situations:

- A second Lazarus on your computer should have what the first one has.
- A new machine should be set up like the old one.
- A teammate or a build server should get exactly the packages one of
  your applications needs.

An installed package belongs to one Lazarus or to one FPC. A portfolio
belongs to no installation. It becomes installed packages when you install
it into one, and you can install the same portfolio into as many as you
like.

Before anything is installed you see how each package of the portfolio
stands with the installation you chose. The badges are those of the list:
"works with yours" when a build with the same Lazarus and FPC versions was
reported, "fails with yours" when a build was reported to fail there, and
"not tested with yours" when nobody has reported either. The catalog has
reports for the newest release of a package. When the portfolio names an
older one it says "this version not tested; newest works with yours". One
line sums it up: "7 packages: 5 work with Lazarus 4.0 (FPC 3.2.2), 1 not
tested, 1 fails." "Not tested" does not mean broken. It means nobody has
told the site yet.

In the window this is "Save portfolio..." and "Install from a portfolio..."
on the Installed tab, and "Add to a portfolio file..." on a package's page.
On the command line:

- `portfolio save` writes everything a build has from catalogs to the
  file. A file that is there is replaced. `--file -` prints it instead.
- `portfolio init` writes an empty file, and `portfolio add <name>` records
  the current release of an entry in it. `portfolio add <name>@<tag or
  commit>` records another release. What the entry requires from the
  catalog is recorded before it. A package name records only that package
  of its entry.
- `portfolio check` compares the file with what the build has, says for
  each package whether it is known to build there, and prints the summary
  line. It exits 1 when file and build are not in step: `missing`,
  `different` (another release is installed) or `withdrawn`.
- `portfolio install` prints the same summary and then installs exactly
  what the file lists, into the build named with `--build` or `--lazarus`,
  or with `--fpc`. It needs no index: each archive is fetched from the
  recorded address and checked against the recorded size and SHA-256.
  Whether a package is reviewed is taken from the current index, not from
  the file: one the index does not list as reviewed, and every package
  when there is no index, is asked about before anything is fetched, as in
  any install. `--allow-unreviewed` answers it, for a build server. The
  other questions and the rules for package files are those of any install. A
  release that the current index lists as withdrawn is refused.
  `--allow-withdrawn` installs it with a warning.

`--file <path>` names another file than `ppb.json` in the current folder
for all of them.

A short session, from one Lazarus to another:

```sh
ppb portfolio save --build "Lazarus 4.0"
# Wrote ppb.json
ppb portfolio check --build "Lazarus trunk"
# missing  repo v1.2.0 0123456789ab  works with yours  not installed
# 1 package: 1 works with Lazarus 5.99 (FPC 3.3.1).
# 1 of 1 not in step. Run: ppb portfolio install
ppb portfolio install --build "Lazarus trunk"
```

The file:

```json
{
  "format": 1,
  "packages": [
    {
      "name": "repo",
      "site": "https://example.org",
      "key": "github.com/owner/repo",
      "id": 12,
      "offered": true,
      "tag": "v1.2.0",
      "commit": "0123456789abcdef0123456789abcdef01234567",
      "released": "2026-10-29T12:15:39Z",
      "zip": "https://example.org/files/repo-v1.2.0.zip",
      "size": 48213,
      "sha256": "64 hexadecimal digits",
      "packages": [
        { "name": "RepoPkg", "file": "repopkg.lpk", "path": "src", "version": "1.2.0.0", "kind": 2 }
      ]
    }
  ]
}
```

`format` is 1. Each object of `packages` is one release: `site` and `key`
say which entry it is, `commit` is the full commit, `zip`, `size` and
`sha256` are the archive, and the inner `packages` are the package files
to link, in order, each with its `name`, its `file`, the folder `path`
inside the archive, its `version` and its `kind` (0 run and design time,
1 design time, 2 run time, 3 run time only). `offered` is false for an
entry its site had not reviewed when it was recorded: an install from the portfolio
asks about it like any install does. `id`, `tag` and `released` are for people and for
counting installs. Members the program does not know are ignored. The
releases are installed in the order of the file, so what a package
requires stands before it.

`show --json` and `search --json` give a package file's `home` (true or
false, absent when the site names no homes) and `home_key`, and a
release's `upstream` when the site names one.

## Withdrawn releases and removed entries

A site can withdraw a release that turned out broken or harmful, and can
stop offering an entry. Its index says so. After every `refresh`, what is
installed is compared with that. `refresh`, `list`, `outdated`, `install`
and `update` then print a warning that names the package, the site's note
and what to do. `audit` lists only these findings and exits 1 when there
is one. A withdrawn release is not installed: `install` refuses it and
names `versions` for another one. A removed entry keeps working and gets
no updates.

In `--json` output the same facts are in the rows: `withdrawn`,
`withdrawn_note` and `removed` in `list`, `installed_withdrawn` in
`outdated`, a `withdrawn` list in the install plan, and for `audit` one
object per finding with `kind`, `name`, `site`, `key`, `tag`, `commit`,
`note`, `when`, `folder` and `advice`.

## Versions, hold and rollback

`versions <name>` asks the site for the releases of an entry and lists
them newest first: tag, date, the first 12 digits of the commit, whether
it can be installed from the catalog, and whether it was withdrawn. A
release can be installed from the catalog only when the site has read its
archive and so knows its size and SHA-256.

`install <name>@<tag>` or `install <name>@<start of commit>` installs that
release. Everything an install checks is checked: the SHA-256, the archive,
the package files, the questions. Dependencies come from the catalog's
current releases.

`hold <name>` keeps `update` from moving an entry. `outdated` still lists
it, marked "(held)". `unhold <name>` lets it move again.

`update` keeps the release it replaced on disk. `rollback <name>` links
that release again, for the build named with `--build` or `--lazarus`, or
for compiler-only use with `--fpc`. The release that was in use is kept in
turn, so a second `rollback` goes forward again. One earlier release is
kept per build. When an update was ended halfway, `rollback` goes back to
the release that update was replacing. `clean --all-versions` removes these copies. After a
rollback, `hold` the entry or the next `update` moves it forward again.
Lazarus keeps its link to the newer release as well, because lazbuild
cannot remove a link: when Lazarus still opens the newer one, remove that
link in Package Links.

## Which package has a unit

`which <unit>` asks every configured site for the packages that hold a
unit with that name, or one that starts with it, and prints each with its
entry. Entries the site has not reviewed are marked. A site that cannot be
asked is named and the others are still asked.

## Packages from outside the catalog

`install --from <zip address | zip file | folder>` installs a package that
no catalog lists. The program says plainly that no catalog has checked it
and asks before it fetches anything. `--allow-unlisted` answers that
question. `--yes` does not.

- The SHA-256 of the zip, or of the folder's files, is computed and
  recorded. It also names the release, since there is no commit.
- A folder is copied into the packages folder, without `.git`, `.svn` and
  `.hg`. Links are left out. An archive that holds a link is refused and
  the link named: the package would be incomplete without what it points to.
- Every rule for archives and for package files applies, and the questions
  about build commands are asked as for any install.
- The package files are found by the program. When there are several, it
  asks which, or `--package <name>` names them (it can be given more than
  once). `--name <text>` names the entry. Without it the name of the zip
  or folder is used.
- What the package requires is not fetched, because no catalog says where
  that comes from. A line names each requirement the installation lacks.
- From then on it is listed (marked "from no catalog"), removed and rolled
  back like any other. Installing the same source again after it changed
  makes a new release and keeps the earlier one for a rollback.
  `outdated` and `update` skip it, and `portfolio save` leaves it out and
  says so.

## Counting installs

A catalog site can count how often a package is installed, as a measure of
popularity. After the first successful install from a catalog, the program
asks once: "Count this install for the package's popularity? Nothing about
you is sent or kept." The answer is remembered. `config count-installs on`,
`off` or `ask` changes it, and `config` shows it.

What is sent with a yes is one request to the site with the commit of the
release, with no token and nothing else about you. Nothing is sent without
a yes. Nothing is sent for `--from` installs, updates or rollbacks. With
the setting on `ask`, a run that is not at a terminal or prints `--json`
sends nothing and leaves the question open. A count that fails never fails
the install.

## Clean and doctor

`clean` removes what nothing needs any more and says how much space that
freed: release folders that no build uses and no rollback or hold needs,
downloads and folders left by an interrupted run, a lock whose program is
gone, cached indexes of sites that are no longer configured, and kept
answers of compilers that are gone. `--dry-run` only lists them.
`--all-versions` also removes the releases kept for a rollback. A release
that Lazarus still links to is kept.

`doctor` looks at the program's own state and prints one line for each
thing, starting with `ok`, `warning` or `problem`, and what to do about
it: the state folders and whether they can be written, the settings file
and who can read it, each site (whether it answers, whether its
certificate is accepted, how old the saved index is, its format), each
installation (where it was found, whether its versions are known, whether
lazbuild is there and the config folder can be written), locks, results
that were not sent, and anything installed that was withdrawn or removed.
It exits 1 when there is a problem. It runs nothing it finds, and asks
each site for its index with the saved tag, so a current index is not
downloaded again.

## What the questions cover, and what they do not

Installing a package means compiling code somebody else wrote. These
questions are asked before that happens. `--yes` answers none of them.

- A package your Lazarus already links from a folder of your own is not
  replaced without a yes. `--replace-links` answers yes.

- An entry the site has not reviewed, and a dependency that comes from
  another site than the package you asked for, are named before anything is
  downloaded. `--allow-unreviewed` answers yes. A dependency is looked for
  in the package's own site first.
- A requirement that only projects the site has not reviewed carry is not
  met by itself: you choose the project, once for each installation.
  `--provider` names it, `--allow-unreviewed` takes the first in the order.
  A requirement whose home is not in the index, that has no home, or whose
  home is not decided is not met by itself either; only `--provider` or an
  answer settles it.
- Nothing new is installed from an index past its expiry time.
  `--allow-expired` goes on with a warning.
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
  later, when one of your programs uses it, and runs its build commands then.
- The site decides which archive and which checksum the index names. The
  checksum proves the download is the file the site meant, not that the
  file is harmless.
- "Scanned by ClamAV on 19 Nov 2026: no known malware found" means the
  site ran that scanner over the archive on that day, with the signatures
  it had then, and it named nothing. It does not mean the code is harmless:
  a scanner knows only malware that was reported before, and source code
  that does harm when compiled or run is not malware to it. A release a
  scanner names is hidden by pascal.chat. "Not scanned yet" means the site
  has no result for that archive. "Program files" are files in the archive
  that a system can run or load as they are (.exe, .dll, .so, .bat,
  scripts and the like), counted by their names.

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

## Signed indexes

A catalog site signs its index with an Ed25519 key. `site add` asks the
site for its public key (`/catalog-key.pub`), prints the key's fingerprint
("SHA256:..." as ssh shows a key) and keeps it with the site's settings.
Compare the fingerprint with the one the site publishes. `--key <base64>`
gives the key beforehand, for a site whose key you have from elsewhere;
nothing is asked of the site then. In the window the Sites dialog shows
the fingerprint of a site you add and keeps the key when you press OK.
`site list` shows the fingerprint of each kept key.

An index is used only with the signature of the site's key. A site whose
key could not be read when it was added is asked for it again at the
next `refresh`; the key it serves is kept only when it signs the index
that comes with it, and only when no other program kept a key for the
site meanwhile. Until a key is kept, the site's index is not used, and a
saved copy of it is not used or sent as an ETag. A local or private
catalog without a key can be allowed with `site add <url>
--allow-unsigned`, or "Use without a signing key" in the Sites dialog: its
index is then read without a check, with a line that says so at every
refresh. The setting is off for a new site, and a kept key is always
checked.

Every index the site sends is checked against the kept key: the signature
comes in the `X-Catalog-Signature` header, or, for a static copy of a
site, in `catalog-index.json.sig?etag=<the index's ETag>`, the signature of
that revision. When the signature is missing or does not match, the new
index is refused, `refresh` says so and exits 1, and the saved index, which
was checked when it was saved, stays in use for installs. The other sites
are read as usual. An index may come compressed with gzip; it is unpacked
first, to at most 32 MB, and the signature is checked over the unpacked
bytes. The release lists the site sends for `versions`, `install
name@tag` and older releases carry the same signature, and nothing of one
is used without it. Archives are always checked against the SHA-256 of a
checked index or release list, so they can come from anywhere. The saved
copy keeps its signature too: a saved index changed on this computer is
not used, and the next refresh reads the whole index again.

An index carries the time it expires, and a signed index without a valid
one is refused. An index past that time is called stale in the log when it
is read or loaded, and it is still shown, but nothing new is installed
from it until a fresh one is read. A saved copy goes stale when the program
was not used for a while: the window then reads a new index when it starts,
and `ppb refresh` does it on the command line. An index that is still stale
right after a refresh means the site has not signed a newer one, or
something holds it back. `--allow-expired` (install, update, portfolio
install) goes on knowingly with a warning; `site add <url>
--allow-expired`, or "Install from its index after it has expired" in the
Sites dialog, keeps that for a site. Given again with `site add`, as
`--all` is, these settings are set as given. A key change is not taken by
itself: remove the site and add it again with the new key.

## Archives from the site or the code host

A site may keep copies of the archives it offers. The index's `zip` is
then the site's copy and `upstream` the code host's own address. The site's
copy is fetched first. When it answers 404 or cannot be reached, the
archive comes from the code host, and the log says so. The size and the
SHA-256 are checked the same way either way.

## Translations

The text of the engine, the command line and the window is in resource
strings (`src/pcstrings.pas`, `src/pcwstrings.pas`), and
`languages/paspackagebroker.pot` is the template for translations, with the
text of the forms as well. `./make-pot.sh` makes it again after a change.
The window reads `languages/paspackagebroker.<language>.po` beside the
program. The command line reads `languages/ppb.<language>.mo` beside it
(made from a `.po` file with `msgfmt`), the language taken from
`LANGUAGE`, `LC_ALL`, `LC_MESSAGES` or `LANG`. No translation ships yet.
The lists in three drop-down boxes of the window and the file type names of
its file dialogs are not translated yet.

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
by you only, and is never printed. On Linux and macOS that is the file's
mode. On Windows the file gets an access list with one rule, full access
for your own account, and takes nothing over from its folder. Without a
token nothing is sent. A result the site does not accept is kept for a
later `report`.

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
`%LOCALAPPDATA%\ppb`. On macOS they are in
`~/Library/Application Support/ppb` and `~/Library/Caches/ppb`. `--packages-root /path/to/packages` changes the
package destination for that invocation. Reuse it for later commands.
Archives are checked against their pinned size and SHA-256, then unpacked
under `<packages root>/<entry folder>/<first 12 commit digits>/`. The entry
folder is the entry's name with every character other than letters,
digits, dot, dash and underscore replaced by a dash. Each release has a
JSON manifest with its origin, its real name and its recorded users.
`update` links again only the packages a build was using.

A compiler-only install is not an FPC package install of the kind fppkg
and `fpmake.pp` make: it reads the Lazarus package files (`.lpk`) of a
release and adds their unit and include folders to a configuration file
of its own. Nothing is compiled by it; the compiler compiles those units
when a program uses them. Compiler-only installs write `fpc-units.cfg` under the packages root and
print the `#INCLUDE` line to add to your compiler configuration. Unit paths
use `-Fu` and include paths use `-Fi`. Target macros map to `$FPCCPU` and
`$FPCOS`. Paths with unmapped Lazarus macros are reported and omitted.
Packages that require LCL still need that dependency to be available.

Lazarus changes go through the selected build's lazbuild. Its command line
has no link-removal operation, and the program does not edit Lazarus files
itself. When a package remains linked or installed in the IDE, `remove`
retains the files and names the package and the steps in Lazarus: for one
in the IDE, Package, Install/Uninstall Packages..., select it in the
"Install" list, "Uninstall selection", then "Rebuild IDE"; for the link,
Package, Package Links..., tick it, "Delete selected". Run `remove` again
afterward. A package another project needs, which you linked yourself, is
never touched. The "Installed" tab marks a package that is in the IDE with
"in the IDE". Updates put
the new release beside the old one and keep the old one for a rollback
until `clean`. Removal does not automatically remove dependencies.

A lock prevents simultaneous package changes under the same packages root.
The lock records the process that made it. A lock whose process is gone is
taken over by the next run, and `clean` removes it. Settings, the site list
and kept results are changed under a second, short lock, so two copies
running at once do not lose each other's changes.

When an antivirus takes a file of a package away while it is unpacked or
right after, or Windows refuses to open or start a file because it holds a
virus (Windows errors 225 and 226; every unpacked file is opened once more
to let the scanner look at it), the install stops, what was unpacked
for it is deleted, nothing is linked, and the message names the file and
the package. A file that is held by another program for a moment is waited
for. A file that is gone or has another size without such an error stops
the install the same way, and the message says what happened and that an
antivirus may have done it. On Windows, Windows Security lists the finding under
Protection history. If PasPackageBroker or ppb itself is gone after an
install, look there too: it was most likely removed together with a
package's files.

Text from a site, an archive or a program that ran is printed with its
control characters shown as codes such as `\x1B`, on the command line and
in the window's log.

The signature check was tried against an index signed with OpenSSL's
Ed25519 as well as with CryptoLib4Pascal's.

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
FPC 3.2.4 on macOS builds the command line with the signature check.
The window was checked on Linux with GTK3 at normal and 150% text size, in
a light and a dark theme, against a catalog site on a local network.

License: 0BSD.

# Finding your way in the code

This page is for anyone who wants to fix or add something. The program is
about 20,000 lines of Free Pascal. You do not need to read all of it. Most
changes touch one or two units.

## Two programs, one engine

`ppb` is the command line. `PasPackageBroker` is the window. Both call the
same engine, the class `TBroker` in `src/pcengine.pas`. If you change what
an install does, change it in the engine and both programs get it. The
units whose names start with `pcw` belong to the window only. The engine
units use no LCL, so `ppb` builds with the compiler alone.

## The units, in reading order

| Unit | What it holds |
| --- | --- |
| `src/pccommon.pas` | Names and limits, folders, the state lock, safe paths, running another program |
| `src/pcindex.pas` | The catalog as the program sees it. Sites, fetching, the saved copy, parsing, homes, search |
| `src/pcsign.pas` | Checking a site's signature on its index |
| `src/pcbuilds.pas` | Finding Lazarus builds and compilers, and what packages each one already has |
| `src/pcresolve.pas` | Which project meets each requirement, and the order to install in |
| `src/pcstore.pas` | Downloads, checksum, safe unpacking, what is installed where |
| `src/pcengine.pas` | Install, update, remove, hold, rollback. It asks the questions and holds the lock |
| `src/pcreport.pas` | "Tested with" results and sending a build report |
| `src/pcportfolio.pas` | Portfolio files |
| `src/pccare.pas` | `clean` and `doctor` |
| `src/ppb.lpr` | The command line. Options in, engine calls, text or JSON out |
| `src/pcwworker.pas` | The window's background jobs. Each job gets its own engine |
| `src/pcwmain.pas` | The main window. Lists, the detail pane, questions shown in place of the buttons |
| `src/pcwlook.pas` | Colors and drawing helpers the window units share |
| `src/pcwtheme.pas` | Light, dark or the system's colors (GTK3 for now) |
| `src/pcwsites.pas` and the other `pcw` units | One dialog each |
| `src/pcstrings.pas`, `src/pcwstrings.pas` | Every text a person reads, as resource strings |

## Three things to know before you change something

1. **An install is a chain of separate steps.** Resolve what is needed,
   ask what must be asked, download, check the SHA-256, unpack, then tell
   Lazarus. Each step has its own check. Please do not merge two steps to
   make the code shorter. The checks are the point.
2. **Who owns an object.** The catalog owns its entries and packages. A
   plan only borrows them. In the window a job owns what it returns until
   `JobDone` takes it. The worker thread never touches the window's
   catalog.
3. **Text goes in the string units.** Anything a person reads is a
   resource string in `pcstrings.pas` or `pcwstrings.pas`. Run
   `./make-pot.sh` after you add one so translators get it.

## Where a change usually goes

| You want to change | Look in |
| --- | --- |
| What a command prints or accepts | `src/ppb.lpr` |
| Which project is picked for a requirement | `Resolve` in `src/pcresolve.pas` |
| What is trusted from a site | `Refresh` in `src/pcindex.pas` and `src/pcsign.pas` |
| How Lazarus builds are found | `src/pcbuilds.pas` |
| How something looks in the window | `src/pcwmain.pas` and `src/pcwlook.pas` |

## Building

`./build.sh` builds `ppb`. `./build-window.sh` builds the window. The
README says what each one needs.

## Code style

Keep to what is there. Two spaces, `begin` on its own line, comments that
say why. The source is formatted with the JEDI Code Format that ships with
Lazarus. Small changes are easier to take than big ones.

## Good first changes

- A clearer message. They are all in the two string units.
- A translation. See "Translations" in the README.
- A Lazarus or FPC layout the program does not find yet (`src/pcbuilds.pas`).
- Anything in the detail pane that reads badly at your screen size.

## The hard parts

Be careful in these. Ask before a large change.

- `Resolve` in `src/pcresolve.pas`. It tries a candidate and backs out when it does not fit.
- `Refresh` and `Parse` in `src/pcindex.pas`. A wrong turn here decides what gets trusted.
- `JobDone` and `DrawAbout` in `src/pcwmain.pas`. They are long.

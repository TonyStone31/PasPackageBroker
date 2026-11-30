<img src="images/header-144.png" alt="The broker at his desk" align="right" width="144">

# PasPackageBroker

**A package manager for the Lazarus and Free Pascal you already have.**

PasPackageBroker finds the Lazarus builds and compilers on your computer,
shows a catalog of packages with who has built each one and on what, and
installs the one you pick through that Lazarus's own `lazbuild`. It is a
window, `PasPackageBroker`, and a command line, `ppb`, on Linux, Windows
and macOS.

![Searching the catalog, reading a README and the build reports](images/demo-browse-linux.webp)

## Why use it

- **It works with what is installed.** It finds Lazarus from the installer,
  from fpcupdeluxe, from your distribution, or from a folder you name, and
  keeps several builds apart. It does not bring a Lazarus of its own.
- **You see whether a package builds before you take it.** Every package
  lists build reports by Lazarus version, FPC version, system and
  widgetset, and the list can show only what works with yours.
- **Requirements are fetched with it.** A package that needs another gets
  it from the catalog, in the right order.
- **One program for every build.** Install a package into Lazarus 4.x and
  into trunk, or only add its units to a compiler's search path when you
  do not use Lazarus at all.
- **It can be undone.** Remove, hold a package at its release, roll back
  an update, and clean up what nothing uses any more.
- **The same setup again.** A portfolio file lists your packages with their
  exact versions, to set up another Lazarus, another machine or a teammate
  the same way.

![Installing a package into a chosen Lazarus and removing it again](images/demo-install-linux.webp)

## Safety

- The catalog index is signed, and the program refuses one whose signature
  does not match the key it kept for that site.
- Every download is pinned to a commit and checked against its SHA-256
  before anything is unpacked.
- A package file that names commands to run, a compiler of its own or
  build macros is shown to you first and waits for your answer.
- Packages a site has not reviewed are left out until you ask for them.
- It adds packages with Lazarus's own tools and never writes Lazarus's
  settings files itself. Rebuilding the IDE always asks first.

## Get it

Download the zip for your system from the
[latest release](https://github.com/TonyStone31/PasPackageBroker/releases/latest),
unpack it and run it. Nothing is installed and nothing else is needed.
`FIRST-RUN.txt` in the zip has the first steps: the programs are not
signed, so Windows and macOS ask before the first start.

On the first start press **Add the pascal.chat catalog**, pick a package,
and choose where it goes on the install button.

<details>
<summary>The same on macOS</summary>

![Installing and removing a package on macOS](images/demo-install-macos.webp)

</details>

## The command line

`ppb` does everything the window does, with plain text or JSON output, so
it also runs in scripts and CI.

```sh
ppb site add https://pascal.chat
ppb search json --works
ppb show hotkeybox
ppb install hotkeybox --build my-build --compile
ppb which SynEdit
ppb outdated
ppb portfolio save
```

## More

- [MANUAL.md](MANUAL.md): every part of the window, every command, how
  builds are found, signed indexes, portfolios, and how to build from
  source.
- [CONTRIBUTING.md](CONTRIBUTING.md): a short map of the code.
- Faults and wishes: [open an issue](https://github.com/TonyStone31/PasPackageBroker/issues).

License: 0BSD. The signature check is compiled from CryptoLib4Pascal,
HashLib4Pascal and SimpleBaseLib4Pascal by Ugochukwu Mmaduekwe (MIT).

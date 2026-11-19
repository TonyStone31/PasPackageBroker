#!/usr/bin/env bash
# Builds the window program. The command line program is built by build.sh.
set -euo pipefail
cd "$(dirname "$0")"
LAZBUILD=${LAZBUILD:-lazbuild}
name=$(sed -n "s/^  WindowName = '\([^']*\)';/\1/p" src/pcCommon.pas)
[[ -n "$name" ]]
if ! grep -q "<Target><Filename Value=\"bin/$name\"/></Target>" paspackagebroker.lpi; then
  echo "src/pcCommon.pas names the program $name, but the target in paspackagebroker.lpi differs." >&2
  exit 1
fi

# The resource list: the version, the pictures that must exist, and the
# optional ones that are present.
list=$(
  echo 'PCWVERSION RCDATA "VERSION"'
  echo 'PCWMASCOT144 RCDATA "images/mascot-144.png"'
  echo 'PCWMASCOT288 RCDATA "images/mascot-288.png"'
  # The window icon: companion.png, else the largest companion-<size>.png.
  icon=icons/companion.png
  if [[ ! -f $icon ]]; then
    icon=$(ls icons/companion-*.png 2>/dev/null | sort -t- -k2 -n | tail -n 1)
  fi
  echo "PCWICON RCDATA \"$icon\""
  # The icon Windows shows for the program file.
  if [[ -f icons/companion.ico ]]; then
    echo 'MAINICON ICON "icons/companion.ico"'
  fi
  # Windows reads this for themed controls and for scaling on dense screens.
  echo '1 24 "paspackagebroker.manifest"'
  for picture in empty building installed; do
    # Upper case with tr: the bash of macOS has no ${name^^}.
    upper=$(printf '%s' "$picture" | tr '[:lower:]' '[:upper:]')
    if [[ -f images/$picture-96.png ]]; then
      echo "PCW${upper} RCDATA \"images/$picture-96.png\""
    fi
    if [[ -f images/$picture-192.png ]]; then
      echo "PCW${upper}192 RCDATA \"images/$picture-192.png\""
    fi
  done
)
if [[ ! -f paspackagebroker.rc || "$list" != "$(cat paspackagebroker.rc)" ]]; then
  printf '%s\n' "$list" > paspackagebroker.rc
fi

# The program links paspackagebroker.res, the compiled form of that list.  It is
# kept in the repository, so a stock FPC 3.2 builds the window as it is.
# The resource compiler that reads a .rc file came with FPC 3.3.1: when
# one is here, paspackagebroker.res is made again after a change.
stale=
if [[ ! -f paspackagebroker.res || paspackagebroker.rc -nt paspackagebroker.res ]]; then
  stale=yes
else
  for file in paspackagebroker.manifest VERSION images/*.png icons/*.png icons/*.ico; do
    if [[ "$file" -nt paspackagebroker.res ]]; then
      stale=yes
      break
    fi
  done
fi
if [[ -n "$stale" ]]; then
  fpcres=${FPCRES:-$(command -v fpcres || true)}
  if [[ -z "$fpcres" && -n "${FPC:-}" && -x "$(dirname "$FPC")/fpcres" ]]; then
    fpcres=$(dirname "$FPC")/fpcres
  fi
  if [[ -n "$fpcres" ]] && "$fpcres" -of res -o paspackagebroker.res.new paspackagebroker.rc 2>/dev/null; then
    mv paspackagebroker.res.new paspackagebroker.res
  else
    find . -maxdepth 1 -name paspackagebroker.res.new -delete
    if [[ ! -f paspackagebroker.res ]]; then
      echo "paspackagebroker.res is missing and no fpcres that reads paspackagebroker.rc was found (it comes with FPC 3.3.1). Set FPCRES." >&2
      exit 1
    fi
    echo "Note: a picture, VERSION or the list changed, and no fpcres that reads paspackagebroker.rc was found (it comes with FPC 3.3.1)." >&2
    echo "The program is built with the paspackagebroker.res that is here. Set FPCRES to make it again." >&2
  fi
fi

# lazbuild does not look at the pictures. Compile the program again when
# one of them is newer than the last build.
if [[ -e bin/$name && -d lib ]]; then
  for file in paspackagebroker.res paspackagebroker.rc paspackagebroker.manifest VERSION images/*.png icons/*.png icons/*.ico; do
    if [[ "$file" -nt "bin/$name" ]]; then
      find lib -name 'paspackagebroker.compiled' -delete
      break
    fi
  done
fi
mkdir -p bin
"$LAZBUILD" "$@" paspackagebroker.lpi

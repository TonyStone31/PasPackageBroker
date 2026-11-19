#!/usr/bin/env bash
# Builds the window program. The command line program is built by build.sh.
set -euo pipefail
cd "$(dirname "$0")"
LAZBUILD=${LAZBUILD:-lazbuild}
command_name=$(sed -n "s/^  CommandName = '\([^']*\)';/\1/p" src/pcCommon.pas)
suffix=$(sed -n "s/^  WindowSuffix = '\([^']*\)';/\1/p" src/pcCommon.pas)
[[ -n "$command_name" && -n "$suffix" ]]
name=$command_name$suffix
if ! grep -q "<Target><Filename Value=\"bin/$name\"/></Target>" companion.lpi; then
  echo "src/pcCommon.pas names the program $name, but the target in companion.lpi differs." >&2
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
  echo '1 24 "companion.manifest"'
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
if [[ ! -f companion.rc || "$list" != "$(cat companion.rc)" ]]; then
  printf '%s\n' "$list" > companion.rc
fi

# The program links companion.res, the compiled form of that list.  It is
# kept in the repository, so a stock FPC 3.2 builds the window as it is.
# The resource compiler that reads a .rc file came with FPC 3.3.1: when
# one is here, companion.res is made again after a change.
stale=
if [[ ! -f companion.res || companion.rc -nt companion.res ]]; then
  stale=yes
else
  for file in companion.manifest VERSION images/*.png icons/*.png icons/*.ico; do
    if [[ "$file" -nt companion.res ]]; then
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
  if [[ -n "$fpcres" ]] && "$fpcres" -of res -o companion.res.new companion.rc 2>/dev/null; then
    mv companion.res.new companion.res
  else
    find . -maxdepth 1 -name companion.res.new -delete
    if [[ ! -f companion.res ]]; then
      echo "companion.res is missing and no fpcres that reads companion.rc was found (it comes with FPC 3.3.1). Set FPCRES." >&2
      exit 1
    fi
    echo "Note: a picture, VERSION or the list changed, and no fpcres that reads companion.rc was found (it comes with FPC 3.3.1)." >&2
    echo "The program is built with the companion.res that is here. Set FPCRES to make it again." >&2
  fi
fi

# lazbuild does not look at the pictures. Compile the program again when
# one of them is newer than the last build.
if [[ -e bin/$name && -d lib ]]; then
  for file in companion.res companion.rc companion.manifest VERSION images/*.png icons/*.png icons/*.ico; do
    if [[ "$file" -nt "bin/$name" ]]; then
      find lib -name 'companion.compiled' -delete
      break
    fi
  done
fi
mkdir -p bin
"$LAZBUILD" "$@" companion.lpi

#!/usr/bin/env bash
# PasPackageBroker.  Copyright (C) 2026 Tony Stone.  SPDX-License-Identifier: 0BSD
# Builds the window program. The command line program is built by build.sh.
set -euo pipefail
cd "$(dirname "$0")"
LAZBUILD=${LAZBUILD:-lazbuild}
name=$(sed -n "s/^  WindowName = '\([^']*\)';/\1/p" src/pccommon.pas)
[[ -n "$name" ]]
if ! grep -q "<Target><Filename Value=\"bin/$name\"/></Target>" paspackagebroker.lpi; then
  echo "src/pccommon.pas names the program $name, but the target in paspackagebroker.lpi differs." >&2
  exit 1
fi

# The resource list: the version, the pictures that must exist, and the
# optional ones that are present.
list=$(
  echo 'PCWVERSION RCDATA "VERSION"'
  # The broker at the desk, in the window's header.
  echo 'PCWHEADER RCDATA "images/header-144.png"'
  echo 'PCWHEADER2 RCDATA "images/header-288.png"'
  # The window icon: ppb.png, else the largest ppb-<size>.png.
  icon=icons/ppb.png
  if [[ ! -f $icon ]]; then
    icon=$(ls icons/ppb-*.png 2>/dev/null | sort -t- -k2 -n | tail -n 1)
  fi
  echo "PCWICON RCDATA \"$icon\""
  # The icon Windows shows for the program file.
  if [[ -f icons/ppb.ico ]]; then
    echo 'MAINICON ICON "icons/ppb.ico"'
  fi
  # Windows reads this for themed controls and for scaling on dense screens.
  echo '1 24 "paspackagebroker.manifest"'
  # The optional pictures, each in a size for normal and for dense
  # screens.  images/README.md says where each is shown.
  for picture in offer:144:288 move:144:288 courier:144:288 empty:96:192 building:96:192 installed:96:192 \
    courier-empty:96:192 courier-building:96:192 courier-installed:96:192; do
    file=${picture%%:*}
    sizes=${picture#*:}
    # Upper case with tr: the bash of macOS has no ${name^^}.
    upper=$(printf '%s' "$file" | tr -d '-' | tr '[:lower:]' '[:upper:]')
    if [[ -f images/$file-${sizes%%:*}.png ]]; then
      echo "PCW${upper} RCDATA \"images/$file-${sizes%%:*}.png\""
    fi
    if [[ -f images/$file-${sizes##*:}.png ]]; then
      echo "PCW${upper}2 RCDATA \"images/$file-${sizes##*:}.png\""
    fi
  done
)
if [[ ! -f paspackagebroker.rc || "$list" != "$(cat paspackagebroker.rc)" ]]; then
  printf '%s\n' "$list" > paspackagebroker.rc
fi

# The program links paspackagebroker.res, the compiled form of that list.  It is
# kept in the repository, so a compiler that cannot turn a .rc file into a
# resource itself (FPC 3.2.4 has no -FF) builds the window as it is.  fpcres
# reads .rc files (FPC 3.2.2 has that too): when one is found,
# paspackagebroker.res is made again after a change.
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
      echo "paspackagebroker.res is missing and no fpcres was found on PATH or beside \$FPC. Set FPCRES." >&2
      exit 1
    fi
    # A release never carries old pictures or an old version.
    if [[ -n "${RELEASE:-}" ]]; then
      echo "A picture, VERSION or the list changed, and no fpcres was found to make paspackagebroker.res again. Set FPCRES." >&2
      exit 1
    fi
    echo "Note: a picture, VERSION or the list changed, and no fpcres was found on PATH or beside \$FPC." >&2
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
# RELEASE=1 builds for publishing: optimized, without debug information, stripped.
mode=()
if [[ -n "${RELEASE:-}" ]]; then
  mode=(--build-mode=Release)
fi
"$LAZBUILD" ${mode[@]+"${mode[@]}"} "$@" paspackagebroker.lpi

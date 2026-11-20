#!/usr/bin/env bash
# PasPackageBroker.  Copyright (C) 2026 Tony Stone.  SPDX-License-Identifier: 0BSD
set -euo pipefail
cd "$(dirname "$0")"
compiler=${FPC:-fpc}
command_name=$(sed -n "s/^  CommandName = '\([^']*\)';/\1/p" src/pccommon.pas)
[[ -n "$command_name" ]]
mkdir -p bin lib
# The index signature check uses CryptoLib4Pascal, which needs HashLib4Pascal
# and SimpleBaseLib4Pascal.  Each is looked for beside this folder, or where
# its variable says.  All their folders are searched; the compiler takes
# only the units the check uses.
search=lib/libraries.cfg
: > "$search"
for library in CryptoLib4Pascal:CRYPTOLIB4PASCAL:CryptoLib HashLib4Pascal:HASHLIB4PASCAL:HashLib SimpleBaseLib4Pascal:SIMPLEBASELIB4PASCAL:SimpleBaseLib; do
  IFS=: read -r name variable inner <<< "$library"
  folder=${!variable:-../$name}
  if [[ ! -d $folder/$inner/src ]]; then
    echo "$name was not found in $folder. Clone it there, or set $variable to its folder." >&2
    exit 1
  fi
  src=$folder/$inner/src
  printf -- '-Fi%s\n' "$src/Include" "$src/Packages/FPC" >> "$search"
  find "$src" -type d -not -path "$src/Packages*" -not -path "$src/Include*" | sed 's/^/-Fu/' >> "$search"
done
"$compiler" -Mobjfpc -Sh -O2 -g -gl -Fu./src -FU./lib -FE./bin "@$search" "-o$command_name" "$@" src/ppb.lpr

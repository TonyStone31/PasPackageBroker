#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
compiler=${FPC:-fpc}
command_name=$(sed -n "s/^  CommandName = '\([^']*\)';/\1/p" src/pcCommon.pas)
[[ -n "$command_name" ]]
mkdir -p bin lib
"$compiler" -Mobjfpc -Sh -O2 -g -gl -Fu./src -FU./lib -FE./bin "-o$command_name" "$@" src/paspkg.lpr

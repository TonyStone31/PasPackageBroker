#!/usr/bin/env bash
# PasPackageBroker.  Copyright (C) 2026 Tony Stone.  SPDX-License-Identifier: 0BSD
# Makes languages/paspackagebroker.pot, the template for translations: the
# resource strings of src/pcstrings.pas and src/pcwstrings.pas, and the text
# of the forms in src/*.lfm, named the way Lazarus names them.
set -euo pipefail
cd "$(dirname "$0")"
compiler=${FPC:-fpc}
work=$(mktemp -d)
trap 'find "$work" -delete' EXIT

# The compiler writes each unit's resource strings to a .rsj file.
for unit in src/pcstrings.pas src/pcwstrings.pas; do
  "$compiler" -Mobjfpc -Sh "-FU$work" "$unit" > "$work/compile.log" || { cat "$work/compile.log" >&2; exit 1; }
done

# Text as a PO file writes it, from the bytes of the text.
escape_bytes() {
  local out='' byte oct char
  for byte in "$@"; do
    case $byte in
      92) out+='\\' ;;
      34) out+='\"' ;;
      10) out+='\n' ;;
      9) out+='\t' ;;
      13) out+='\r' ;;
      *)
        printf -v oct '%03o' "$byte"
        printf -v char "\\$oct"
        out+=$char
        ;;
    esac
  done
  printf '%s' "$out"
}

# A code point as UTF-8 bytes, in decimal.
utf8_bytes() {
  local c=$1
  if ((c < 128)); then echo "$c"
  elif ((c < 2048)); then echo "$((192 | c >> 6)) $((128 | (c & 63)))"
  elif ((c < 65536)); then echo "$((224 | c >> 12)) $((128 | (c >> 6 & 63))) $((128 | (c & 63)))"
  else echo "$((240 | c >> 18)) $((128 | (c >> 12 & 63))) $((128 | (c >> 6 & 63))) $((128 | (c & 63)))"
  fi
}

# The text of an lfm string value: 'quoted' parts with '' for a quote,
# #nnn for a character by its number, joined by +.
lfm_value() {
  local rest=$1 out='' part code
  while [[ -n $rest ]]; do
    case $rest in
      "'"*)
        rest=${rest:1}
        part=''
        while true; do
          if [[ $rest == "''"* ]]; then part+="'"; rest=${rest:2}
          elif [[ $rest == "'"* ]]; then rest=${rest:1}; break
          elif [[ -z $rest ]]; then break
          else part+=${rest:0:1}; rest=${rest:1}
          fi
        done
        out+=$part
        ;;
      '#'*)
        [[ $rest =~ ^#([0-9]+) ]]
        code=${BASH_REMATCH[1]}
        rest=${rest:$((${#code} + 1))}
        local b oct char
        for b in $(utf8_bytes "$code"); do
          printf -v oct '%03o' "$b"
          printf -v char "\\$oct"
          out+=$char
        done
        ;;
      *) rest=${rest:1} ;;
    esac
  done
  printf '%s' "$out"
}

# Text as a PO file writes it, from the text itself.
escape_text() {
  local s=$1
  s=${s//\\/\\\\}
  s=${s//\"/\\\"}
  s=${s//$'\n'/\\n}
  s=${s//$'\t'/\\t}
  s=${s//$'\r'/\\r}
  printf '%s' "$s"
}

entries=$work/entries
: > "$entries"

# The resource strings: one line of the .rsj file each.
for rsj in "$work/pcstrings.rsj" "$work/pcwstrings.rsj"; do
  while IFS= read -r line; do
    [[ $line =~ \"name\":\"([^\"]+)\",\"sourcebytes\":\[([0-9,]*)\] ]] || continue
    name=${BASH_REMATCH[1]}
    bytes=${BASH_REMATCH[2]//,/ }
    # shellcheck disable=SC2086
    printf '%s\t%s\n' "$name" "$(escape_bytes $bytes)" >> "$entries"
  done < "$rsj"
done

# The forms: the properties LCLTranslator translates, named form class,
# component, collection item and property, in lower case.
for lfm in src/*.lfm; do
  form=''
  stack=()
  collection=''
  path=()
  value=''
  property=''
  while IFS= read -r line || [[ -n $line ]]; do
    trimmed=${line#"${line%%[![:space:]]*}"}
    # A value continued on the next line.
    if [[ -n $property ]]; then
      if [[ $trimmed == '+ '* || $trimmed == "'"* || $trimmed == '#'* ]]; then
        value+=" ${trimmed#+ }"
        continue
      fi
      text=$(lfm_value "$value")
      if [[ -n $text && ! ($property == caption && $text == '-') ]]; then
        name=$(IFS=.; echo "${path[*]}.$property")
        printf '%s\t%s\n' "${name,,}" "$(escape_text "$text")" >> "$entries"
      fi
      property=''
    fi
    if [[ $trimmed =~ ^(object|inherited|inline)\ ([A-Za-z0-9_]+):\ ([A-Za-z0-9_]+) ]]; then
      # The form is named by its class, each component by its name.
      if [[ -z $form ]]; then
        form=${BASH_REMATCH[3]}
        path=("$form")
      else
        path=("$form" "${BASH_REMATCH[2]}")
      fi
      stack+=("${path[*]}")
    elif [[ $trimmed =~ ^([A-Za-z0-9_.]+)\ =\ \<$ ]]; then
      collection=${BASH_REMATCH[1]}
      items=-1
      base=("${path[@]}")
    elif [[ $trimmed == item ]]; then
      items=$((items + 1))
      path=("${base[@]}" "$collection[$items]")
    elif [[ $trimmed == 'end>' ]]; then
      path=("${base[@]}")
    elif [[ $trimmed == end ]]; then
      if [[ -n ${collection:-} && ${#path[@]} -gt ${#base[@]} && ${path[-1]} == "$collection["* ]]; then
        path=("${base[@]}")
      else
        unset 'stack[-1]'
        if ((${#stack[@]} > 0)); then read -r -a path <<< "${stack[-1]}"; else path=(); fi
        collection=''
      fi
    elif [[ $trimmed =~ ^(Caption|Hint|TextHint|Title|Title\.Caption)\ =\ (.*)$ ]]; then
      property=${BASH_REMATCH[1],,}
      value=${BASH_REMATCH[2]}
    fi
  done < "$lfm"
done

mkdir -p languages
pot=languages/paspackagebroker.pot
{
  printf 'msgid ""\nmsgstr "Content-Type: text/plain; charset=UTF-8"\n'
  # Text that occurs more than once gets its name as context, as Lazarus writes it.
  LC_ALL=C sort -t $'\t' -k1,1 "$entries" | awk -F '\t' '
    { name[NR] = $1; text[NR] = $2; count[$2]++ }
    END {
      for (i = 1; i <= NR; i++) {
        printf "\n#: %s\n", name[i]
        if (text[i] ~ /%(-?[0-9]*:)?-?[0-9]*(\.[0-9]+)?[dsuxefgnmp]/) print "#, object-pascal-format"
        if (count[text[i]] > 1) printf "msgctxt \"%s\"\n", name[i]
        rest = text[i]
        if (index(rest, "\\n") > 0 && index(rest, "\\n") < length(rest) - 1) {
          print "msgid \"\""
          while ((p = index(rest, "\\n")) > 0 && p < length(rest) - 1) {
            printf "\"%s\"\n", substr(rest, 1, p + 1)
            rest = substr(rest, p + 2)
          }
          printf "\"%s\"\n", rest
        } else
          printf "msgid \"%s\"\n", rest
        print "msgstr \"\""
      }
    }'
} > "$pot.new"
mv "$pot.new" "$pot"
echo "Wrote $pot: $(grep -c '^#: ' "$pot") strings."

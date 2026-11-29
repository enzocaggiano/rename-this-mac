#!/bin/zsh
# Tests for rename-mac's logic. None of these change this Mac's names.
# Run: zsh test-rename-mac.zsh

export RENAME_MAC_LIB=1
export RENAME_MAC_HOME=$(mktemp -d -t rename-mac-test)
source "${0:A:h}/rename-mac.command"

pass=0 fail=0
check() {  # check LABEL EXPECTED ACTUAL
  if [[ $2 == "$3" ]]; then pass=$((pass+1)); print -r -- "  ok    $1"
  else fail=$((fail+1)); print -r -- "  FAIL  $1"; print -r -- "        expected: $2"; print -r -- "        actual:   $3"; fi
}

print "Name cleaning"
check "apostrophe removed, spaces kept"   $'Sams Mac mini\tSams-Mac-mini\t'          "$(rm_derive "Sam's Mac mini")"
check "curly apostrophe and emoji"        $'Zoes Lab\tZoes-Lab\t'                    "$(rm_derive "Zoë’s 💻 Lab")"
check "accents stripped"                  $'Nino Alborg\tNino-Alborg\t'              "$(rm_derive "Niño Ålborg")"
check "short name unchanged"              $'Studio\tStudio\t'                        "$(rm_derive "Studio")"
check "hyphenated name unchanged"         $'Lab-0FXY\tLab-0FXY\t'                    "$(rm_derive "Lab-0FXY")"
check "extra spaces and hyphens"          $'Lab - 2\tLab-2\t'                         "$(rm_derive "  Lab  -  2 ")"
check "case kept (no all-caps)"           $'Quiet Otter\tQuiet-Otter\t'              "$(rm_derive "Quiet Otter")"
check "15 characters is allowed"          $'Studio Room 042\tStudio-Room-042\t'      "$(rm_derive "Studio Room 042")"
check "16 characters is refused"          "Windows file sharing allows 15 characters, and Studio-Room-0042 has 16. Shorten it so all four names match." "$(rm_derive "Studio Room 0042" | cut -f3)"
check "symbols only is refused"           "Enter a name with at least one letter or number." "$(rm_derive "💻💻" | cut -f3)"

print "Templates and presets"
RM_F_SERIAL=H7QX2C0FXY RM_F_MODEL="MacBook Air" RM_F_FIRST=Sam
check "model preset"           "Sam's MacBook Air" "$(rm_expand "$(rm_preset_template model)")"
check "reset preset"           "MacBook Air"       "$(rm_expand "$(rm_preset_template reset)")"
check "serial template"        "Lab-0FXY"          "$(rm_expand 'Lab-{serial4}')"
check "unknown token kept"     "Lab-{nope}"        "$(rm_expand "Lab-{nope}")"
rm_config_set preset.lab 'Lab-{n}'
check "custom preset listed"   "model reset lab"   "$(rm_preset_names | paste -sd ' ' -)"
check "custom preset with n"   "Lab-4"             "$(rm_expand "$(rm_preset_template lab)" 4)"
rm_config_set preset.lab 'Studio-{n}'
check "config value replaced"  "Studio-{n}"        "$(rm_config_get preset.lab)"
check "config keeps one line"  "1"                 "$(grep -c '^preset.lab=' "$RENAME_MAC_HOME/config")"

print "Default name"
RM_F_FIRST=Sam RM_F_MODEL="Mac mini"
check "default fits with model"  "Sam's Mac mini"   "$(rm_default_name)"
RM_F_MODEL="MacBook Air"
check "default falls back to Mac" "Sam's Mac"       "$(rm_default_name)"
RM_F_FIRST=Maximiliano
check "default falls back to model" "MacBook Air"   "$(rm_default_name)"

print "Random names"
r=$(rm_random)
check "random is two words"    "2"                "${#${=r}}"
check "random is valid"        ""                 "$(rm_derive "$r" | cut -f3)"

print "Argument parsing"
( rm_parse_args --preset lab 7 --dry-run; print -r -- "$RM_PRESET|$RM_PRESET_N|$RM_DRY" ) | read out
check "--preset lab 7 --dry-run" "lab|7|1" "$out"
( rm_parse_args Sam\'s MacBook Air; print -r -- "$RM_NAME" ) | read out
check "unquoted name words joined" "Sam's MacBook Air" "$out"
( rm_parse_args --host studio.local Studio --dry-run; print -r -- "${(j:|:)RM_FORWARD}" ) | read out
check "--host forwards the rest"   "Studio|--dry-run" "$out"
( rm_parse_args --batch f.csv --log; print -r -- "$RM_BATCH|$RM_LOG" ) | read out
check "--batch with --log"         "f.csv|1" "$out"

print "CSV and JSON"
check "csv quoting"            '"say ""hi"""'     "$(rm_csv 'say "hi"')"
check "json string escaping"   '"a\"b\\c"'        "$(rm_json_str 'a"b\c')"
RM_LOG_FILE="$RENAME_MAC_HOME/inv.csv"
rm_inventory_add "MacBook Air" "Studio-4" rename
check "inventory header"       "date,serial,model,old_name,new_name,action" "$(head -1 "$RM_LOG_FILE")"
check "inventory row"          '"H7QX2C0FXY","MacBook Air","MacBook Air","Studio-4","rename"' "$(tail -1 "$RM_LOG_FILE" | cut -d, -f2-)"

print "History"
rm_history_add "Mac mini" Mac-mini-2 "$RM_UNSET" Mac-mini-2 "Studio 4" Studio-4 Studio-4 Studio-4
last=$(tail -n 1 "$RM_HISTORY"); f=("${(@ps:\t:)last}")
check "history keeps 9 fields" "9" "${#f}"
check "history old Bonjour"    "Mac-mini-2" "$f[3]"
check "history unset HostName" "$RM_UNSET" "$f[4]"

print "Rename preview"
preview_context=$(
  rm_read_current() { RM_CUR=('Lab "Mac"' Lab-Bonjour "$RM_UNSET" OLD-SMB) }
  rm_gui_context 'New Mac' '' ''
)
check "window shows each current name in row order" 'Lab "Mac"|Lab-Bonjour.local|(not set)|OLD-SMB' \
  "$(osascript -l JavaScript -e 'function run(argv) { return JSON.parse(argv[0]).currentNames.join("|"); }' -- "$preview_context")"
check "unset Bonjour name has no suffix" "(not set)" "$(rm_display_name 2 "$RM_UNSET")"

print "Window actions"
window_result() (
  local auth=$1
  shift
  rm_read_current() { RM_CUR=("Old Mac" Old-Mac Old-Mac Old-Mac) }
  rm_apply_root() { return "$auth" }
  rm_main --window-action rename rename --no-clash-check --quiet "$@" -- "New Mac"
)
window_message() {
  osascript -l JavaScript -e 'function run(argv) { return JSON.parse(argv[0]).message; }' -- "$1"
}
out=$(window_result 130)
check "cancelled authorization returns a result to the window" 130 "$?"
check "cancellation is displayed" "Cancelled." "$(window_message "$out")"
out=$(window_result 12)
check "failed authorization returns an error to the window" 12 "$?"
check "window shows the helper error" 'The rename stopped with error 12 before finishing. Run rename-mac --show to see which names changed.' "$(window_message "$out")"
out=$(window_result 12 --dry-run)
check "the dry run returns to the window" 0 "$?"
check "window displays the dry-run result" "Dry run: nothing changed." "$(window_message "$out")"

print "Windows sharing name verification"
check_propagation() {
  local label=$1 write_status=$2 update_after=$3 expected_exit=$4 expected_wait=$5
  local action=${6:-rename} trace="$RM_HOME/wait.log"
  : > "$trace"
  (
    RM_HISTORY="$RM_HOME/verify-history.tsv"
    : > "$RM_HISTORY"
    local -a current=("Old Mac" Old-Mac Old-Mac Old-Mac)
    local pending elapsed=0
    rm_read_current() { RM_CUR=("${current[@]}") }
    rm_apply_root() {
      current=("$1" "$2" "$3" "${current[4]}")
      pending=$4
      (( update_after == 0 )) && current[4]=$pending
      return $write_status
    }
    sleep() {
      (( elapsed += $1 ))
      print -r -- "$elapsed" > "$trace"
      (( elapsed > 10 )) && exit 99
      (( elapsed == update_after )) && current[4]=$pending
      return 0
    }
    if [[ $action == undo ]]; then
      rm_history_add "Earlier Mac" Earlier-Mac Earlier-Mac "$RM_UNSET" "${current[@]}"
      rm_main --undo --yes --quiet
    else
      rm_main --yes --quiet --no-clash-check "New Mac"
    fi
  ) > "$RM_HOME/verify-output" 2>&1
  local rc=$? waited=$(<"$trace")
  check "$label (exit code, seconds waited)" "$expected_exit $expected_wait" "$rc ${waited:-0}"
}
check_propagation "immediate match"                 0  0  0  0
check_propagation "delayed match"                   0  4  0  4
check_propagation "blocked write, last poll matches" 14 10 0 10
check_propagation "write never becomes visible"     0  -1 3 10
check_propagation "blocked write, persistent mismatch" 14 -1 14 10
check_propagation "undo restores an unset name"     14  4  0  4 undo
check "verified undo removes its history entry" "0" "$(awk 'END {print NR}' "$RM_HOME/verify-history.tsv")"
check_propagation "cancelled write"                 130 -1 130 0

rm -rf "$RENAME_MAC_HOME"
print ""
print "$pass passed, $fail failed"
(( fail == 0 ))

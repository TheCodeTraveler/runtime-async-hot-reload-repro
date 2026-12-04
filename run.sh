#!/bin/bash
# usage: run.sh <classic|runtime-async|sync> <expected-text-after-apply: EDITED|ORIGINAL> <expected-flags: IL|Async>
set -u
project="$1"; expected_text="$2"; expected_flags="$3"
root="$(cd "$(dirname "$0")" && pwd)"
work="${WORK_DIR:-$root/results}/$project"
log="$work/watch.log"
rm -rf "$work"; mkdir -p "$work"
cp "$root/global.json" "$root/$project/hr.csproj" "$root/$project/Program.cs" "$work/"
cd "$work" || exit 1

# The polling watcher is deterministic on CI runners; native watchers can miss events on macOS runners.
export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1 DOTNET_USE_POLLING_FILE_WATCHER=1 \
  DOTNET_WATCH_SUPPRESS_EMOJIS=1 DOTNET_WATCH_SUPPRESS_LAUNCH_BROWSER=1

killtree() { local c; for c in $(pgrep -P "$1"); do killtree "$c"; done; kill "$1" 2>/dev/null; }

echo "### sdk: $(dotnet --version)" > "$log"
dotnet watch run --non-interactive --no-launch-profile >> "$log" 2>&1 &
wpid=$!

for _ in $(seq 1 600); do grep -q 'call 1 tick 2:' "$log" && break; sleep 0.5; done
echo "### EDIT ORIGINAL -> EDITED" >> "$log"
sed -i.bak 's/: ORIGINAL"/: EDITED"/' Program.cs && rm -f Program.cs.bak
for _ in $(seq 1 120); do grep -q 'main end' "$log" && break; sleep 0.5; done
sleep 1
killtree "$wpid"
wait "$wpid" 2>/dev/null

fail=0
check() {
  local description=$1 outcome=$2
  if [ "$outcome" = ok ]; then echo "ok   - $description"; else echo "FAIL - $description"; fail=1; fi
}
has() { grep -q -- "$1" "$log" && echo ok || echo no; }

check "app ran to completion ('main end')" "$(has 'main end')"
runtime_lines=$(grep -c -- '^runtime ' "$log")
runtime=$(grep -m1 -- '^runtime ' "$log" | sed 's/^runtime //')
check "exactly one process ran (one 'runtime' line, got $runtime_lines)" "$([ "$runtime_lines" = 1 ] && echo ok || echo no)"
check "method flags are $expected_flags" "$(has "MethodImplementationFlags: $expected_flags\$")"
check "Hot Reload reported 'changes applied'" "$(has 'C# and Razor changes applied')"
check "call 1 tick 2 printed ORIGINAL before the edit" "$(has 'call 1 tick 2: ORIGINAL')"
# Ticks printed before Hot Reload finished applying the edit say nothing, so only later ticks count.
after_apply=$(awk '/C# and Razor changes applied/{seen=1; next} seen && /^call 1 tick [0-9]+: /' "$log" | sed -E 's/^call 1 tick [0-9]+: //')
observed=$(printf '%s\n' "$after_apply" | sort -u | grep . | tr '\n' ' ')
ticks_after_apply=$(printf '%s\n' "$after_apply" | grep -c .)
matching=$(printf '%s\n' "$after_apply" | grep -cx "$expected_text")
check "at least 3 call 1 ticks ran after the edit was applied (got $ticks_after_apply)" "$([ "$ticks_after_apply" -ge 3 ] && echo ok || echo no)"
check "every call 1 tick after the edit prints $expected_text (observed: ${observed% })" \
  "$([ "$matching" = "$ticks_after_apply" ] && [ "$ticks_after_apply" -ge 3 ] && echo ok || echo no)"

# A new call starts after the apply, so it proves the edit reached the method in every case.
new_call=$(grep -c -- '^call 2 tick 0: EDITED$' "$log")
check "new call 'call 2 tick 0' prints EDITED (the edit did reach the method)" "$([ "$new_call" = 1 ] && echo ok || echo no)"
new_call_text=$([ "$new_call" = 1 ] && echo EDITED || echo missing)

result=$([ $fail = 0 ] && echo pass || echo fail)
printf '{"project":"%s","runtime":"%s","expected":"%s","observed":"%s","new_call":"%s","expected_flags":"%s","result":"%s"}\n' \
  "$project" "$runtime" "$expected_text" "${observed% }" "$new_call_text" "$expected_flags" "$result" > "$work/result.json"
echo "project=$project result=$result"
exit $fail

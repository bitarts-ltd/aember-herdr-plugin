#!/bin/bash
# Tests for scripts/aember-herdr, against a stand-in for Aember's server
# (tests/stand-in-server.py) and a fake herdr that records its calls.
# Run from anywhere: tests/run-tests.sh. Needs python3.

here=$(cd "$(dirname "$0")" && pwd)
script="$here/../scripts/aember-herdr"
work=$(mktemp -d)
trap 'kill $server 2> /dev/null; rm -rf "$work"' EXIT
failures=0

check() {
    # check NAME EXPECTED ACTUAL
    if [ "$2" == "$3" ]; then
        echo "ok   $1"
    else
        echo "FAIL $1"
        echo "     expected: $2"
        echo "     actual:   $3"
        failures=$((failures + 1))
    fi
}

contains() {
    # contains NAME NEEDLE HAYSTACK
    if [[ $3 == *"$2"* ]]; then
        echo "ok   $1"
    else
        echo "FAIL $1"
        echo "     expected to contain: $2"
        echo "     actual: $3"
        failures=$((failures + 1))
    fi
}

# A project with a file, and a folder that isn't one
mkdir -p "$work/home/dev/site/.git" "$work/home/dev/site/src" "$work/home/plain"
echo 'x' > "$work/home/dev/site/src/app file.swift"
echo 'y' > "$work/home/dev/site/notes:12"
project="$work/home/dev/site"

# The fake herdr: answers pane get and process-info, records the rest
cat > "$work/herdr" << EOF
#!/bin/bash
echo "\$*" >> "$work/herdr.log"
case "\$1 \$2" in
    "pane get") printf '{"result":{"pane":{"cwd":"%s","foreground_cwd":"%s/src"}}}' "$project" "$project" ;;
    "pane process-info") printf '{"result":{"process_info":{"foreground_processes":[{"pid":%s}]}}}' "$$" ;;
esac
EOF
# The fake opener and aember command record what they're given
printf '#!/bin/bash\necho "$*" >> "%s/open.log"\n' "$work" > "$work/open"
printf '#!/bin/bash\necho "$*" >> "%s/aember.log"\n' "$work" > "$work/aember"
chmod +x "$work/herdr" "$work/open" "$work/aember"

# The stand-in server
port=$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
python3 -I "$here/stand-in-server.py" "$port" "$work/requests.log" &
server=$!
for _ in $(seq 50); do
    curl -s "http://127.0.0.1:$port/ping" > /dev/null && break
    sleep 0.1
done
printf '{"port": %s, "pid": %s, "token": "secret-token"}' "$port" "$$" > "$work/discovery.json"

run() {
    # Runs the plugin with the fakes
    : > "$work/herdr.log"
    : > "$work/open.log"
    : > "$work/aember.log"
    : > "$work/requests.log"
    env HOME="$work/home" HERDR_BIN_PATH="$work/herdr" AEMBER_HERDR_DISCOVERY="$work/discovery.json" AEMBER_HERDR_TOOL="$work/aember" AEMBER_HERDR_OPEN="$work/open" HERDR_PLUGIN_CONFIG_DIR="$work/config" HERDR_PANE_ID=w1:p1 "$@" /bin/bash "$script" "${command_name}"
}

mkdir -p "$work/config"

# MARK: - Open

command_name=open
run HERDR_PLUGIN_CONTEXT_JSON='{}'
check "open without a selection opens the pane's project" "$project" "$(cat "$work/aember.log")"

run HERDR_PLUGIN_CONTEXT_JSON='{"selected_text":"  `app file.swift:42:7:` "}'
check "open a selected path:line:column from the pane's folder" "$project/src/app file.swift:42" "$(cat "$work/aember.log")"

run HERDR_PLUGIN_CONTEXT_JSON='{"selected_text":"../notes:12"}'
check "a name ending in :digits is a file, not a line" "$project/src/../notes:12" "$(cat "$work/aember.log")"

run HERDR_PLUGIN_CONTEXT_JSON='{"selected_text":"nothing.swift:3"}'
check "a selection that names no file opens nothing" "" "$(cat "$work/aember.log")"
contains "and says so" "notification show Aember --body No file named nothing.swift:3" "$(cat "$work/herdr.log")"

run HERDR_PLUGIN_CONTEXT_JSON='{"selected_text":"app file.swift#L9"}' AEMBER_HERDR_TOOL="$work/missing"
check "without the aember command, an aember://open URL" "aember://open?path=$project/src/app%20file.swift&line=9" "$(cat "$work/open.log")"

# MARK: - Links

command_name=open-link
run HERDR_PLUGIN_CLICKED_URL="file://$project/src/app%20file.swift#L12"
check "a file:// link with #L12" "$project/src/app file.swift:12" "$(cat "$work/aember.log")"

run HERDR_PLUGIN_CLICKED_URL="file://localhost$project/src/app%20file.swift:5"
check "a file:// link with a host and :5" "$project/src/app file.swift:5" "$(cat "$work/aember.log")"

run HERDR_PLUGIN_CLICKED_URL="aember://diff?operation=ABC"
check "an aember:// link opens as it is" "aember://diff?operation=ABC" "$(cat "$work/open.log")"

run HERDR_PLUGIN_CLICKED_URL="file:///no/such/file.txt"
check "a link to a missing file opens nothing" "" "$(cat "$work/aember.log")"

# MARK: - Sidebar

command_name=refresh
run HERDR_PLUGIN_EVENT_JSON='{"data":{"pane_id":"w1:p2","agent":"codex","agent_status":"idle"}}'
request=$(cat "$work/requests.log")
contains "refresh asks Aember about the pane's folder and agent" "GET /agents?cwd=$project/src&pid=$$&since=" "$request"
contains "with the token in a header" "Bearer secret-token" "$request"
contains "and when the agent started" "&since=" "$request"
report=$(grep report-metadata "$work/herdr.log")
contains "the row gets the project" "pane report-metadata w1:p2 --source bitarts.aember --ttl-ms 900000 --token aember_project=site" "$report"
contains "the files the agent changed" "--token aember_files=2 files" "$report"
contains "the unsaved files" "--token aember_unsaved=1 unsaved" "$report"
contains "and idle and done labels, for the agent" "--agent codex --state-label idle=Aember: site · 2 files · 1 unsaved --state-label done=Aember: site · 2 files · 1 unsaved" "$report"

echo 'state_labels=off' > "$work/config/config"
run HERDR_PLUGIN_EVENT_JSON='{"data":{"pane_id":"w1:p2","agent":"codex"}}'
report=$(grep report-metadata "$work/herdr.log")
contains "state_labels=off keeps the tokens" "--token aember_project=site" "$report"
check "and sends no labels" "" "$(grep -o 'state-label' <<< "$report")"
rm "$work/config/config"

run HERDR_PLUGIN_EVENT_JSON='{"data":{"pane_id":"w1:p2","agent":"codex"}}' AEMBER_HERDR_DISCOVERY="$work/missing.json"
check "Aember not running clears the row" "pane report-metadata w1:p2 --source bitarts.aember --clear-token aember_project --clear-token aember_files --clear-token aember_unsaved --agent codex --clear-state-labels" "$(grep report-metadata "$work/herdr.log")"
check "and asks Aember nothing" "" "$(cat "$work/requests.log")"

# MARK: - Agent start

command_name=agent-started
run HERDR_PLUGIN_EVENT_JSON='{"data":{"pane_id":"w1:p3","agent":"claude"}}'
request=$(cat "$work/requests.log")
contains "an agent's start opens its project if it is recent" 'POST /agents/session-start Bearer secret-token {"cwd":"'"$project"'/src","agent":"claude","recent_only":true}' "$request"
contains "then refreshes its row" "report-metadata w1:p3" "$(cat "$work/herdr.log")"

echo 'open_projects=off' > "$work/config/config"
run HERDR_PLUGIN_EVENT_JSON='{"data":{"pane_id":"w1:p3","agent":"claude"}}'
check "open_projects=off opens nothing" "" "$(grep session-start "$work/requests.log")"
rm "$work/config/config"

# MARK: - Changes

command_name=changes
run HERDR_PLUGIN_CONTEXT_JSON='{}'
check "changes opens the agent's last operation" "aember://diff?operation=OP-7" "$(cat "$work/open.log")"

echo
if [ "$failures" = 0 ]; then
    echo "All tests passed"
else
    echo "$failures failed"
    exit 1
fi

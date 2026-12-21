#!/bin/zsh
# starkbar-forwarder-version: 2

SOURCE="${1:-cursor}"
PORT="${STARKBAR_PORT:-53777}"

INPUT_MODE="stdin"
NOTIFY_ARGUMENT=""
if [[ "$2" == "--notify" && $# -ge 3 ]]; then
  INPUT_MODE="notify"
  NOTIFY_ARGUMENT="${@[-1]}"
fi

SOURCE_KNOWN=0
case "$SOURCE" in
  cursor|claude|codex|gemini|copilot)
    SOURCE_KNOWN=1
    ;;
esac

RESULT="$(
  /usr/bin/python3 -c '
import json, re, sys

def identifier(value):
    if isinstance(value, str) and len(value) <= 80 and re.fullmatch(r"[A-Za-z0-9._:-]+", value):
        return value
    return None

def text(value):
    return value if isinstance(value, str) and 0 < len(value) <= 200 else None

def directory(value):
    if not isinstance(value, str) or not 0 < len(value) <= 512 or not value.startswith("/"):
        return None
    if re.search(r"[\x00-\x1f\x7f]", value) or ".." in value.split("/"):
        return None
    return value

def first(data, *names):
    for name in names:
        value = data.get(name)
        if value not in (None, ""):
            return value
    return None

def reports_tool_failure(data):
    if data.get("tool_failed") is True:
        return True
    response = data.get("tool_response")
    if not isinstance(response, dict):
        return False
    if response.get("error") not in (None, False, ""):
        return True
    return response.get("isError") is True or response.get("is_error") is True

source, input_mode, notify_argument = sys.argv[1], sys.argv[2], sys.argv[3]

try:
    data = json.loads(notify_argument if input_mode == "notify" else sys.stdin.read())
except Exception:
    data = None

if not isinstance(data, dict):
    print("")
    print("")
    sys.exit(0)

if input_mode == "notify":
    if data.get("type") == "agent-turn-complete" and identifier(data.get("thread-id")):
        data = {"hook_event_name": "Stop", "session_id": data.get("thread-id"), "cwd": data.get("cwd")}
    else:
        data = {}

event = text(first(data, "hook_event_name", "event", "hookEventName"))
if not event:
    print("")
    print("")
    sys.exit(0)

allowed = {
    "hook_event_name": event,
    "session_id": text(first(data, "session_id", "conversation_id", "sessionId")),
    "tool_name": text(first(data, "tool_name", "toolName")),
    "notification_type": text(first(data, "notification_type", "notificationType")),
    "source": source,
    "subagent_id": identifier(first(data, "subagent_id", "agent_id", "subagentId", "agentId")),
    "parent_conversation_id": identifier(data.get("parent_conversation_id")),
    "cwd": directory(data.get("cwd")),
}
if data.get("failure_type") in ("error", "timeout", "permission_denied"):
    allowed["failure_type"] = data.get("failure_type")
if isinstance(data.get("is_interrupt"), bool):
    allowed["is_interrupt"] = data.get("is_interrupt")
if data.get("status") in ("completed", "aborted", "error"):
    allowed["status"] = data.get("status")
if reports_tool_failure(data):
    allowed["tool_failed"] = True
if data.get("recoverable") is True:
    allowed["recoverable"] = True
if data.get("starkbar_test_event") is True:
    allowed["starkbar_test_event"] = True

print(event if event and re.fullmatch(r"[A-Za-z]{1,64}", event) else "")
print(json.dumps({k: v for k, v in allowed.items() if v not in (None, "")}))
' "$SOURCE" "$INPUT_MODE" "$NOTIFY_ARGUMENT" 2>/dev/null
)"

EVENT="${RESULT%%$'\n'*}"
BODY=""
if [[ "$RESULT" == *$'\n'* ]]; then
  BODY="${RESULT#*$'\n'}"
fi

PORT_VALID=0
if [[ "$PORT" == <1024-65535> ]]; then
  PORT_VALID=1
fi

if [[ -n "$BODY" && "$PORT_VALID" == 1 && "$SOURCE_KNOWN" == 1 ]]; then
  printf '%s' "$BODY" | /usr/bin/curl --silent --connect-timeout 0.3 --max-time 0.8 \
    --header "Content-Type: application/json" \
    --header "X-StarkBar-Hook: starkbar" \
    --data-binary @- \
    "http://127.0.0.1:${PORT}/v1/hooks/${SOURCE}" >/dev/null 2>&1
fi

case "$SOURCE" in
  cursor|claude)
    case "$EVENT" in
      beforeSubmitPrompt)
        print -r -- '{"continue":true}'
        ;;
      preToolUse|beforeShellExecution|beforeMCPExecution|beforeReadFile|beforeTabFileRead|subagentStart)
        print -r -- '{"permission":"allow"}'
        ;;
      "")
        print -r -- '{"continue":true,"permission":"allow"}'
        ;;
      *)
        print -r -- '{}'
        ;;
    esac
    ;;
  *)
    print -r -- '{}'
    ;;
esac
exit 0

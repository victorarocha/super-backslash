#!/usr/bin/env bash
set -euo pipefail

STREAM=0
NEW_SESSION=""
RESUME_SESSION=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --stream)
      STREAM=1
      shift
      ;;
    --new-session)
      NEW_SESSION="${2:-}"
      shift 2
      ;;
    --session)
      RESUME_SESSION="${2:-}"
      shift 2
      ;;
    --)
      shift
      break
      ;;
    *)
      break
      ;;
  esac
done

PROMPT="${1:-}"
if [[ -z "$PROMPT" ]]; then
  echo "Empty prompt" >&2
  exit 1
fi

AGENT="grok"
if command -v omarchy-default-agent >/dev/null 2>&1; then
  AGENT="$(omarchy-default-agent 2>/dev/null || echo grok)"
fi

cd "$HOME"

normalize_stream_json() {
  python3 -u -c '
import json, sys

def emit(obj):
    sys.stdout.write(json.dumps(obj, ensure_ascii=False) + "\n")
    sys.stdout.flush()

def extract_text(content):
    if isinstance(content, str):
        return content
    if isinstance(content, list):
        parts = []
        for block in content:
            if isinstance(block, dict) and block.get("type") == "text":
                t = block.get("text")
                if isinstance(t, str):
                    parts.append(t)
        return "".join(parts)
    return ""

saw_session = False
for raw in sys.stdin:
    line = raw.strip()
    if not line:
        continue
    try:
        obj = json.loads(line)
    except Exception:
        continue
    if not isinstance(obj, dict):
        continue

    sid = obj.get("session_id")
    if sid and not saw_session:
        saw_session = True
        emit({"event": "session", "id": sid})

    t = obj.get("type")
    if t == "stream_event":
        ev = obj.get("event") or {}
        if ev.get("type") == "content_block_delta":
            delta = ev.get("delta") or {}
            if delta.get("type") == "text_delta" and isinstance(delta.get("text"), str):
                emit({"event": "delta", "text": delta["text"]})
    elif t == "assistant":
        msg = obj.get("message") or {}
        text = extract_text(msg.get("content"))
        if text:
            if "timestamp_ms" in obj:
                emit({"event": "delta", "text": text})
            else:
                emit({"event": "replace", "text": text})
    elif t == "result":
        if obj.get("is_error"):
            err = obj.get("result") or "Agent returned an error."
            sys.stderr.write(str(err) + "\n")
            sys.stderr.flush()
            sys.exit(1)
        res = obj.get("result")
        if isinstance(res, str) and res:
            emit({"event": "replace", "text": res})
        emit({"event": "done"})
'
}

wrap_plain_stream() {
  python3 -u -c '
import json, sys

def emit(obj):
    sys.stdout.write(json.dumps(obj, ensure_ascii=False) + "\n")
    sys.stdout.flush()

for line in sys.stdin:
    emit({"event": "delta", "text": line})
emit({"event": "done"})
'
}

case "$AGENT" in
  grok)
    args=(
      -p
      --cwd "$HOME"
      --no-memory
      --no-subagents
      --permission-mode default
      --disallowed-tools Shell,Execute,StrReplace,Delete
    )
    if [[ -n "$RESUME_SESSION" ]]; then
      args+=(--resume "$RESUME_SESSION")
    elif [[ -n "$NEW_SESSION" ]]; then
      args+=(--session-id "$NEW_SESSION")
    fi

    if [[ "$STREAM" -eq 1 ]]; then
      grok "${args[@]}" --output-format stream-json --include-partial-messages "$PROMPT" | normalize_stream_json
    else
      exec grok "${args[@]}" --output-format plain "$PROMPT"
    fi
    ;;
  claude)
    args=(
      -p
      --permission-mode default
      --disallowed-tools Bash Edit Write
    )
    if [[ -n "$RESUME_SESSION" ]]; then
      args+=(--resume "$RESUME_SESSION")
    elif [[ -n "$NEW_SESSION" ]]; then
      args+=(--session-id "$NEW_SESSION")
    fi

    if [[ "$STREAM" -eq 1 ]]; then
      claude "${args[@]}" --verbose --output-format stream-json --include-partial-messages "$PROMPT" | normalize_stream_json
    else
      exec claude "${args[@]}" "$PROMPT"
    fi
    ;;
  codex)
    err_file="$(mktemp)"
    out_file="$(mktemp)"
    trap 'rm -f "$err_file" "$out_file"' EXIT
    if ! codex exec --skip-git-repo-check --ephemeral --ignore-rules -s read-only \
        -o "$out_file" "$PROMPT" >/dev/null 2>"$err_file"; then
      tail -n 5 "$err_file" >&2
      echo "codex exec failed" >&2
      exit 1
    fi
    if [[ "$STREAM" -eq 1 ]]; then
      wrap_plain_stream < "$out_file"
    else
      cat "$out_file"
    fi
    ;;
  opencode)
    if [[ "$STREAM" -eq 1 ]]; then
      opencode run "$PROMPT" | wrap_plain_stream
    else
      exec opencode run "$PROMPT"
    fi
    ;;
  pi)
    if [[ "$STREAM" -eq 1 ]]; then
      pi -p "$PROMPT" | wrap_plain_stream
    else
      exec pi -p "$PROMPT"
    fi
    ;;
  *)
    if command -v "$AGENT" >/dev/null 2>&1; then
      if [[ "$STREAM" -eq 1 ]]; then
        "$AGENT" -p "$PROMPT" | wrap_plain_stream
      else
        exec "$AGENT" -p "$PROMPT"
      fi
    fi
    echo "Unsupported default agent: $AGENT" >&2
    exit 1
    ;;
esac

#!/usr/bin/env bash
set -euo pipefail

PROMPT="${1:-}"
if [[ -z "$PROMPT" ]]; then
  echo "Empty prompt" >&2
  exit 1
fi

AGENT="grok"
if command -v omarchy-default-agent >/dev/null 2>&1; then
  AGENT="$(omarchy-default-agent 2>/dev/null || echo grok)"
fi

case "$AGENT" in
  grok)
    exec grok -p --permission-mode plan --disallowed-tools Shell,Execute,StrReplace,Delete --output-format plain "$PROMPT"
    ;;
  claude)
    exec claude -p --permission-mode plan --disallowed-tools Bash Edit Write "$PROMPT"
    ;;
  codex)
    # Read-only sandbox, no session persistence, and only the final message on stdout.
    # Without this, codex prints its whole transcript and can stop at the repo or approval checks.
    err_file="$(mktemp)"
    out_file="$(mktemp)"
    trap 'rm -f "$err_file" "$out_file"' EXIT
    if ! codex exec --skip-git-repo-check --ephemeral --ignore-rules -s read-only \
        -o "$out_file" "$PROMPT" >/dev/null 2>"$err_file"; then
      tail -n 5 "$err_file" >&2
      echo "codex exec failed" >&2
      exit 1
    fi
    cat "$out_file"
    ;;
  opencode)
    exec opencode run "$PROMPT"
    ;;
  pi)
    exec pi -p "$PROMPT"
    ;;
  *)
    if command -v "$AGENT" >/dev/null 2>&1; then
      exec "$AGENT" -p "$PROMPT"
    fi
    echo "Unsupported default agent: $AGENT" >&2
    exit 1
    ;;
esac

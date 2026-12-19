#!/bin/bash
# qwen4-mac-ane: Qwen4-35B-A3B served by Splash on Apple silicon, with its
# prefill split between the GPU and the Neural Engine.
#
#   curl -fsSL https://raw.githubusercontent.com/steve-8000/qwen4-mac-ane/main/install.sh | bash
#
# Optional environment:
#   QWEN4_PREFIX       install root                               (default ~/.qwen4-ane)
#   QWEN4_BIN_DIR      where the qwen4-ane command goes           (default ~/.local/bin)
#   QWEN4_PORT         HTTP port on 127.0.0.1                     (default 8088)
#   QWEN4_WEIGHTS_DIR  a local copy of the model repository, to skip its 35 GB download
#   QWEN4_MAX_MEMORY   Splash --max-memory                        (default from RAM)
#   QWEN4_CONTEXT      Splash --max-context, empty for automatic  (default from RAM)
#   QWEN4_ANE_SHARE    Neural Engine share of the mixer inputs    (default 0.56, 0 = GPU only)
#   QWEN4_LORA         on|off, the multilingual-fix LoRA          (default on)
#   QWEN4_NO_START=1   install without starting the service
#   QWEN4_FORCE=1      install on a Mac below 48 GB of memory
#   QWEN4_LABEL        launchd label         (default io.github.steve-8000.qwen4-ane)
#
# Re-running the installer upgrades in place and keeps the settings in
# $QWEN4_PREFIX/config.env unless the variables above override them.
set -euo pipefail

VERSION="1.0.0"
RELEASE_URL="https://github.com/steve-8000/qwen4-mac-ane/releases/download/v1.0.0"
ENGINE_NAME="splash-1.8.2-qwen4ane.1-arm64-macos26"
ENGINE_SHA256="fd8e0ed621c4f1236dc3ac3f2245ca07c7c7547c839fe209e2515f5942388e0f"

# Hugging Face repositories, pinned to the revisions the benchmarks used.
MODEL_REPO="dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp"
MODEL_REVISION="2c74665d3081bfaff5ffab148e6cc79c4fde6376"
TOKENIZER_REPO="Qwen/Qwen4-35B-A3B"
TOKENIZER_REVISION="c93e56b88723044caa5fb44d752795e41f7a0cc8"
DRAFT_REPO="incoai/Qwen4-35B-A3B-DFlash2"
DRAFT_REVISION="c5a9152602aa9af9165e518f1df3aa09688217fe"
LORA_REPO="LPFchan/Qwen4-35B-A3B-Multilingual-Fix-LoRA"
LORA_REVISION="b34eb577a3a488f593a992c8f7a2f82cbf940a67"

# The model repository's files Splash reads; its tokenizer files come from
# the base model's tokenizer-compat/ folder (the model ships tiktoken files only).
MODEL_FILES=(LICENSE README.md config.json generation_config.json model.safetensors.index.json
  preprocessor_config.json processor_config.json video_preprocessor_config.json)
TOKENIZER_FILES=(chat_template.jinja merges.txt tokenizer.json tokenizer_config.json vocab.json)

say() { printf '\033[1m==> %s\033[0m\n' "$*"; }
note() { printf '    %s\n' "$*"; }
die() {
  printf '\033[31merror:\033[0m %s\n' "$*" >&2
  exit 1
}

preflight() {
  say "Checking this Mac"
  [ "$(uname -s)" = Darwin ] || die "macOS is required."
  [ "$(uname -m)" = arm64 ] || die "an Apple silicon Mac (M1 or later) is required."
  local version major minor
  version="$(sw_vers -productVersion)"
  major="${version%%.*}"
  minor="$(printf '%s' "$version" | cut -s -d. -f2)"
  if [ "$major" -lt 26 ] || { [ "$major" -eq 26 ] && [ "${minor:-0}" -lt 4 ]; }; then
    die "macOS 26.4 or newer is required (this Mac runs $version)."
  fi
  MEMORY_GB=$(($(sysctl -n hw.memsize) / 1073741824))
  CHIP="$(sysctl -n machdep.cpu.brand_string)"
  note "$CHIP, ${MEMORY_GB} GB memory, macOS $version"
  if [ "$MEMORY_GB" -lt 48 ] && [ "${QWEN4_FORCE:-0}" != 1 ]; then
    die "48 GB of memory or more is needed: the model alone takes 24 GB. QWEN4_FORCE=1 tries anyway."
  fi
  case "$PREFIX" in
    "" | / | "$HOME" | "$HOME/") die "QWEN4_PREFIX must be a folder of its own, not $PREFIX." ;;
  esac
  command -v curl > /dev/null || die "curl is required."
}

# Settings: the environment, else config.env of an earlier install, else
# defaults by memory (34G and a 500K context were measured on 64 GB).
settings() {
  local saved_port="" saved_memory="" saved_context="-" saved_share="" saved_lora=""
  if [ -f "$PREFIX/config.env" ]; then
    local saved
    # shellcheck source=/dev/null
    saved="$(unset QWEN4_PORT QWEN4_MAX_MEMORY QWEN4_CONTEXT QWEN4_ANE_SHARE QWEN4_LORA
      . "$PREFIX/config.env"
      printf '%s\n' "${QWEN4_PORT:-}" "${QWEN4_MAX_MEMORY:-}" "${QWEN4_CONTEXT-"-"}" "${QWEN4_ANE_SHARE:-}" "${QWEN4_LORA:-}")"
    saved_port="$(sed -n 1p <<< "$saved")"
    saved_memory="$(sed -n 2p <<< "$saved")"
    saved_context="$(sed -n 3p <<< "$saved")"
    saved_share="$(sed -n 4p <<< "$saved")"
    saved_lora="$(sed -n 5p <<< "$saved")"
  fi
  local memory context
  if [ "$MEMORY_GB" -ge 96 ]; then
    memory=48G context=500000
  elif [ "$MEMORY_GB" -ge 64 ]; then
    memory=34G context=500000
  elif [ "$MEMORY_GB" -ge 48 ]; then
    memory=28G context=""
  else
    memory=24G context=""
  fi
  [ "$saved_context" = "-" ] || context="$saved_context"
  PORT="${QWEN4_PORT:-${saved_port:-8088}}"
  MAX_MEMORY="${QWEN4_MAX_MEMORY:-${saved_memory:-$memory}}"
  CONTEXT="${QWEN4_CONTEXT-$context}"
  ANE_SHARE="${QWEN4_ANE_SHARE:-${saved_share:-0.56}}"
  LORA="${QWEN4_LORA:-${saved_lora:-on}}"
  case "$LORA" in on | off) ;; *) die "QWEN4_LORA must be on or off." ;; esac
  note "port $PORT, --max-memory $MAX_MEMORY, context ${CONTEXT:-automatic}, Neural Engine share $ANE_SHARE, LoRA $LORA"
}

stop_running() {
  if launchctl print "$DOMAIN/$LABEL" > /dev/null 2>&1; then
    say "Stopping the running service for the upgrade"
    launchctl bootout "$DOMAIN/$LABEL" || true
    # launchd lists the job until its process has exited.
    local _
    for _ in $(seq 1 120); do
      launchctl print "$DOMAIN/$LABEL" > /dev/null 2>&1 || break
      sleep 0.5
    done
  fi
  if lsof -nP -iTCP:"$PORT" -sTCP:LISTEN -t > /dev/null 2>&1; then
    die "port $PORT is in use by another program; pick another with QWEN4_PORT=<port>."
  fi
}

install_engine() {
  say "Installing the Splash engine ($ENGINE_NAME)"
  mkdir -p "$PREFIX/engine" "$PREFIX/downloads"
  if [ -x "$PREFIX/engine/$ENGINE_NAME/python/bin/python3" ]; then
    note "already installed"
  else
    local archive="$PREFIX/downloads/$ENGINE_NAME.tar.gz"
    curl -fL --retry 3 --progress-bar -o "$archive.part" "$RELEASE_URL/$ENGINE_NAME.tar.gz"
    local actual
    actual="$(shasum -a 256 "$archive.part" | cut -d' ' -f1)"
    [ "$actual" = "$ENGINE_SHA256" ] || die "engine checksum mismatch: $actual"
    mv "$archive.part" "$archive"
    rm -rf "$PREFIX/engine/.extract"
    mkdir "$PREFIX/engine/.extract"
    tar -xzf "$archive" -C "$PREFIX/engine/.extract"
    mv "$PREFIX/engine/.extract/$ENGINE_NAME" "$PREFIX/engine/$ENGINE_NAME"
    rmdir "$PREFIX/engine/.extract"
    rm -f "$archive"
  fi
  ln -sfn "$ENGINE_NAME" "$PREFIX/engine/current"
  # Engines of earlier versions go.
  local entry
  for entry in "$PREFIX"/engine/splash-*; do
    [ "$entry" = "$PREFIX/engine/$ENGINE_NAME" ] || rm -rf "$entry"
  done
  PYTHON="$PREFIX/engine/current/python/bin/python3"
  "$PYTHON" -s -c 'import huggingface_hub' || die "the engine's Python does not run on this Mac."
}

# Downloads into the Hugging Face cache (HF_HOME is honoured), so a model
# fetched before is not fetched again. Prints NAME=path lines.
fetch_models() {
  say "Downloading the model, its tokenizer, draft and LoRA from Hugging Face"
  if [ -n "${QWEN4_WEIGHTS_DIR:-}" ]; then
    note "weights from $QWEN4_WEIGHTS_DIR"
  else
    local cached
    cached="$(QWEN4_REPO="$MODEL_REPO" QWEN4_REVISION="$MODEL_REVISION" "$PYTHON" -s - << 'PY'
import os
from huggingface_hub import snapshot_download
try:
    snapshot_download(os.environ["QWEN4_REPO"], revision=os.environ["QWEN4_REVISION"],
                      allow_patterns=["model-*.safetensors"], local_files_only=True)
    print("yes")
except Exception:
    print("no")
PY
)"
    if [ "$cached" = no ]; then
      local volume="${HF_HOME:-$HOME}" free_gb
      [ -d "$volume" ] || volume="$HOME"
      free_gb=$(($(df -k "$volume" | awk 'NR==2 {print $4}') / 1048576))
      [ "$free_gb" -ge 45 ] || die "45 GB of free disk is needed for the 36 GB download (${free_gb} GB free)."
      note "about 36 GB to download; an interrupted download resumes when you run the installer again"
    else
      note "weights already in the Hugging Face cache"
    fi
  fi
  local paths
  paths="$(QWEN4_WEIGHTS_DIR="${QWEN4_WEIGHTS_DIR:-}" \
    MODEL_REPO="$MODEL_REPO" MODEL_REVISION="$MODEL_REVISION" \
    TOKENIZER_REPO="$TOKENIZER_REPO" TOKENIZER_REVISION="$TOKENIZER_REVISION" \
    DRAFT_REPO="$DRAFT_REPO" DRAFT_REVISION="$DRAFT_REVISION" \
    LORA_REPO="$LORA_REPO" LORA_REVISION="$LORA_REVISION" \
    MODEL_FILES="${MODEL_FILES[*]}" "$PYTHON" -s - << 'PY'
import os, sys
from huggingface_hub import snapshot_download

env = os.environ
def fetch(repo, revision, patterns=None):
    print(f"    {repo}", file=sys.stderr, flush=True)
    return snapshot_download(repo, revision=revision, allow_patterns=patterns)

weights = env["QWEN4_WEIGHTS_DIR"] or fetch(
    env["MODEL_REPO"], env["MODEL_REVISION"], env["MODEL_FILES"].split() + ["model-*.safetensors"])
print("WEIGHTS=" + weights)
print("TOKENIZER=" + os.path.join(
    fetch(env["TOKENIZER_REPO"], env["TOKENIZER_REVISION"], ["tokenizer-compat/*"]), "tokenizer-compat"))
print("DRAFT=" + fetch(env["DRAFT_REPO"], env["DRAFT_REVISION"]))
print("LORA=" + os.path.join(fetch(env["LORA_REPO"], env["LORA_REVISION"], ["peft/*"]), "peft"))
PY
)" || die "a download failed; run the installer again to resume it."
  WEIGHTS="$(printf '%s\n' "$paths" | sed -n 's/^WEIGHTS=//p')"
  TOKENIZER="$(printf '%s\n' "$paths" | sed -n 's/^TOKENIZER=//p')"
  DRAFT="$(printf '%s\n' "$paths" | sed -n 's/^DRAFT=//p')"
  LORA_DIR="$(printf '%s\n' "$paths" | sed -n 's/^LORA=//p')"
}

# The folder Splash loads: links to the weights, the base model's tokenizer
# files, the draft and the LoRA.
assemble_model() {
  say "Assembling the model folder"
  local model="$PREFIX/model" name file
  rm -rf "$model"
  mkdir -p "$model"
  for name in "${MODEL_FILES[@]}"; do
    [ -e "$WEIGHTS/$name" ] || die "$WEIGHTS/$name is missing."
    ln -s "$WEIGHTS/$name" "$model/$name"
  done
  local shards=0
  for file in "$WEIGHTS"/model-*-of-*.safetensors; do
    [ -e "$file" ] || die "no model-*.safetensors in $WEIGHTS."
    ln -s "$file" "$model/$(basename "$file")"
    shards=$((shards + 1))
  done
  [ "$shards" -eq 7 ] || die "expected 7 weight shards in $WEIGHTS, found $shards."
  for name in "${TOKENIZER_FILES[@]}"; do
    [ -e "$TOKENIZER/$name" ] || die "$TOKENIZER/$name is missing."
    ln -s "$TOKENIZER/$name" "$model/$name"
  done
  [ -e "$DRAFT/model.safetensors" ] || die "the draft model is missing in $DRAFT."
  [ -e "$LORA_DIR/adapter_model.safetensors" ] || die "the LoRA is missing in $LORA_DIR."
  ln -s "$DRAFT" "$model/draft"
  ln -s "$LORA_DIR" "$model/lora"
  note "$model"
}

write_config() {
  cat > "$PREFIX/config.env" << EOF
# qwen4-mac-ane settings; run \`qwen4-ane restart\` after a change.
QWEN4_HOST=127.0.0.1
QWEN4_PORT=$PORT
QWEN4_SERVED_NAME=qwen4
# Splash --max-memory and --max-context (empty: Splash picks the context).
QWEN4_MAX_MEMORY=$MAX_MEMORY
QWEN4_CONTEXT=$CONTEXT
# Share of each prefill mixer projection's inputs the Neural Engine takes; 0 runs the GPU alone.
QWEN4_ANE_SHARE=$ANE_SHARE
# on|off: the multilingual-fix LoRA on lm_head.
QWEN4_LORA=$LORA
# Further splash serve flags, e.g. "--allowed-host host.docker.internal".
QWEN4_EXTRA_ARGS=""
EOF
}

write_serve() {
  mkdir -p "$PREFIX/bin" "$PREFIX/logs"
  cat > "$PREFIX/bin/serve" << EOF
#!/bin/bash
# Runs Splash in the foreground with config.env; launchd keeps it running.
set -euo pipefail
PREFIX="$PREFIX"
EOF
  cat >> "$PREFIX/bin/serve" << 'EOF'
# shellcheck disable=SC1091
. "$PREFIX/config.env"
args=(serve
  --model dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp
  --model-dir "$PREFIX/model"
  --draft-model "$PREFIX/model/draft"
  --served-model-name "$QWEN4_SERVED_NAME"
  --host "$QWEN4_HOST"
  --port "$QWEN4_PORT"
  --idle-release off
  --sampling-default temperature=1.0
  --sampling-default top_p=0.95
  --sampling-default top_k=20
  --default-reasoning-effort low)
[ "$QWEN4_LORA" = on ] && args+=(--lora "$PREFIX/model/lora")
[ -n "$QWEN4_MAX_MEMORY" ] && args+=(--max-memory "$QWEN4_MAX_MEMORY")
[ -n "$QWEN4_CONTEXT" ] && args+=(--max-context "$QWEN4_CONTEXT")
# shellcheck disable=SC2206
[ -n "$QWEN4_EXTRA_ARGS" ] && args+=($QWEN4_EXTRA_ARGS)
export SPLASH_ANE_PROJECTION_SHARE="$QWEN4_ANE_SHARE"
export PYTHONDONTWRITEBYTECODE=1
R="$PREFIX/engine/current"
exec "$R/python/bin/python3" -s -u "$R/install/launcher.py" "${args[@]}"
EOF
  chmod 755 "$PREFIX/bin/serve"
}

write_command() {
  mkdir -p "$BIN_DIR"
  cat > "$BIN_DIR/qwen4-ane" << EOF
#!/bin/bash
# qwen4-ane: control the local Qwen4 service (Splash + Neural Engine), v$VERSION.
set -euo pipefail
PREFIX="$PREFIX"
LABEL="$LABEL"
BIN="$BIN_DIR/qwen4-ane"
MODEL_REPOS=("$MODEL_REPO" "$TOKENIZER_REPO" "$DRAFT_REPO" "$LORA_REPO")
EOF
  cat >> "$BIN_DIR/qwen4-ane" << 'EOF'
DOMAIN="gui/$(id -u)"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG="$PREFIX/logs/server.log"
# shellcheck disable=SC1091
. "$PREFIX/config.env"
URL="http://$QWEN4_HOST:$QWEN4_PORT"

loaded() { launchctl print "$DOMAIN/$LABEL" > /dev/null 2>&1; }
pid() { launchctl print "$DOMAIN/$LABEL" 2> /dev/null | awk '/^[[:space:]]*pid = /{print $3; exit}'; }
ready() { curl -fsS -m 2 -o /dev/null "$URL/ready" 2> /dev/null; }
ane_line() {
  [ -f "$LOG" ] || return 0
  { grep -E 'Neural Engine projection split|prefill mixer projections alone' "$LOG" || true; } | tail -n 1 | cut -c1-220
}

write_plist() {
  mkdir -p "$(dirname "$PLIST")" "$PREFIX/logs"
  cat > "$PLIST" << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key><array><string>$PREFIX/bin/serve</string></array>
  <key>EnvironmentVariables</key><dict>
    <key>PATH</key><string>/usr/bin:/bin:/usr/sbin:/sbin</string>
    <key>HOME</key><string>$HOME</string>
  </dict>
  <key>WorkingDirectory</key><string>$PREFIX</string>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>ThrottleInterval</key><integer>60</integer>
  <key>ProcessType</key><string>Interactive</string>
  <key>StandardOutPath</key><string>$LOG</string>
  <key>StandardErrorPath</key><string>$LOG</string>
</dict></plist>
PLIST
}

unload() {
  launchctl bootout "$DOMAIN/$LABEL" 2> /dev/null || true
  # launchd lists the job until its process has exited.
  local _
  for _ in $(seq 1 120); do
    loaded || return 0
    sleep 0.5
  done
}

start() {
  if ready; then
    echo "already running: $URL/v1"
    return 0
  fi
  # A job without a process (exiting, or waiting out a crash) starts afresh.
  if loaded && [ -z "$(pid)" ]; then unload; fi
  if ! loaded; then
    # One older log is kept once the log passes 50 MB.
    if [ -f "$LOG" ] && [ "$(stat -f %z "$LOG")" -gt 52428800 ]; then mv "$LOG" "$LOG.1"; fi
    write_plist
    launchctl bootstrap "$DOMAIN" "$PLIST"
  fi
  printf 'Starting Qwen4 on %s ' "$URL"
  local i
  for i in $(seq 1 900); do
    if ready; then
      printf ' ready\n'
      ane_line
      return 0
    fi
    if [ "$i" -gt 30 ] && [ -z "$(pid)" ]; then
      printf '\nThe server exited; the end of %s:\n' "$LOG" >&2
      tail -n 15 "$LOG" >&2
      return 1
    fi
    printf .
    sleep 1
  done
  printf '\nNot ready after 15 minutes; see: qwen4-ane logs\n' >&2
  return 1
}

stop() {
  if loaded; then
    unload
    echo "stopped"
  else
    echo "not running"
  fi
}

status() {
  if [ -n "$(pid)" ]; then
    if ready; then echo "running: $URL/v1  model=$QWEN4_SERVED_NAME"; else echo "starting (not ready yet)"; fi
    ps -o pid=,rss=,etime= -p "$(pid)" | awk '{printf "pid %s, up %s\n", $1, $3}'
    ane_line
  elif loaded; then
    echo "stopped: the server exited; see: qwen4-ane logs"
  else
    echo "stopped"
  fi
}

smoke() {
  ready || { echo "not running; start it with: qwen4-ane start" >&2; return 1; }
  local body
  body="$(curl -fsS -m 300 "$URL/v1/chat/completions" -H 'Content-Type: application/json' \
    -d "{\"model\":\"$QWEN4_SERVED_NAME\",\"messages\":[{\"role\":\"user\",\"content\":\"Reply with one short sentence: what are you?\"}],\"max_tokens\":300}")"
  printf '%s' "$body" | "$PREFIX/engine/current/python/bin/python3" -s -c '
import json, sys
d = json.load(sys.stdin)
m = d["choices"][0]["message"]
t = d.get("timings") or {}
print("reply:", (m.get("content") or "").strip()[:200])
print("decode: %.1f tok/s" % t.get("predicted_per_second", 0))'
}

uninstall() {
  stop > /dev/null 2>&1 || true
  rm -f "$PLIST"
  rm -rf "$PREFIX"
  rm -f "$BIN"
  echo "removed the service, $PREFIX and $BIN"
  if [ "${1:-}" = --purge-models ]; then
    local hub="${HF_HUB_CACHE:-${HF_HOME:-$HOME/.cache/huggingface}/hub}" repo
    for repo in "${MODEL_REPOS[@]}"; do
      rm -rf "$hub/models--${repo//\//--}"
    done
    echo "removed the downloaded models from $hub"
  else
    echo "the downloaded models stay in the Hugging Face cache; 'uninstall --purge-models' removes them"
  fi
}

case "${1:-}" in
  start) start ;;
  stop) stop ;;
  restart) stop > /dev/null; start ;;
  status) status ;;
  logs) exec tail -n 100 -f "$LOG" ;;
  test) smoke ;;
  config) echo "$PREFIX/config.env"; cat "$PREFIX/config.env" ;;
  uninstall) shift; uninstall "$@" ;;
  *)
    echo "usage: qwen4-ane start|stop|restart|status|logs|test|config|uninstall [--purge-models]" >&2
    exit 2
    ;;
esac
EOF
  chmod 755 "$BIN_DIR/qwen4-ane"
}

main() {
  PREFIX="${QWEN4_PREFIX:-$HOME/.qwen4-ane}"
  BIN_DIR="${QWEN4_BIN_DIR:-$HOME/.local/bin}"
  LABEL="${QWEN4_LABEL:-io.github.steve-8000.qwen4-ane}"
  DOMAIN="gui/$(id -u)"
  preflight
  settings
  stop_running
  install_engine
  fetch_models
  assemble_model
  write_config
  write_serve
  write_command
  if [ "${QWEN4_NO_START:-0}" = 1 ]; then
    say "Installed; start it with: $BIN_DIR/qwen4-ane start"
    return 0
  fi
  say "Starting the service (the first start takes a minute)"
  "$BIN_DIR/qwen4-ane" start
  say "Checking a reply"
  "$BIN_DIR/qwen4-ane" test
  say "Done"
  cat << EOF
    OpenAI-compatible API: http://127.0.0.1:$PORT/v1   model: qwen4   (no API key)
    Control: qwen4-ane start|stop|restart|status|logs|test|config|uninstall
EOF
  case ":$PATH:" in
    *":$BIN_DIR:"*) ;;
    *) note "add $BIN_DIR to your PATH to run qwen4-ane by name" ;;
  esac
}

main "$@"

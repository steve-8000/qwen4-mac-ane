#!/bin/bash
# Removes qwen4-mac-ane: the service, ~/.qwen4-ane and the qwen4-ane command.
#
#   curl -fsSL https://raw.githubusercontent.com/steve-8000/qwen4-mac-ane/main/uninstall.sh | bash
#   ... | bash -s -- --purge-models      # also deletes the ~37 GB of downloaded models
set -euo pipefail
command="${QWEN4_BIN_DIR:-$HOME/.local/bin}/qwen4-ane"
[ -x "$command" ] || {
  echo "qwen4-ane is not installed ($command not found)." >&2
  exit 1
}
exec "$command" uninstall "$@"

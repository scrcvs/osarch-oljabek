#!/usr/bin/env bash
# Connect to an OverTheWire Bandit level over SSH.
# Usage: bandit.sh <level>

set -euo pipefail

readonly HOST="bandit.labs.overthewire.org"
readonly PORT=2220

usage() {
    echo "Usage: $(basename "$0") <level>" >&2
    echo "  <level>  Bandit level number (non-negative integer, e.g. 0, 5, 12)" >&2
}

if [[ $# -ne 1 ]]; then
    echo "Error: expected exactly 1 argument (level number), got $#." >&2
    usage
    exit 1
fi

level="$1"

if [[ ! "$level" =~ ^[0-9]+$ ]]; then
    echo "Error: level must be a non-negative integer, got '${level}'." >&2
    usage
    exit 1
fi

# Strip leading zeros so that e.g. "05" becomes "bandit5" (base-10 forced).
level=$((10#$level))

exec ssh -p "$PORT" "bandit${level}@${HOST}"

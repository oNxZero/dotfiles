#!/bin/bash
# Runs one function of steps.sh on its own. In a separate process, because bash forgets about 'set -e' inside && and ||
set -euo pipefail
. "$REPO/versions.sh"
. "$REPO/lib/backup.sh"
. "$REPO/lib/steps.sh"
"$1"

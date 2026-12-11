#!/bin/sh
# Resets the sandbox to its seeded state: removes all containers and their
# volumes, then starts everything again and waits until it is healthy.
# SANDBOX_SCENARIO, SANDBOX_SEED_DATE and SANDBOX_SCENARIOS_DIR choose what
# gets seeded.
set -eu
# A relative SANDBOX_SCENARIOS_DIR counts from the current directory; Compose
# needs it absolute.
case "${SANDBOX_SCENARIOS_DIR:-}" in
  "" | /*) ;;
  *) SANDBOX_SCENARIOS_DIR=$(cd "$SANDBOX_SCENARIOS_DIR" && pwd) && export SANDBOX_SCENARIOS_DIR ;;
esac
cd "$(dirname "$0")"
docker compose down --volumes --remove-orphans
docker compose up --detach --wait

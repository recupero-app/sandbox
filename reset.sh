#!/bin/sh
# Resets the sandbox to its seeded state: removes all containers and their
# volumes, then starts everything again and waits until it is healthy.
# SANDBOX_SCENARIO and SANDBOX_SEED_DATE choose what gets seeded.
set -eu
cd "$(dirname "$0")"
docker compose down --volumes --remove-orphans
docker compose up --detach --wait

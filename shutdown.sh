#!/usr/bin/env bash
set -e
cd "$(dirname "$0")"

if [ -f .env ]; then
	set -a
	source ./.env
	set +a
fi

# Docker oder Podman, Compose als Plugin oder Standalone - je nachdem, was da ist
source ./container-engine.sh
detect_compose

$COMPOSE -f docker-compose-openkm.yml down

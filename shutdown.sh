#!/usr/bin/env bash
set -e
cd "$(dirname "$0")"

if [ -f .env ]; then
	set -a
	source ./.env
	set +a
fi

# docker compose (Plugin) oder docker-compose (Standalone) - je nachdem, was da ist
if docker compose version >/dev/null 2>&1; then
	COMPOSE="docker compose"
elif command -v docker-compose >/dev/null 2>&1; then
	COMPOSE="docker-compose"
else
	echo "Weder 'docker compose' noch 'docker-compose' gefunden."
	exit 1
fi

$COMPOSE -f docker-compose-openkm.yml down

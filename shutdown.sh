#!/usr/bin/env bash
set -e
cd "$(dirname "$0")"

if [ -f .env ]; then
	set -a
	source ./.env
	set +a
fi

docker-compose -f docker-compose-openkm.yml down

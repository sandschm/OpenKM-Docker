#!/usr/bin/env bash
set -e
cd "$(dirname "$0")"

if [ -f .env ]; then
	set -a
	source ./.env
	set +a
fi

source ./container-engine.sh

$ENGINE build . -f Dockerfile.openkm -t "openkm:$(cat version)" -t openkm:latest

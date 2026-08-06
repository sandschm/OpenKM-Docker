#!/usr/bin/env bash
set -e
cd "$(dirname "$0")"

if [ ! -f .env ]; then
	echo "Fehlende .env - Vorlage kopieren und anpassen: cp .env.example .env"
	exit 1
fi

set -a
source ./.env
set +a

# docker compose (Plugin) oder docker-compose (Standalone) - je nachdem, was da ist
if docker compose version >/dev/null 2>&1; then
	COMPOSE="docker compose"
elif command -v docker-compose >/dev/null 2>&1; then
	COMPOSE="docker-compose"
else
	echo "Weder 'docker compose' noch 'docker-compose' gefunden."
	exit 1
fi

$COMPOSE -f docker-compose-openkm.yml up -d

# Deutsche UI-Uebersetzung einspielen (idempotent, wartet beim ersten
# Start auf die Schema-Erzeugung durch OpenKM)
./import-translation.sh

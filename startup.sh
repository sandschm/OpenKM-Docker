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

docker-compose -f docker-compose-openkm.yml up -d

# Deutsche UI-Uebersetzung einspielen (idempotent, wartet beim ersten
# Start auf die Schema-Erzeugung durch OpenKM)
./import-translation.sh

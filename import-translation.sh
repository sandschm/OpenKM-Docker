#!/usr/bin/env bash
# Importiert die deutsche UI-Uebersetzung (files/OpenKM_7.1_de-DE.sql) in die
# OpenKM-Datenbank. Idempotent: ist de-DE bereits vorhanden, passiert nichts.
# Wird von startup.sh aufgerufen, kann aber auch manuell laufen;
# FORCE=yes ./import-translation.sh erzwingt einen Reimport.
set -e
cd "$(dirname "$0")"

if [ -f .env ]; then
	set -a
	source ./.env
	set +a
fi
DB_NAME=${DB_NAME:-okmdb}
SQL=files/OpenKM_7.1_de-DE.sql

psql_query() {
	docker-compose -f docker-compose-openkm.yml exec -T postgres \
		psql -U root -d "$DB_NAME" -tAc "$1" 2>/dev/null || true
}

# Warten, bis OpenKM beim allerersten Start das Schema angelegt und die
# eigenen Uebersetzungen (en-GB/es-ES) importiert hat
printf "Warte auf initialisierte OpenKM-Datenbank "
ready=
for i in $(seq 1 60); do
	cnt=$(psql_query "SELECT count(*) FROM okm_language")
	if [ -n "$cnt" ] && [ "$cnt" -gt 0 ]; then
		ready=yes
		break
	fi
	printf "."
	sleep 5
done
echo
if [ -z "$ready" ]; then
	echo "Datenbank nicht bereit - Import spaeter nachholen: ./import-translation.sh"
	exit 1
fi

if [ -z "$FORCE" ]; then
	cnt=$(psql_query "SELECT count(*) FROM okm_language WHERE lg_id='de-DE'")
	if [ -n "$cnt" ] && [ "$cnt" -gt 0 ]; then
		echo "Uebersetzung de-DE bereits vorhanden - nichts zu tun"
		exit 0
	fi
fi

echo "Importiere deutsche Uebersetzung ($SQL) ..."
docker-compose -f docker-compose-openkm.yml exec -T postgres \
	psql -U root -d "$DB_NAME" -q -v ON_ERROR_STOP=1 --single-transaction < "$SQL"
echo "Import fertig: $(psql_query "SELECT count(*) FROM okm_translation WHERE tr_language='de-DE'") Eintraege (de-DE)"

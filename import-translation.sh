#!/usr/bin/env bash
# Importiert die deutsche UI-Uebersetzung (files/OpenKM_7.1_de-DE.sql) in die
# OpenKM-Datenbank. Idempotent: ist de-DE bereits vorhanden, passiert nichts.
# Prueft ausserdem, ob die Datenbank korrekt initialisiert wurde (Workaround-
# Tabelle aus db/01-init.sh, Default-Daten) und bricht mit Anleitung ab,
# falls nicht. Wird von startup.sh aufgerufen, kann aber auch manuell laufen;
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

# docker compose (Plugin) oder docker-compose (Standalone) - je nachdem, was da ist
if docker compose version >/dev/null 2>&1; then
	COMPOSE="docker compose"
elif command -v docker-compose >/dev/null 2>&1; then
	COMPOSE="docker-compose"
else
	echo "Weder 'docker compose' noch 'docker-compose' gefunden."
	exit 1
fi

compose() {
	$COMPOSE -f docker-compose-openkm.yml "$@"
}

# psql moeglichst per "docker exec" auf den Container ausfuehren -
# "docker-compose exec -T" ist in fruehen compose-v2-Versionen kaputt
# (unbekanntes Flag) und wuerde hier jeden Check scheitern lassen.
PGC=$(compose ps -q postgres 2>/dev/null | head -1)
if command -v docker >/dev/null 2>&1 && [ -n "$PGC" ]; then
	psql_exec() { docker exec -i "$PGC" "$@"; }
else
	psql_exec() { compose exec -T postgres "$@"; }
fi

psql_query() {
	psql_exec psql -X -U root -d "$DB_NAME" -tAc "$1" 2>/dev/null | tr -d '\r' || true
}

reset_hint() {
	echo ""
	echo "Behebung: Stack stoppen, BEIDE Volume-Verzeichnisse loeschen und frisch starten:"
	echo "  ./shutdown.sh"
	echo "  sudo rm -rf ${DB_DATA:-./volumes/postgres-okm7} ${OKM_DATA:-./volumes/okm7}"
	echo "  ./startup.sh"
	echo "(OpenKM spielt die Default-Daten nur beim allerersten Repository-Aufbau ein.)"
}

# Phase 1: Warten, bis Postgres erreichbar ist
printf "Warte auf Postgres "
pg_up=
for i in $(seq 1 24); do
	if [ "$(psql_query "SELECT 1")" = "1" ]; then
		pg_up=yes
		break
	fi
	printf "."
	sleep 5
done
echo
if [ -z "$pg_up" ]; then
	echo "Postgres nicht erreichbar. Diagnose (Fehlerausgabe des letzten Versuchs):"
	psql_exec psql -X -U root -d "$DB_NAME" -tAc "SELECT 1" || true
	echo "Spaeter erneut versuchen: ./import-translation.sh"
	exit 1
fi

# Phase 2: Fruehwarnung - die Workaround-Tabelle aus db/01-init.sh muss
# existieren, BEVOR OpenKM initialisiert. Fehlt sie, wurde das Postgres-
# Datenverzeichnis ohne den Fix angelegt (z. B. Reste eines frueheren
# Versuchs); OpenKMs default.sql wuerde dann komplett zurueckrollen und
# okmAdmin/Rollen/MIME-Types wuerden dauerhaft fehlen.
tbl=$(psql_query "SELECT count(*) FROM information_schema.tables WHERE table_name='okm_entity_tenant'")
if [ "$tbl" != "1" ]; then
	echo "FEHLER: Tabelle okm_entity_tenant fehlt - das Postgres-Datenverzeichnis"
	echo "wurde ohne den Workaround aus db/01-init.sh initialisiert (Init-Skripte"
	echo "laufen nur bei leerem Datenverzeichnis)."
	reset_hint
	exit 1
fi

# Phase 3: Warten, bis OpenKM beim allerersten Start das Schema angelegt und
# die eigenen Uebersetzungen (en-GB/es-ES) importiert hat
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

# Phase 4: Kaputt initialisierte Datenbank erkennen (default.sql wurde
# zurueckgerollt, z. B. duplicate key nach unterbrochenem Erststart)
users=$(psql_query "SELECT count(*) FROM okm_user")
if [ -z "$users" ] || [ "$users" -eq 0 ]; then
	echo "FEHLER: Die Datenbank ist initialisiert, enthaelt aber keine Benutzer -"
	echo "OpenKMs default.sql wurde zurueckgerollt (siehe erste ERROR-Zeile im"
	echo "postgres-Log). Ein Login ist mit diesem Stand nicht moeglich."
	reset_hint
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
psql_exec psql -X -U root -d "$DB_NAME" -q -v ON_ERROR_STOP=1 --single-transaction < "$SQL"
echo "Import fertig: $(psql_query "SELECT count(*) FROM okm_translation WHERE tr_language='de-DE'") Eintraege (de-DE)"

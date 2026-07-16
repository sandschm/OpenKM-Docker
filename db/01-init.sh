#!/bin/bash
set -e
export PGPASSWORD=$POSTGRES_PASSWORD;
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
  CREATE USER $APP_DB_USER WITH PASSWORD '$APP_DB_PASS';
  CREATE DATABASE $APP_DB_NAME WITH OWNER $APP_DB_USER ENCODING 'UTF8';
  GRANT ALL PRIVILEGES ON DATABASE $APP_DB_NAME TO $APP_DB_USER;
EOSQL

# Workaround fuer einen Bug in OpenKM 7.0.2 CE: default.sql (im WAR) fuegt in
# OKM_ENTITY_TENANT ein, aber nichts in der Community Edition legt diese
# Tabelle an (kein Hibernate-Entity, kein CREATE-Skript - vermutlich ein
# Ueberbleibsel der Professional-Edition). Da das komplette default.sql in
# EINER Transaktion laeuft, rollt der Fehler sonst ALLE Default-Daten zurueck
# (okmAdmin-User, Rollen, MIME-Types) und ein Login ist unmoeglich.
# Die Tabelle wird von der CE nie gelesen - sie muss nur die INSERTs annehmen.
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$APP_DB_NAME" <<-EOSQL
  CREATE TABLE okm_entity_tenant (
    etn_id     integer PRIMARY KEY,
    etn_entity varchar(64),
    etn_tenant integer,
    etn_type   varchar(16)
  );
  ALTER TABLE okm_entity_tenant OWNER TO $APP_DB_USER;
EOSQL

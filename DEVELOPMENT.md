# Entwicklung und Wartung

Hintergrundwissen fuer alle, die an diesem Projekt etwas aendern wollen -
warum es so gebaut ist, wie man eine neue OpenKM-Version einpflegt und wie
man eine Aenderung testet. Die Betriebsanleitung steht in der
[README.md](README.md).

> Inoffizielles Community-Projekt, OpenKM ist eine Marke der OpenKM S.L.

## Woher das Wissen stammt

OpenKM ist seit Version 7 Closed Source; es gibt keine offizielle
Docker-Dokumentation. Die Grundlage dieses Projekts ist der offizielle
`OKMInstaller.jar` (von openkm.com): Aus ihm stammen die Download-URLs,
das Zip-Passwort, die Datenbank-Dialekte, die Konfigurationsvorlagen und
die systemd-Units, die hier durch supervisord-Programme ersetzt sind.
Wer den Installer erneut analysieren will, findet die relevanten Klassen
unter `com/openkm/installer/` (`Installer70`, `Config`, `LinuxUtils`) und
die Vorlagen unter `okm-7.0/` im Jar.

Technisch ist OpenKM 7 eine Spring-Boot-1.5-Anwendung als WAR in einem
von OpenKM angepassten Tomcat 9.

## Aufbau in Stichworten

- **Image**: Temurin 11 (OpenKM 7 braucht Java 11), Tomcat-Bundle und WAR
  werden beim Build geladen und gegen gepinnte MD5-Summen geprueft.
- **Prozesse**: `supervisord` als PID 1 (root) startet Tomcat als
  unprivilegierten User `openkm`, dazu `Xvfb :1` und `freshclam -d`.
- **Konfiguration**: `files/entrypoint.sh` erzeugt beim ersten
  Container-Start `${catalina.home}/openkm.properties` aus
  Umgebungsvariablen.
- **Datenbank**: Postgres mit `db/01-init.sh` (User, Datenbank und ein
  Workaround, siehe unten).
- **Sprache**: `import-translation.sh` spielt die deutsche UI-Uebersetzung
  ein, idempotent, aufgerufen von `startup.sh`.

## Designentscheidungen

Punkte, die beim Aendern leicht kaputtgehen - jeweils mit dem Grund:

- **`openkm.properties` statt Konfiguration im Image.** OpenKM laedt die
  Datei ueber `spring.config.location`; Spring Boot 1.5 wertet sie
  *zusaetzlich* zur eingebauten `application.properties` aus. Dort stehen
  sowohl `spring.*`- als auch OpenKM-eigene `system.*`-Schluessel.
- **Die Datei wird nur erzeugt, wenn sie fehlt.** Ihre Existenz ist der
  "schon konfiguriert"-Marker. Ein neuer Container erzeugt sie neu, ein
  Restart behaelt sie.
- **Der Entrypoint chownt das Repository-Volume.** Bind-Mounts ueberdecken
  die im Build gesetzte Ownership; ein frisch von Docker angelegtes
  Host-Verzeichnis gehoert root, und Tomcat laeuft als `openkm`.
- **`CATALINA_OPTS`, nicht `JAVA_OPTS`,** fuer JVM-Flags: die `setenv.sh`
  des Bundles haengt ihre Defaults *hinter* `JAVA_OPTS` an, das letzte
  `-Xmx` gewinnt. `CATALINA_OPTS` wertet `catalina.sh` danach aus.
- **Xvfb** laeuft dauerhaft, weil OpenKM `soffice` pro Konvertierung selbst
  startet und dafuer ein Display braucht (`DISPLAY=:1` kommt aus der
  `setenv.sh` des Bundles).
- **`docker exec` statt `docker-compose exec -T`** in
  `import-translation.sh`: fruehe Compose-v2-Versionen kennen das
  `-T`-Flag bei `exec` nicht, wodurch jede Pruefung stillschweigend
  scheitert.
- **Workaround-Tabelle in `db/01-init.sh`.** OpenKMs `default.sql` schreibt
  in `OKM_ENTITY_TENANT`, eine Tabelle, die die Community Edition nirgends
  anlegt (vermutlich ein Rest der Professional Edition). Das Skript laeuft
  in einer Transaktion - ohne die Tabelle rollt alles zurueck, inklusive
  `okmAdmin`, Rollen und MIME-Types. Das Projekt legt sie deshalb vorab an;
  gelesen wird sie von der CE nie.

## Neue OpenKM-Version einpflegen

1. Pruefen, welche Versionen aktuell sind - der Installer nennt sie in
   `com/openkm/installer/Config.class` (`OKM_70_LAST`, `TOMCAT_90_VERSION`).
2. Neue Pruefsummen ermitteln:

   ```bash
   # Tomcat-Bundle: MD5 selbst berechnen
   curl -sSL -O https://download.openkm.com/ce/tomcat/tomcat-<VER>.zip
   md5sum tomcat-<VER>.zip           # macOS: md5 -q

   # OpenKM: die mitgelieferte md5sum.txt uebernehmen
   curl -sSL -O https://download.openkm.com/ce/openkm/openkm-<VER>.zip
   unzip -P community -o openkm-<VER>.zip md5sum.txt -d files/
   ```

3. In `Dockerfile.openkm` die ARGs anpassen: `TOMCAT_VERSION`,
   `TOMCAT_MD5`, `OKM_VERSION`.
4. `version` (Image-Tag) und die Versionsangaben in `README.md`
   aktualisieren.
5. Bauen und wie unten testen. Aendert OpenKM ein Artefakt still, schlaegt
   der Build an der MD5-Pruefung fehl - das ist gewollt.

Bei einem Sprung auf eine neue Minor-Version zusaetzlich pruefen, ob der
`OKM_ENTITY_TENANT`-Bug noch existiert (siehe unten) und ob die
Konfigurationsschluessel unveraendert sind - die Vorlagen im Installer
(`okm-7.0/db/*`) sind die Referenz.

## Aenderungen testen

Immer gegen **leere** Volumes testen, sonst wird die Erstinitialisierung
nicht durchlaufen:

```bash
./shutdown.sh
sudo rm -rf ./volumes/postgres-okm7 ./volumes/okm7   # bzw. Pfade aus der .env
./build.sh
./startup.sh
```

Das `sudo` ist bei rootful Docker noetig: Das Postgres-Datenverzeichnis
gehoert der Container-UID 999 und hat Modus 0700. Ohne `sudo` bleibt es
teilweise stehen - und ein nicht leeres Datenverzeichnis ist genau die
Ursache des unten beschriebenen Initialisierungsproblems. Danach
kontrollieren, dass beide Verzeichnisse wirklich verschwunden sind.

Danach die drei Dinge pruefen, die erfahrungsgemaess brechen:

```bash
PG=$(docker compose -f docker-compose-openkm.yml ps -q postgres)

# 1. Default-Daten vorhanden? (muss 1 sein - sonst ist default.sql zurueckgerollt)
docker exec -i "$PG" psql -U root -d okmdb -tAc "SELECT count(*) FROM okm_user;"

# 2. Erster echter Fehler im Postgres-Log (sollte leer bleiben)
docker compose -f docker-compose-openkm.yml logs postgres | grep -m1 ERROR

# 3. Login (302 auf /openkm/ = ok, auf /openkm/login?error=1 = falsch)
curl -s -o /dev/null -w "%{redirect_url}\n" \
  -d "username=okmAdmin&password=admin&selectedLanguage=de-DE" \
  http://localhost:8000/openkm/login
```

Zusaetzlich: `http://localhost:8000/openkm/login` aufrufen und pruefen, ob
"Deutsch" im Sprach-Dropdown steht (dann lief der Uebersetzungsimport).

Fuer einen erneuten Uebersetzungsimport ohne kompletten Reset:
`FORCE=yes ./import-translation.sh`.

## Wenn etwas schiefgeht

Das haeufigste Fehlerbild ist eine kaputt initialisierte Datenbank:
Im Postgres-Log steht ein erster ERROR (`relation "okm_entity_tenant" does
not exist` oder `duplicate key`), gefolgt von einer langen Kaskade
`current transaction is aborted, commands ignored until end of transaction
block`. Der Login schlaegt dann fehl und der Zustand repariert sich nicht
von selbst, weil OpenKM die Default-Daten nur beim allerersten
Repository-Aufbau einspielt. `import-translation.sh` erkennt das beim
Start und bricht mit Anleitung ab; Behebung ist immer der Reset beider
Volume-Verzeichnisse (siehe oben).

Ursache ist fast immer ein **nicht leeres** Postgres-Datenverzeichnis beim
ersten Start - dann laufen die Skripte aus `docker-entrypoint-initdb.d`
nicht. Auch zu beachten: Wird der Stack ueber eine Oberflaeche wie
Portainer deployt, kann sich der relative Mount `./db` auf ein anderes
Verzeichnis aufloesen als erwartet.

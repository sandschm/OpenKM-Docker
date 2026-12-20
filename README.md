# OpenKM 7.0.6 Community Edition – Docker

> Inoffizielles Community-Projekt, OpenKM ist eine Marke der OpenKM S.L.

Docker-Projekt fuer den Betrieb von OpenKM 7.0.6 CE mit PostgreSQL.
OpenKM 7 ist eine Spring-Boot-Anwendung (WAR) in einem von OpenKM
angepassten Tomcat; die gesamte Konfiguration laeuft ueber eine einzige
`openkm.properties`, die der Container beim ersten Start aus
Umgebungsvariablen erzeugt.

## Komponenten

- **openkm** (Image `openkm:7.0.6`, lokal gebaut):
  - Basis `eclipse-temurin:11-jdk-jammy` (Ubuntu 22.04, Temurin Java 11)
  - OpenKM-Tomcat-Bundle 9.0.125 unter `/usr/local/tomcat`
    (Symlink auf `/usr/local/tomcat-9.0.125`), `openkm.war` als Kontext
    `/openkm`, ROOT-Webapp leitet dorthin um
  - `supervisord` (PID 1, root) startet drei Dienste:
    - Tomcat via `catalina.sh run` als User `openkm`
    - `Xvfb :1` – virtuelles Display, das LibreOffice fuer
      Dokumentkonvertierungen braucht (`DISPLAY=:1` kommt aus der
      `setenv.sh` des Bundles)
    - `freshclam -d` – haelt die ClamAV-Signaturen aktuell
  - Zusatzpakete: LibreOffice (+ deutsches Sprachpaket und Woerterbuch),
    Tesseract-OCR (deu/eng/osd), ImageMagick, Ghostscript, Poppler,
    ffmpeg, wkhtmltopdf, ClamAV; Locale `de_DE.UTF-8`
- **postgres** (`postgres:16`) mit Init-Skript `db/01-init.sh`
  (legt DB-User, Datenbank und eine Workaround-Tabelle an, siehe unten)

## Herkunft der Artefakte

Das Repository enthaelt keine OpenKM-Binaries. Der Image-Build laedt sie
von den Download-URLs des offiziellen Installers (Internetzugang beim
`./build.sh` noetig) und verifiziert sie gegen gepinnte Pruefsummen:

- Tomcat-Bundle: `https://download.openkm.com/ce/tomcat/tomcat-9.0.125.zip`
  (OpenKM-eigenes Bundle: angepasste `server.xml`/`setenv.sh`,
  ROOT-Redirect, `plugins/`-Ordner) - Pruefsumme als `TOMCAT_MD5`-ARG
  im Dockerfile
- OpenKM-WAR: `https://download.openkm.com/ce/openkm/openkm-7.0.6.zip`
  (Zip-Passwort `community`) - Pruefsumme in `files/md5sum.txt`

Aendert OpenKM ein Artefakt auf dem Server, schlaegt der Build fehl,
statt still etwas anderes zu installieren.

## Projektstruktur

```
new/
├── Dockerfile.openkm            Image-Definition
├── docker-compose-openkm.yml    Stack: postgres + openkm
├── build.sh                     Image bauen (openkm:<version> + :latest)
├── startup.sh                   Stack starten (sourcet .env, importiert Uebersetzung)
├── shutdown.sh                  Stack stoppen (sourcet .env)
├── import-translation.sh        deutsche UI-Uebersetzung importieren (idempotent)
├── .env                         Konfiguration + Geheimnisse (nicht im Git)
├── .env.example                 Vorlage fuer die .env
├── version                      OpenKM-Version (Image-Tag)
├── db/01-init.sh                Postgres-Erstinitialisierung
└── files/
    ├── md5sum.txt               erwartete Pruefsumme des openkm.war
    ├── entrypoint.sh            erzeugt openkm.properties, startet supervisord
    ├── dict-de_DE-frami_*.oxt   deutsches LibreOffice-Woerterbuch
    ├── OpenKM_7.1_de-DE.sql     deutsche UI-Uebersetzung
    ├── tomcat/logback.xml       Logging-Konfiguration
    └── supervisor/              supervisord.conf + Programme (tomcat, xvfb, freshclam)
```

## Verwendung

Voraussetzung: Docker mit Compose - die Skripte erkennen automatisch,
ob das `docker compose`-Plugin oder das Standalone-`docker-compose`
installiert ist.

```bash
cp .env.example .env       # einmalig: Konfiguration/Geheimnisse anlegen
./build.sh                 # Image bauen
./startup.sh               # Stack starten
./shutdown.sh              # Stack stoppen
```

- Web-UI: `http://<host>:8000/` (leitet auf `/openkm` um; Landing-Page ist
  das KCenter, das Desktop-UI ist dort verlinkt)
- Standard-Login: `okmAdmin` / `admin`
- Postgres ist zusaetzlich auf Port 5432 erreichbar

## Konfiguration

### Umgebungsvariablen

Alle Werte stehen in der `.env` (Vorlage: `.env.example`). `startup.sh` und
`shutdown.sh` sourcen die Datei und reichen die Variablen via
`docker-compose-openkm.yml` in die Container. Die `.env` enthaelt
Geheimnisse und liegt deshalb in der `.gitignore`.

| Variable | Default | Beschreibung |
|---|---|---|
| `OKM_DATA` | `./volumes/okm7` | Host-Pfad des OpenKM-Repositories (Dokumente, Suchindex, Cache) |
| `DB_DATA` | `./volumes/postgres-okm7` | Host-Pfad der Postgres-Daten |
| `DB_TYPE` | `postgresql` | Datenbanktyp: `postgresql`, `mariadb` oder `mysql` |
| `DB_HOST` | `postgres` | DB-Host (Compose-Servicename) |
| `DB_NAME` | `okmdb` | Datenbankname |
| `DB_USER` | – | DB-User (wird vom Init-Skript angelegt) |
| `DB_PASSWD` | – | DB-Passwort |
| `DB_CREATE` | leer | Gesetzt = Hibernate legt das Schema an (`ddl-auto=create-only`). Nur beim ersten Start noetig; bleibt es gesetzt, loggt Hibernate bei jeder Container-Neuerstellung harmlose `already exists`-Fehler |
| `MAIL_HOST` | – | SMTP-Server (Mail ist nur konfiguriert, wenn alle fuenf `MAIL_*`-Werte gesetzt sind) |
| `MAIL_PORT` | – | SMTP-Port |
| `MAIL_USER` | – | SMTP-Benutzer |
| `MAIL_PASSWD` | – | SMTP-Passwort |
| `MAIL_FROM` | – | Absenderadresse |
| `CATALINA_OPTS` | leer | Zusaetzliche JVM-Flags, z. B. `-Xms2048m -Xmx8192m`. Bundle-Default ist `-Xms1024m -Xmx4096m`. (`JAVA_OPTS` eignet sich nicht: die `setenv.sh` des Bundles haengt ihre Defaults dahinter an, das letzte `-Xmx` gewinnt) |

Hinweise zu Passwoertern: Sonderzeichen wie `$`, `&`, `#` sind auf allen
Ebenen sicher. Nur Sequenzen der Form `${...}` vermeiden (Spring wuerde sie
als Platzhalter aufloesen) sowie einfache Anfuehrungszeichen im DB-Passwort
(landet als SQL-Literal in `db/01-init.sh`).

### Generierte openkm.properties

`files/entrypoint.sh` erzeugt beim **ersten Start eines Containers**
`/usr/local/tomcat/openkm.properties` – nur wenn die Datei noch nicht
existiert. Nach `docker-compose down`/`up` (neuer Container) wird sie aus
den dann gesetzten Umgebungsvariablen neu erzeugt; ein reiner Restart
behaelt sie. OpenKM laedt die Datei ueber `spring.config.location`
zusaetzlich zur eingebauten `application.properties` und liest daraus
sowohl `spring.*`- als auch OpenKM-eigene Schluessel.

Enthaltene Werte:

| Schluessel | Wert |
|---|---|
| `spring.jpa.properties.hibernate.dialect` | je nach `DB_TYPE`, z. B. `com.openkm.db.dialect.PostgreSQL94Dialect` |
| `spring.jpa.hibernate.ddl-auto` | `create-only` (mit `DB_CREATE`) bzw. `none` |
| `spring.datasource.driver-class-name` / `url` / `username` / `password` | JDBC-Verbindung aus `DB_*` |
| `logback.config` | `logback.xml` (im Tomcat-Root) |
| `spring.jpa.properties.hibernate.search.analyzer` | `org.apache.lucene.analysis.de.GermanAnalyzer` (deutsche Volltextsuche) |
| `system.imagemagick.convert` | `/usr/bin/convert` |
| `system.openoffice.program` | `/usr/bin/soffice` |
| `system.openoffice.dictionary` | deutsches Woerterbuch im Tomcat-Root |
| `system.ocr` | `/usr/bin/tesseract ${fileIn} ${fileOut}` |
| `system.ocr.rotate` | `0;90;180;270;` |
| `system.antivir` | `/usr/bin/clamscan` |
| `system.ghostscript` | `/usr/bin/gs` |
| `system.pdfimages` | `/usr/bin/pdfimages ...` |
| `spring.mail.*` | SMTP-Konfiguration aus `MAIL_*` (nur wenn gesetzt) |

Die `system.*`-Werte lassen sich nachtraeglich in der Admin-UI unter
*Administration > Configuration* anpassen – dort bei Bedarf auch
`system.html2pdf=/usr/bin/wkhtmltopdf` fuer HTML→PDF-Konvertierung.

### Persistenz

| Volume | Container-Pfad | Inhalt |
|---|---|---|
| `OKM_DATA` | `/usr/local/tomcat/repository` | Datastore (Dokumente), Lucene-Index, Cache, Temp |
| `DB_DATA` | `/var/lib/postgresql/data` | PostgreSQL-Daten |

Der Entrypoint setzt beim Start die Ownership des Repository-Volumes auf
den User `openkm` – frisch von Docker angelegte Host-Verzeichnisse gehoeren
sonst root und Tomcat koennte nicht schreiben.

## Bekannte Punkte

- **Bug in OpenKM 7.0.2 CE:** Das `default.sql` im WAR fuegt in die Tabelle
  `OKM_ENTITY_TENANT` ein, die von der Community Edition nirgends angelegt
  wird. Da das Skript in einer Transaktion laeuft, gingen sonst ALLE
  Default-Daten verloren (u. a. der `okmAdmin`-Login und alle MIME-Types).
  `db/01-init.sh` legt die Tabelle deshalb beim ersten Postgres-Start vorab
  an - das setzt ein **leeres** Postgres-Datenverzeichnis voraus
  (`docker-entrypoint-initdb.d`-Skripte laufen nur dann).

  **Symptom einer kaputt initialisierten Datenbank:** Das postgres-Log
  zeigt einen ersten ERROR (`relation "okm_entity_tenant" does not exist`
  oder `duplicate key` nach einem unterbrochenen Erststart), gefolgt von
  einer langen Kaskade `current transaction is aborted, commands ignored
  until end of transaction block` fuer die `OKM_MIME_TYPE`-Inserts. Der
  Login schlaegt dann fehl, und der Zustand repariert sich nicht von
  selbst, da OpenKM die Default-Daten nur beim allerersten
  Repository-Aufbau einspielt. `import-translation.sh` (laeuft bei jedem
  `./startup.sh`) erkennt beide Faelle und bricht mit Anleitung ab.

  Behebung: Stack stoppen, BEIDE Volume-Verzeichnisse loeschen und frisch
  starten:

  ```bash
  ./shutdown.sh
  sudo rm -rf ./volumes/postgres-okm7 ./volumes/okm7   # bzw. Pfade aus der .env
  ./startup.sh
  ```

  Das `sudo` ist bei rootful Docker noetig - das Postgres-Datenverzeichnis
  gehoert der Container-UID 999 und hat Modus 0700. Bleibt es teilweise
  stehen, tritt derselbe Fehler beim naechsten Start wieder auf.
- ClamAV laedt die Signaturdatenbank erst beim ersten `freshclam`-Lauf
  (~250 MB) – bis dahin schlagen Virenscans fehl.
- **Deutsche UI-Uebersetzung:** `startup.sh` ruft `import-translation.sh`
  auf, das `files/OpenKM_7.1_de-DE.sql` in die Datenbank einspielt
  (idempotent; beim allerersten Start wartet es, bis OpenKM das Schema
  angelegt hat). Die Uebersetzung deckt frontend, kcenter, extension und
  mobile ab; die Sprache erscheint danach sofort im Login-Dropdown.
  Reimport erzwingen: `FORCE=yes ./import-translation.sh`.

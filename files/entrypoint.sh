#!/usr/bin/env bash
set -e

TOMCAT_HOME=/usr/local/tomcat
CFG=$TOMCAT_HOME/openkm.properties

# Die openkm.properties wird nur beim ersten Start erzeugt. OpenKM laedt die
# Datei ueber spring.config.location=file:${catalina.home}/openkm.properties
# und liest daraus sowohl spring.*- als auch system.*-Schluessel.
if test -f "$CFG"; then
	echo "container is already configured ..."
else
	# Schema nur beim ersten Start anlegen (DB_CREATE setzen), danach weglassen
	if [ ! -z "${DB_CREATE}" ]; then
		HBM2DDL=create-only
		echo "creating new schema"
	else
		HBM2DDL=none
		echo "using existing database"
	fi

	DB_TYPE=${DB_TYPE:-postgresql}
	DB_HOST=${DB_HOST:-postgres}
	DB_NAME=${DB_NAME:-okmdb}

	# Dialekte/Treiber wie im OKMInstaller (Installer70 + okm-7.0/db/*)
	case "$DB_TYPE" in
		postgresql)
			SQL_DIALECT=com.openkm.db.dialect.PostgreSQL94Dialect
			DRIVER_CLASS=org.postgresql.Driver
			DB_URL="jdbc:postgresql://${DB_HOST}:5432/${DB_NAME}"
			;;
		mariadb)
			SQL_DIALECT=com.openkm.db.dialect.MySQL5InnoDBDialect
			DRIVER_CLASS=org.mariadb.jdbc.Driver
			DB_URL="jdbc:mariadb://${DB_HOST}:3306/${DB_NAME}?useSSL=false&autoReconnect=true&useUnicode=true&characterEncoding=UTF8"
			;;
		mysql)
			SQL_DIALECT=com.openkm.db.dialect.MySQL5InnoDBDialect
			DRIVER_CLASS=com.mysql.cj.jdbc.Driver
			DB_URL="jdbc:mysql://${DB_HOST}:3306/${DB_NAME}?autoReconnect=true&useUnicode=true&characterEncoding=UTF8&serverTimezone=CET&nullNamePatternMatchesAll=true"
			;;
		*)
			echo "unknown DB_TYPE: $DB_TYPE (supported: postgresql, mariadb, mysql)"
			exit 1
			;;
	esac
	echo "configured for $DB_TYPE"

	cat > "$CFG" <<-EOF
	# OpenKM Hibernate configuration values
	spring.jpa.properties.hibernate.dialect=${SQL_DIALECT}
	spring.jpa.hibernate.ddl-auto=${HBM2DDL}

	# Database
	spring.datasource.driver-class-name=${DRIVER_CLASS}
	spring.datasource.url=${DB_URL}
	spring.datasource.username=${DB_USER}
	spring.datasource.password=${DB_PASSWD}

	# Logback configuration file
	logback.config=logback.xml

	# German search analyzer
	spring.jpa.properties.hibernate.search.analyzer=org.apache.lucene.analysis.de.GermanAnalyzer

	# Initial configuration - Linux
	system.imagemagick.convert=/usr/bin/convert
	system.openoffice.program=/usr/bin/soffice
	system.openoffice.dictionary=/usr/local/tomcat/dict-de_DE-frami_2017-01-12.oxt
	system.ocr=/usr/bin/tesseract \${fileIn} \${fileOut}
	system.ocr.rotate=0;90;180;270;
	system.antivir=/usr/bin/clamscan
	system.ghostscript=/usr/bin/gs
	system.pdfimages=/usr/bin/pdfimages -j -f \${firstPage} -l \${lastPage} \${fileIn} \${imageRoot}
	EOF

	# Mail nur konfigurieren, wenn alle MAIL_*-Werte gesetzt sind
	if [ ! -z "${MAIL_HOST}" ] && [ ! -z "${MAIL_USER}" ] && [ ! -z "${MAIL_PASSWD}" ] && [ ! -z "${MAIL_PORT}" ] && [ ! -z "${MAIL_FROM}" ]; then
		cat >> "$CFG" <<-EOF

		# Mail
		spring.mail.host=${MAIL_HOST}
		spring.mail.port=${MAIL_PORT}
		spring.mail.username=${MAIL_USER}
		spring.mail.password=${MAIL_PASSWD}
		spring.mail.from=${MAIL_FROM}
		spring.mail.properties.mail.smtp.auth=true
		EOF
		echo "configured mail"
	else
		echo "no mail configured"
	fi

	chown openkm "$CFG"
	echo "container configured, files written"
fi

# X11-Socket-Verzeichnis fuer Xvfb anlegen - Xvfb laeuft als User openkm
# und darf /tmp/.X11-unix nicht selbst erstellen (euid != 0)
mkdir -p /tmp/.X11-unix
chmod 1777 /tmp/.X11-unix

# Bind-Mounts ueberdecken das chown aus dem Image-Build: Ownership des
# Repository-Volumes bei jedem Start sicherstellen (Entrypoint laeuft als root).
# Ein frisch von Docker angelegtes Host-Verzeichnis gehoert sonst root und
# Tomcat (User openkm) koennte datastore/index/cache nicht anlegen.
REPO=$TOMCAT_HOME/repository
if [ -d "$REPO" ] && [ "$(stat -c %U "$REPO")" != "openkm" ]; then
	chown -R openkm "$REPO"
	echo "fixed ownership of $REPO"
fi

exec /usr/bin/supervisord -c /etc/supervisor/supervisord.conf

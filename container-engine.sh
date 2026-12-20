#!/usr/bin/env bash
# Gemeinsame Erkennung der Container-Engine - wird von build.sh, startup.sh,
# shutdown.sh und import-translation.sh ge-sourcet, nicht direkt ausgefuehrt.
#
# Setzt ENGINE (docker oder podman). Docker hat Vorrang, wenn beides
# installiert ist; CONTAINER_ENGINE=podman (Umgebung oder .env) erzwingt
# die Wahl. detect_compose setzt zusaetzlich COMPOSE.

if [ -n "$CONTAINER_ENGINE" ]; then
	ENGINE=$CONTAINER_ENGINE
elif command -v docker >/dev/null 2>&1; then
	ENGINE=docker
elif command -v podman >/dev/null 2>&1; then
	ENGINE=podman
else
	echo "Weder 'docker' noch 'podman' gefunden."
	exit 1
fi

case "$ENGINE" in
	docker|podman) ;;
	*)
		echo "Unbekannte CONTAINER_ENGINE: $ENGINE (erlaubt: docker, podman)"
		exit 1
		;;
esac
if ! command -v "$ENGINE" >/dev/null 2>&1; then
	echo "CONTAINER_ENGINE=$ENGINE gesetzt, aber '$ENGINE' ist nicht installiert."
	exit 1
fi

# "podman compose" ruft einen externen Provider auf (docker-compose oder
# podman-compose) und meldet das bei jedem Aufruf - hier nur Laerm.
export PODMAN_COMPOSE_WARNING_LOGS=false

# Compose als Plugin/Subkommando ("docker compose", "podman compose") oder
# als Standalone-Programm ("docker-compose", "podman-compose") - je nachdem,
# was da ist.
detect_compose() {
	if $ENGINE compose version >/dev/null 2>&1; then
		COMPOSE="$ENGINE compose"
	elif command -v "$ENGINE-compose" >/dev/null 2>&1; then
		COMPOSE="$ENGINE-compose"
	else
		echo "Weder '$ENGINE compose' noch '$ENGINE-compose' gefunden."
		exit 1
	fi
}

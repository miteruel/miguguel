#!/bin/sh
# Arranque de MiGuguel en el contenedor (Wine). MODO=completo: panel web y MCP. MODO=mcp: MCP por stdio.
set -eu

APP=/opt/miguguel
MODO="${MODO:-completo}"

# Configuración del contenedor. Las rutas de Windows se resuelven con la unidad Z: de Wine (Z:\ es la raíz de Linux).
# Los datos van al volumen /data y el código se lee de /codigo (montado en solo lectura).
cat > "$APP/MiGuguel.ini" <<'INI'
[General]
Puerto=8080
RutaBaseDatos=Z:\data\miguguel.db
Bandeja=0
SemanticaActiva=0
ResumenesActivos=0
EntidadesActivas=0
PermitirEjecucion=0
INI

export WINEDEBUG=-all WINEPREFIX=/root/.wine
cd "$APP"

# El comando de Wine de 64 bits: según la versión del paquete es wine64 o wine (en Debian, wine64 no siempre está en el PATH).
WINE="$(command -v wine64 || command -v wine || true)"
if [ -z "$WINE" ]; then
  echo "No se encuentra Wine (wine64 ni wine) en la imagen. Reconstruye la imagen con docker compose build." >&2
  exit 3
fi

# El servidor necesita stdin abierto: con Bandeja=0 se detiene cuando stdin llega a fin de fichero.
server() {
  tail -f /dev/null | "$WINE" MiGuguel.exe
}

case "$MODO" in
  completo)
    # El servidor escucha solo en 127.0.0.1 dentro del contenedor; socat lo expone en 8081 para el host.
    socat TCP-LISTEN:8081,fork,reuseaddr TCP:127.0.0.1:8080 &
    server
    ;;
  mcp)
    # Servidor en segundo plano y puente stdio en primer plano (el cliente MCP habla por stdin/stdout).
    server &
    until curl -s -o /dev/null http://127.0.0.1:8080/estado; do sleep 1; done
    exec "$WINE" MiguguelPuente.exe
    ;;
  *)
    echo "MODO no válido: $MODO (usa completo o mcp)" >&2
    exit 2
    ;;
esac

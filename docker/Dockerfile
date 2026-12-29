# Imagen de MiGuguel para Linux: ejecuta el MiGuguel.exe de paquete\ bajo Wine.
# Requisito previo: haber generado paquete\ con distribuir.cmd (en Windows, con RAD Studio). Aquí no se compila nada.
# Construir (desde la raíz del proyecto):  docker compose -f docker/docker-compose.yml build
FROM debian:bookworm-slim

ENV DEBIAN_FRONTEND=noninteractive \
    WINEDEBUG=-all \
    WINEPREFIX=/root/.wine

# Wine 64 bits para el programa y el puente. El paquete wine crea el comando /usr/bin/wine64 (sin él no existe en el PATH).
# socat reenvía el puerto del panel; curl sirve para esperar al servidor.
RUN apt-get update \
 && apt-get install -y --no-install-recommends wine wine64 socat curl ca-certificates \
 && rm -rf /var/lib/apt/lists/*

# Prefijo de Wine creado al construir la imagen, para que el arranque sea rápido.
RUN wineboot -i || true

COPY paquete/ /opt/miguguel/
COPY docker/entrypoint.sh /usr/local/bin/miguguel-entrypoint
RUN chmod +x /usr/local/bin/miguguel-entrypoint

WORKDIR /opt/miguguel
EXPOSE 8081

# MODO=completo (panel web + MCP) o MODO=mcp (MCP por stdio). Ver docker/README.md.
ENTRYPOINT ["/usr/local/bin/miguguel-entrypoint"]

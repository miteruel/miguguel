# Copyright: Antonio Alcazar Ruiz 2026
# Cambia texto en fuentes (.pas, .dpr, .dproj, .md...) conservando el BOM y el fin de línea, o crea un .pas nuevo con BOM.
# Sustituye a tools\editar-pas.ps1 cuando las rutas de Windows dentro del JSON dan problemas (no lo quita).
#
# Uso:
#   python tools\editar-fuente.py cambios.py
#       cambios.py define CAMBIOS = [(archivo, antes, despues), ...]. Cada «antes» debe aparecer exactamente una vez
#       en su archivo; si alguno no encaja, no se escribe ningún archivo y sale con 1. Escribe los textos con \n:
#       el script los adapta al fin de línea del archivo. Usar cadenas r'...' para rutas de Windows.
#   python tools\editar-fuente.py --nuevo <ruta destino> <archivo con el contenido>
#       Crea el archivo destino con BOM UTF-8 y fin de línea CRLF (el de los .pas del proyecto). Falla si ya existe.
#       No lo registra en el .dpr ni en el .dproj.
#
# Límites: supone UTF-8 (no vale para construir.cmd, que es cp1252); un archivo con fines de línea mezclados sale
# entero en CRLF.
import sys, runpy, collections, os

BOM = b'\xef\xbb\xbf'


def leer_texto(ruta):
    datos = open(ruta, 'rb').read()
    bom = datos.startswith(BOM)
    texto = (datos[3:] if bom else datos).decode('utf-8')
    return texto, bom


def crear_nuevo(destino, origen):
    if os.path.exists(destino):
        print(f'FALLA {destino}: ya existe; no se sobrescribe')
        return 1
    texto, _ = leer_texto(origen)
    texto = texto.replace('\r\n', '\n').replace('\n', '\r\n')
    carpeta = os.path.dirname(os.path.abspath(destino))
    if not os.path.isdir(carpeta):
        print(f'FALLA {destino}: no existe la carpeta {carpeta}')
        return 1
    with open(destino, 'xb') as f:
        f.write(BOM + texto.encode('utf-8'))
    print('creado', destino)
    return 0


def aplicar_cambios(archivo_cambios):
    spec = runpy.run_path(archivo_cambios)
    por_archivo = collections.OrderedDict()
    for archivo, antes, despues in spec['CAMBIOS']:
        por_archivo.setdefault(archivo, []).append((antes, despues))
    pendientes = {}
    fallo = False
    for archivo, cambios in por_archivo.items():
        if not os.path.isfile(archivo):
            print(f'FALLA {archivo}: no existe')
            fallo = True
            continue
        texto, bom = leer_texto(archivo)
        crlf = '\r\n' in texto
        texto = texto.replace('\r\n', '\n')
        for antes, despues in cambios:
            antes = antes.replace('\r\n', '\n')
            despues = despues.replace('\r\n', '\n')
            n = texto.count(antes)
            if n != 1:
                print(f'FALLA {archivo}: {n} apariciones de: {antes[:70]!r}')
                fallo = True
                continue
            texto = texto.replace(antes, despues)
        if crlf:
            texto = texto.replace('\n', '\r\n')
        pendientes[archivo] = (BOM if bom else b'') + texto.encode('utf-8')
    if fallo:
        print('No se ha escrito ningún archivo.')
        return 1
    for archivo, datos in pendientes.items():
        with open(archivo, 'wb') as f:
            f.write(datos)
        print('ok', archivo)
    return 0


def main(args):
    if len(args) == 3 and args[0] == '--nuevo':
        return crear_nuevo(args[1], args[2])
    if len(args) == 1 and not args[0].startswith('--'):
        return aplicar_cambios(args[0])
    print(__doc__ or 'Uso: python tools\\editar-fuente.py cambios.py | --nuevo <destino> <contenido>')
    return 2


if __name__ == '__main__':
    sys.stdout.reconfigure(encoding='utf-8')
    sys.exit(main(sys.argv[1:]))

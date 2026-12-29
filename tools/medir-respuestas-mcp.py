# Copyright: Antonio Alcazar Ruiz 2026
# Mide el tamaño de la respuesta de cada herramienta MCP de solo lectura que no pide más argumento que «root».
# Sirve para decidir el tope de tamaño de las respuestas (tarea T7 / A6) y para comparar antes y después de ponerlo.
#
# Uso:  python tools\medir-respuestas-mcp.py [--puerto 8095] [--root miguguel] [--salida informe.md] [--json datos.json]
#
# Solo contra una copia aislada (tools\copia-en-vivo.ps1), nunca contra el 8080: se niega a usar ese puerto.
# Elige las herramientas por lo que anuncia tools/list: readOnlyHint, riesgo «low», sin el permiso proceso:ejecutar y sin
# más argumentos obligatorios que root. Llama a cada una una vez, con root y nada más, y apunta caracteres, líneas,
# tiempo y si respondió con error. Los tokens son una estimación a 4 caracteres por token, no una medida.
import argparse, json, sys, time, urllib.request

# Fuera: lo que escribe, lanza procesos, habla con otra máquina o consume mensajes (leer el buzón los marca como leídos).
PERMISOS_EXCLUIDOS = {'proceso:ejecutar', 'disco:escribir', 'indice:escribir', 'base:mantenimiento',
                      'buzon:leer', 'buzon:escribir', 'red:pareja', 'gugu:sobres'}


def llamar(url, metodo, params, espera=200):
    cuerpo = json.dumps({'jsonrpc': '2.0', 'id': 1, 'method': metodo, 'params': params}).encode('utf-8')
    pet = urllib.request.Request(url, data=cuerpo, headers={'Content-Type': 'application/json'})
    with urllib.request.urlopen(pet, timeout=espera) as r:
        return json.loads(r.read().decode('utf-8'))


def listar(url):
    herramientas, cursor = [], None
    while True:
        r = llamar(url, 'tools/list', {'cursor': cursor} if cursor else {})
        herramientas += r['result']['tools']
        cursor = r['result'].get('nextCursor')
        if not cursor:
            return herramientas


def elegible(h):
    meta = h.get('_meta', {})
    anot = h.get('annotations', {})
    requeridos = set(h.get('inputSchema', {}).get('required', []))
    return (anot.get('readOnlyHint') is True and meta.get('miguguel/riesgo') == 'low'
            and not (set(meta.get('miguguel/permisos', [])) & PERMISOS_EXCLUIDOS)
            and requeridos <= {'root'})


def main():
    p = argparse.ArgumentParser()
    p.add_argument('--puerto', type=int, default=8095)
    p.add_argument('--root', default='miguguel')
    p.add_argument('--salida')
    p.add_argument('--json')
    a = p.parse_args()
    if a.puerto == 8080:
        print('El 8080 es el servidor del usuario: mide sobre una copia aislada.')
        return 2
    url = f'http://127.0.0.1:{a.puerto}/mcp?herramientas=todas'  # todas, no solo las esenciales que se anuncian por defecto
    todas = listar(url)
    elegidas = [h for h in todas if elegible(h)]
    filas = []
    for h in elegidas:
        nombre = h['name']
        args = {'root': a.root} if 'root' in h.get('inputSchema', {}).get('properties', {}) else {}
        t0 = time.time()
        try:
            r = llamar(url, 'tools/call', {'name': nombre, 'arguments': args})
            if 'error' in r:
                texto, error = r['error'].get('message', ''), True
            else:
                partes = r['result'].get('content', [])
                texto = ''.join(c.get('text', '') for c in partes)
                error = bool(r['result'].get('isError'))
        except Exception as e:  # tiempo agotado o conexión cerrada: se apunta y se sigue
            texto, error = f'EXCEPCIÓN: {e}', True
        seg = time.time() - t0
        filas.append({'herramienta': nombre, 'caracteres': len(texto), 'lineas': texto.count('\n') + 1,
                      'segundos': round(seg, 2), 'error': error, 'inicio': texto[:120].replace('\n', ' ')})
        print(f'{nombre:32} {len(texto):>8} {seg:6.1f}s{"  ERROR" if error else ""}', flush=True)
    filas.sort(key=lambda f: -f['caracteres'])
    if a.json:
        with open(a.json, 'w', encoding='utf-8') as f:
            json.dump({'total_herramientas': len(todas), 'medidas': filas}, f, ensure_ascii=False, indent=1)
    if a.salida:
        with open(a.salida, 'w', encoding='utf-8') as f:
            f.write(f'Herramientas anunciadas: {len(todas)}; medidas: {len(filas)}\n\n')
            f.write('| Herramienta | Caracteres | Tokens (est.) | Líneas | Segundos | Error |\n|---|---:|---:|---:|---:|---|\n')
            for x in filas:
                f.write(f"| `{x['herramienta']}` | {x['caracteres']:,} | {x['caracteres'] // 4:,} | {x['lineas']:,} | "
                        f"{x['segundos']} | {'sí' if x['error'] else ''} |\n".replace(',', '.'))
    print(f'Anunciadas {len(todas)}, medidas {len(filas)}.')
    return 0


if __name__ == '__main__':
    sys.stdout.reconfigure(encoding='utf-8')
    sys.exit(main())

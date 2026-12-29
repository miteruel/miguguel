# Copyright: Antonio Alcazar Ruiz 2026
"""Mide cuánto retiene la base la sincronización de la tabla de vectores (vec0) y cuánto tardaría tocar solo lo que cambia.

Crea una base sintética en una carpeta temporal nueva (nunca abre la del usuario), con la tabla embeddings y la vec0 del mismo
esquema que MiGuguel, simula que unos archivos cambian (sus vectores viejos quedan huérfanos) y cronometra las dos formas.
Al final comprueba que las dos dejan la tabla igual. Borra lo que crea.

Uso: python -X utf8 tools/medir-vectores.py [--vectores 100000] [--cambiados 300] [--lote 50] [--carpeta <donde crearla>]
"""
import argparse, os, random, shutil, sqlite3, tempfile, time

p = argparse.ArgumentParser()
p.add_argument('--vectores', type=int, default=100000)
p.add_argument('--cambiados', type=int, default=300)
p.add_argument('--lote', type=int, default=50)
p.add_argument('--carpeta', default=None)
a = p.parse_args()
DIM = 768
MODELO = 'nomic-embed-text'
RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
carpeta = tempfile.mkdtemp(prefix='mg-vectores-', dir=a.carpeta)


def abrir():
    c = sqlite3.connect(os.path.join(carpeta, 'v.db'), isolation_level=None)
    c.enable_load_extension(True)
    c.load_extension(os.path.join(RAIZ, 'vec0.dll'))
    c.execute('PRAGMA journal_mode=WAL')
    c.execute('PRAGMA synchronous=NORMAL')
    return c


def medir(nombre, accion):
    t = time.perf_counter()
    r = accion()
    ms = (time.perf_counter() - t) * 1000
    print(f'  {nombre:<58}{ms:10.0f} ms')
    return r, ms


def en_transaccion(c, sentencias):
    c.execute('BEGIN')
    for sql, valores in sentencias:
        c.execute(sql, valores)
    c.execute('COMMIT')


def vector(r):
    # Unos bytes al azar y el resto repetidos: números válidos, y se genera rápido.
    import struct
    base = struct.pack('<16f', *[r.uniform(-1, 1) for _ in range(16)])
    return base * (DIM // 16)


def rellenar(c, desde, cuantos, r, en_vec):
    c.execute('BEGIN')
    for i in range(desde, desde + cuantos):
        v = vector(r)
        fila = c.execute('INSERT INTO embeddings VALUES (?,?,0,?,?,?)', (i, MODELO, DIM, v, '2026-01-01')).lastrowid
        if en_vec:
            c.execute('INSERT INTO vec_x (rowid, embedding) VALUES (?,?)', (fila, v))
    c.execute('COMMIT')


def cambiar(c, r, siguiente):
    """Como reindexar unos archivos: los vectores viejos salen de embeddings (no de vec0) y entran los nuevos en las dos."""
    viejos = r.sample([f[0] for f in c.execute('SELECT rowid FROM embeddings ORDER BY rowid')], a.cambiados)
    c.execute('BEGIN')
    c.executemany('DELETE FROM embeddings WHERE rowid = ?', [(v,) for v in viejos])
    c.execute('COMMIT')
    rellenar(c, siguiente, a.cambiados, r, True)


def iguales(c):
    x = {f[0] for f in c.execute('SELECT rowid FROM vec_x_rowids')}
    y = {f[0] for f in c.execute('SELECT rowid FROM embeddings')}
    muestra = random.Random(1).sample(sorted(y), 200)
    mismos = all(c.execute('SELECT embedding FROM vec_x WHERE rowid=?', (m,)).fetchone() ==
                 c.execute('SELECT vector FROM embeddings WHERE rowid=?', (m,)).fetchone() for m in muestra)
    return x == y and mismos


try:
    r = random.Random(7)
    c = abrir()
    c.execute('CREATE TABLE embeddings (fragmento_id INTEGER NOT NULL, modelo TEXT NOT NULL, indice INTEGER NOT NULL DEFAULT 0,'
              ' dimension INTEGER NOT NULL, vector BLOB NOT NULL, fecha TEXT NOT NULL, PRIMARY KEY (fragmento_id, modelo, indice))')
    c.execute(f'CREATE VIRTUAL TABLE vec_x USING vec0(embedding float[{DIM}] distance_metric=cosine)')
    print(f'{a.vectores} vectores de {DIM}; cambian {a.cambiados}; SQLite {sqlite3.sqlite_version}')
    medir('preparar la base', lambda: rellenar(c, 1, a.vectores, r, True))

    print('Ahora: si el recuento no coincide, se rehace entera')
    cambiar(c, r, a.vectores + 1)
    c.close(); c = abrir()
    total = 0
    (n, ms) = medir('contar la tabla de vectores', lambda: c.execute('SELECT COUNT(*) FROM vec_x').fetchone()[0]); total += ms
    (m, ms) = medir('contar embeddings', lambda: c.execute(
        'SELECT COUNT(*) FROM embeddings WHERE modelo = ? AND dimension = ?', (MODELO, DIM)).fetchone()[0]); total += ms
    assert n != m, 'el cambio simulado no provoca la reconstrucción'
    total += medir('vaciar', lambda: en_transaccion(c, [('DELETE FROM vec_x', ())]))[1]
    total += medir('volver a llenar', lambda: en_transaccion(c, [(
        'INSERT INTO vec_x (rowid, embedding) SELECT rowid, vector FROM embeddings WHERE modelo = ? AND dimension = ?', (MODELO, DIM))]))[1]
    print(f'  TOTAL, con la base retenida de principio a fin: {total / 1000:.1f} s · tabla correcta: {iguales(c)}')

    print(f'Solo lo que cambia, en pasos de {a.lote}')
    cambiar(c, r, 2 * a.vectores)
    c.close(); c = abrir()
    sobran, m1 = medir('buscar los que sobran', lambda: [f[0] for f in c.execute(
        'SELECT rowid FROM vec_x_rowids WHERE rowid NOT IN (SELECT rowid FROM embeddings WHERE modelo = ?)', (MODELO,))])
    faltan, m2 = medir('buscar los que faltan', lambda: [f[0] for f in c.execute(
        'SELECT rowid FROM embeddings WHERE modelo = ? AND rowid NOT IN (SELECT rowid FROM vec_x_rowids)', (MODELO,))])
    pasos = []
    for i in range(0, len(sobran), a.lote):
        t = time.perf_counter()
        en_transaccion(c, [('DELETE FROM vec_x WHERE rowid = ?', (f,)) for f in sobran[i:i + a.lote]])
        pasos.append((time.perf_counter() - t) * 1000)
    print(f'  borrar los {len(sobran)} que sobran: {sum(pasos):.0f} ms en {len(pasos)} pasos; el más largo, {max(pasos):.0f} ms; faltaban {len(faltan)}')
    print(f'  TOTAL {(m1 + m2 + sum(pasos)) / 1000:.2f} s; lo máximo que se retiene de una vez: {max([m1, m2] + pasos):.0f} ms · tabla correcta: {iguales(c)}')
    c.close()
finally:
    shutil.rmtree(carpeta, ignore_errors=True)

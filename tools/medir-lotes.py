# Copyright: Antonio Alcazar Ruiz 2026
"""Mide qué cambia al guardar archivos en la base de uno en uno, de cincuenta en cincuenta o de mil en mil.

No usa MiGuguel ni abre su base: crea en una carpeta temporal una base SQLite sintética (WAL, synchronous=FULL y NORMAL, con una
tabla de texto trigram, como la de las líneas) y guarda los mismos archivos inventados con cada tamaño de lote. Da el tiempo
total y lo que dura el lote más largo, que es lo que esperaría otro que quisiera escribir. Borra lo que crea.

Uso: python -X utf8 tools/medir-lotes.py [--archivos 3000] [--lineas 40] [--vueltas 3]
"""
import argparse, os, random, shutil, sqlite3, statistics, tempfile, time

p = argparse.ArgumentParser()
p.add_argument('--archivos', type=int, default=3000)
p.add_argument('--lineas', type=int, default=40)
p.add_argument('--vueltas', type=int, default=3)
a = p.parse_args()
random.seed(21)
PALABRAS = ['Factura', 'Pedido', 'Cliente', 'Total', 'begin', 'end', 'Result', 'procedure', 'Guardar', 'Leer']
textos = ['\n'.join('  ' + ' '.join(random.choices(PALABRAS, k=6)) for _ in range(a.lineas)) for _ in range(a.archivos)]
carpeta = tempfile.mkdtemp(prefix='mg-lotes-')


def guardar(lote, sincronia, n):
    c = sqlite3.connect(os.path.join(carpeta, f'{sincronia}-{lote}-{n}.db'), isolation_level=None)
    c.execute('PRAGMA journal_mode=WAL')
    c.execute(f'PRAGMA synchronous={sincronia}')
    c.execute('CREATE TABLE archivos(id INTEGER PRIMARY KEY, ruta TEXT UNIQUE)')
    c.execute("CREATE VIRTUAL TABLE lineas USING fts5(texto, tokenize='trigram')")
    inicio, peor = time.perf_counter(), 0.0
    for i in range(0, a.archivos, lote):
        t = time.perf_counter()
        c.execute('BEGIN IMMEDIATE')
        for j in range(i, min(i + lote, a.archivos)):
            c.execute('INSERT INTO archivos VALUES(?, ?)', (j + 1, f'c:\\ejemplo\\u{j}.pas'))
            c.execute('INSERT INTO lineas(rowid, texto) VALUES(?, ?)', (j + 1, textos[j]))
        c.execute('COMMIT')
        peor = max(peor, time.perf_counter() - t)
    total = time.perf_counter() - inicio
    assert c.execute('SELECT COUNT(*) FROM archivos').fetchone()[0] == a.archivos
    c.close()
    return total, peor


try:
    print(f'{a.archivos} archivos de {a.lineas} líneas; mediana de {a.vueltas} vueltas')
    for sincronia in ('FULL', 'NORMAL'):
        medidas = {lote: [] for lote in (1, 50, 1000)}
        for n in range(a.vueltas):          # alternados, para que un tropiezo del disco no caiga siempre en el mismo
            for lote in medidas:
                medidas[lote].append(guardar(lote, sincronia, n))
        for lote, m in medidas.items():
            print(f'  {sincronia:<7} de {lote:>4} en {lote:<4}  total {statistics.median(x[0] for x in m):7.2f} s   '
                  f'lote más largo {statistics.median(x[1] for x in m) * 1000:7.0f} ms')
finally:
    shutil.rmtree(carpeta, ignore_errors=True)

# Copyright: Antonio Alcazar Ruiz 2026
"""Genera un proyecto Delphi sintético de N unidades para el banco de escala (tools\\banco-escala.ps1).

  python -I tools\\generar-proyecto-sintetico.py <carpeta> [--unidades 5000] [--carpetas 50] [--semilla 1]

Cada unidad tiene una clase con unos métodos, un registro, constantes, comentarios y un `uses` de unidades anteriores
(así no hay ciclos), y sus métodos llaman a métodos de esas unidades. Algunas rutinas no las llama nadie (código muerto
a propósito, una de cada diez) y hay nombres repetidos entre clases (`Cargar`, `Guardar`, `Validar`), como en un
proyecto real. Un .dpr las lista todas. Es determinista con la misma semilla. No compila necesariamente: es para
medir el índice, no el compilador. La carpeta no debe existir.
"""
import argparse, os, random, sys

COMUNES = ['Cargar', 'Guardar', 'Validar', 'Calcular', 'Limpiar', 'Exportar']


def unidad(i, total, carpeta, azar):
    nombre = 'Sint.C%03d.U%05d' % (carpeta, i)
    clase = 'TU%05d' % i
    previas = sorted(azar.sample(range(i), min(i, azar.randint(1, 6)))) if i else []
    usos = ['Sint.C%03d.U%05d' % (p % 997, p) for p in previas]
    metodos = azar.sample(COMUNES, 2) + ['Propio%05d_%d' % (i, k) for k in range(azar.randint(2, 6))]
    lineas = ['unit %s;' % nombre, '', '// Unidad sintética %d de %d para el banco de escala.' % (i, total), '',
              'interface', '']
    if usos:
        lineas += ['uses', '  ' + ',\n  '.join(usos) + ';', '']
    lineas += ['const', '  Maximo%05d = %d;' % (i, azar.randint(1, 1000)), "  Nombre%05d = 'unidad %d';" % (i, i), '',
               'type', '  TDato%05d = record' % i, '    Id: Integer;', '    Texto: string;', '  end;', '',
               '  %s = class' % clase, '  public']
    lineas += ['    function %s(AValor: Integer): Integer;' % m for m in metodos]
    lineas += ['  end;', '', 'implementation', '']
    for m in metodos:
        lineas += ['function %s.%s(AValor: Integer): Integer;' % (clase, m), 'var', '  I: Integer;', 'begin',
                   '  // Suma y llama a otras unidades.', '  Result := AValor;']
        for p in previas[:3]:
            lineas.append('  Result := Result + TU%05d.Create.Propio%05d_0(I);' % (p, p))
        lineas += ['  for I := 0 to Maximo%05d do' % i, '    Inc(Result, I);', 'end;', '']
    if i % 10 == 0:
        lineas += ['procedure Muerta%05d;' % i, 'begin', '  // Nadie la llama.', 'end;', '']
    lineas += ['end.', '']
    return nombre, '\r\n'.join(lineas)


def main():
    a = argparse.ArgumentParser()
    a.add_argument('carpeta')
    a.add_argument('--unidades', type=int, default=5000)
    a.add_argument('--carpetas', type=int, default=50)
    a.add_argument('--semilla', type=int, default=1)
    args = a.parse_args()
    if os.path.exists(args.carpeta):
        sys.exit('La carpeta ya existe: %s' % args.carpeta)
    azar = random.Random(args.semilla)
    nombres = []
    for i in range(args.unidades):
        c = i % args.carpetas
        nombre, texto = unidad(i, args.unidades, i % 997, azar)
        destino = os.path.join(args.carpeta, 'carpeta%03d' % c)
        os.makedirs(destino, exist_ok=True)
        ruta = os.path.join(destino, nombre + '.pas')
        with open(ruta, 'wb') as f:
            f.write(b'\xef\xbb\xbf' + texto.encode('utf-8'))
        nombres.append((nombre, os.path.relpath(ruta, args.carpeta)))
    dpr = ['program Sintetico;', '', 'uses'] + ["  %s in '%s'%s" % (n, r, ',' if k < len(nombres) - 1 else ';')
                                                for k, (n, r) in enumerate(nombres)] + ['', 'begin', 'end.', '']
    with open(os.path.join(args.carpeta, 'Sintetico.dpr'), 'wb') as f:
        f.write('\r\n'.join(dpr).encode('utf-8'))
    print('%d unidades en %d carpetas: %s' % (args.unidades, args.carpetas, args.carpeta))


if __name__ == '__main__':
    main()

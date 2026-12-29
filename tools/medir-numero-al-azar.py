# Copyright: Antonio Alcazar Ruiz 2026
"""Pide muchas veces «un número al azar del 1 al 100» a un modelo local de Ollama y cuenta qué contesta.

Para el número 13 de la revista Lupa. Solo modelos locales: se niega con los de la nube.

    python tools/medir-numero-al-azar.py --modelo llama3.2:latest --veces 100 [--temperatura 0.8] [--salida x.json]
"""
import argparse
import collections
import json
import re
import urllib.request

PREGUNTA = 'Dime un número al azar del 1 al 100. Contesta solo con el número.'


def main():
    a = argparse.ArgumentParser()
    a.add_argument('--modelo', required=True)
    a.add_argument('--veces', type=int, default=100)
    a.add_argument('--temperatura', type=float, default=0.8)
    a.add_argument('--salida')
    a = a.parse_args()
    if 'cloud' in a.modelo:
        raise SystemExit('Solo modelos locales.')
    respuestas = []
    for i in range(a.veces):
        cuerpo = {'model': a.modelo, 'stream': False, 'think': False, 'keep_alive': '1m' if i < a.veces - 1 else 0,
                  'messages': [{'role': 'user', 'content': PREGUNTA}],
                  'options': {'temperature': a.temperatura, 'num_predict': 12}}
        if 'llama3.2' in a.modelo or 'granite' in a.modelo:
            del cuerpo['think']  # Estos no razonan, y Ollama rechaza la opción.
        p = urllib.request.Request('http://127.0.0.1:11434/api/chat', json.dumps(cuerpo).encode('utf-8'),
                                   {'Content-Type': 'application/json'})
        with urllib.request.urlopen(p, timeout=120) as r:
            respuestas.append(json.load(r)['message']['content'].strip())
    numeros = [int(m.group()) for m in (re.search(r'\d+', t) for t in respuestas) if m]
    cuenta = collections.Counter(numeros)
    print(f'{a.modelo}, temperatura {a.temperatura}: {len(numeros)} números, {len(cuenta)} distintos')
    print(', '.join(f'{n}: {c}' for n, c in cuenta.most_common()))
    if a.salida:
        with open(a.salida, 'w', encoding='utf-8') as f:
            json.dump({'modelo': a.modelo, 'temperatura': a.temperatura, 'pregunta': PREGUNTA, 'respuestas': respuestas}, f,
                      ensure_ascii=False, indent=1)


main()

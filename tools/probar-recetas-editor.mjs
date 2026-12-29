// Copyright: Antonio Alcazar Ruiz 2026
// Maneja el editor de /recetas/editar en Edge sin ventana, por su protocolo de depuracion (sin paquetes de npm).
// Lo lanza tools\probar-recetas.ps1. Uso: node probar-recetas-editor.mjs <url base> <puerto de depuracion> [carpeta de capturas]
import { writeFileSync } from 'node:fs';
const [base, puerto, capturas] = process.argv.slice(2);
let fallos = 0;
const comprobar = (que, bien, detalle = '') => {
  if (!bien) fallos++;
  console.log((bien ? 'OK    ' : 'FALLO ') + que + (bien || !detalle ? '' : '\n      ' + detalle));
};
const pausa = (ms) => new Promise((r) => setTimeout(r, ms));
let pagina;
for (let i = 0; i < 40 && !pagina; i++) {
  try { pagina = (await (await fetch(`http://127.0.0.1:${puerto}/json`)).json()).find((p) => p.type === 'page'); } catch { /* aun arranca */ }
  if (!pagina) await pausa(250);
}
if (!pagina) { console.log('FALLO Edge no responde'); process.exit(1); }
const ws = new WebSocket(pagina.webSocketDebuggerUrl);
await new Promise((r) => { ws.onopen = r; });
let id = 0;
const espera = new Map();
const errores = [];
ws.onmessage = (m) => {
  const d = JSON.parse(m.data);
  if (d.id) { espera.get(d.id)(d); espera.delete(d.id); return; }
  if (d.method === 'Runtime.exceptionThrown') errores.push(d.params.exceptionDetails.exception?.description || d.params.exceptionDetails.text);
  if (d.method === 'Log.entryAdded' && d.params.entry.level === 'error') errores.push(d.params.entry.text + ' ' + (d.params.entry.url || ''));
  if (d.method === 'Page.javascriptDialogOpening') enviar('Page.handleJavaScriptDialog', { accept: true });
};
const enviar = (method, params = {}) => new Promise((r) => { espera.set(++id, r); ws.send(JSON.stringify({ id, method, params })); });
const js = async (expression) => {
  const r = await enviar('Runtime.evaluate', { expression, returnByValue: true, awaitPromise: true });
  if (!r.result) throw new Error(JSON.stringify(r.error));
  if (r.result.exceptionDetails) throw new Error(r.result.exceptionDetails.exception?.description || expression);
  return r.result.result.value;
};
const hasta = async (expresion, ms = 20000) => {
  for (const fin = Date.now() + ms; Date.now() < fin; await pausa(150)) { try { if (await js(`!!(${expresion})`)) return true; } catch { /* cambia de pagina */ } }
  return false;
};
const ir = async (ruta) => {
  await enviar('Page.navigate', { url: base + ruta });
  await pausa(300);
  return hasta("document.readyState === 'complete'");
};
const foto = async (nombre) => {
  if (!capturas) return;
  const r = await enviar('Page.captureScreenshot', { format: 'png' });
  writeFileSync(`${capturas}/${nombre}.png`, Buffer.from(r.result.data, 'base64'));
};
const teclear = (selector, texto) => js(`(() => { const c = document.querySelector(${JSON.stringify(selector)}); c.focus(); c.value = ${JSON.stringify(texto)};
  c.dispatchEvent(new Event('input', { bubbles: true })); })()`);
const pasos = () => js("JSON.stringify(Blockly.getMainWorkspace().getAllBlocks(true).map(b => b.type))").then(JSON.parse);

for (const m of ['Page', 'Runtime', 'Log']) await enviar(m + '.enable');
await enviar('Emulation.setDeviceMetricsOverride', { width: 1400, height: 1000, deviceScaleFactor: 1, mobile: false });

await ir('/recetas/editar?plantilla=dia');
comprobar('el editor dibuja la plantilla', await hasta("window.Blockly && document.querySelectorAll('#receta-lienzo .blocklyDraggable').length > 5"));
await foto('editor-plantilla');
await ir('/recetas/editar');
await hasta("window.Blockly && Blockly.getMainWorkspace()");
comprobar('la receta vacia solo tiene el inicio', (await pasos()).join() === 'mi_inicio', (await pasos()).join());
await teclear('#receta-buscar', 'codigo dificil');
await pausa(400);
await foto('editor-buscar');
await js("document.getElementById('receta-buscar').dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true, cancelable: true }))");
comprobar('Enter en el buscador engancha la herramienta', (await pasos()).join() === 'mi_inicio,mg_codigo_dificil', (await pasos()).join());
comprobar('el panel pide sus datos y no pide el trabajo', await js("/limit/.test(document.getElementById('receta-panel').textContent) && !/root/.test([...document.querySelectorAll('#receta-panel label')].map(l => l.textContent).join())"));
await js(`(() => { const l = [...document.querySelectorAll('#receta-panel label')].find(x => x.textContent.startsWith('limit'));
  const c = l.querySelector('input'); c.value = '3'; c.dispatchEvent(new Event('input', { bubbles: true })); })()`);
comprobar('el bloque ensena el dato', await js("Blockly.getMainWorkspace().getBlocksByType('mg_codigo_dificil')[0].getFieldValue('RESUMEN')") === 'limit: 3');
await js("Blockly.serialization.blocks.append({ type: 'mg_capas', x: 400, y: 300 }, Blockly.getMainWorkspace()) && true");
await pausa(300);
comprobar('un bloque sin enganchar se avisa', await js("/sin enganchar.*1/.test(document.getElementById('receta-estado').textContent)"), await js("document.getElementById('receta-estado').textContent"));
await teclear('input[name=nombre]', 'Hecha en el editor');
await foto('editor-panel');
// Con setTimeout: el clic abre una pregunta y cambia de pagina, y la llamada se quedaria sin respuesta.
await js("setTimeout(() => document.querySelector('#receta-formulario button[type=submit]').click(), 0) && true");
comprobar('se guarda y vuelve al editor', await hasta("location.search.includes('guardada=1') && document.readyState === 'complete' && window.Blockly && Blockly.getMainWorkspace()"));
comprobar('vuelve con sus pasos y sin el suelto', (await pasos()).join() === 'mi_inicio,mg_codigo_dificil', (await pasos()).join());
comprobar('y con el dato', await js("JSON.parse(document.getElementById('receta-definicion').value).pasos[0].argumentos.limit") === '3');
await js("document.documentElement.setAttribute('data-theme', 'dark')");
await pausa(400);
await foto('editor-oscuro');

await ir('/recetas');
await foto('lista');
await js("[...document.querySelectorAll('.receta')].find(s => s.textContent.includes('Del guion')).querySelector('form').requestSubmit()");
comprobar('el informe llega al final paso a paso', await hasta("document.getElementById('receta-fin')", 60000));
comprobar('sin huecos y con un resultado por paso', await js("!document.querySelector('.receta-hueco') && document.querySelectorAll('.receta-paso').length === 3"));
comprobar('el resumen de arriba se pone al dia solo', await js("/Frente al informe del/.test(document.getElementById('receta-resumen').textContent) && !/Faltan pasos/.test(document.getElementById('receta-resumen').textContent)"), await js("document.getElementById('receta-resumen').textContent"));
await foto('informe');
await ir('/recetas/informe?informe=2');
await foto('informe-cambios');
await js('history.back(), true');
await hasta("document.getElementById('receta-fin')");
await ir('/mi-dia');
await foto('mi-dia');
await js('history.back(), true');
await hasta("document.getElementById('receta-fin')");
const html = await js(`(async () => { const crear = URL.createObjectURL; let blob; URL.createObjectURL = b => (blob = b, 'about:blank#x');
  HTMLAnchorElement.prototype.click = () => {}; document.getElementById('receta-descargar').click(); URL.createObjectURL = crear; return blob.text(); })()`);
comprobar('el informe descargado va entero y sin restos de htmx', html.includes('</html>') && !/hx-get|<script/.test(html) && html.includes('codigo_dificil'));
comprobar('la consola queda sin errores', errores.length === 0, errores.join(' | '));
ws.close();
process.exit(fallos ? 1 : 0);

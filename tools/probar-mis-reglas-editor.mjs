// Copyright: Antonio Alcazar Ruiz 2026
// Maneja el editor de /mis-reglas/editar en Edge sin ventana, por su protocolo de depuracion (sin paquetes de npm).
// Lo lanza tools\probar-mis-reglas.ps1. Uso: node probar-mis-reglas-editor.mjs <url base> <puerto de depuracion> [carpeta de capturas]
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
const tipos = () => js("Blockly.getMainWorkspace().getAllBlocks(true).map(b => b.type).join()");
const listo = "document.readyState === 'complete' && window.Blockly && Blockly.getMainWorkspace() && document.querySelectorAll('#regla-botones button').length";

for (const m of ['Page', 'Runtime', 'Log']) await enviar(m + '.enable');
await enviar('Emulation.setDeviceMetricsOverride', { width: 1400, height: 1000, deviceScaleFactor: 1, mobile: false });

await ir('/mis-reglas/editar?plantilla=pantallas');
comprobar('el editor dibuja el ejemplo', await hasta(listo) && (await tipos()) === 'mr_inicio,mr_ruta,mr_usa', await tipos());
comprobar('con sus valores', await js("Blockly.getMainWorkspace().getBlocksByType('mr_usa')[0].getFieldValue('VALOR')") === 'FireDAC.*');
await foto('regla-ejemplo');
await ir('/mis-reglas/editar?sobre=codigo');
await hasta(listo);
await js("document.querySelectorAll('#regla-botones button')[3].click()");
await js("document.querySelectorAll('#regla-botones button')[1].click()");
comprobar('los botones enganchan al final', (await tipos()) === 'mr_inicio,mr_rutina,mr_usa', await tipos());
await js(`(() => { const e = Blockly.getMainWorkspace(); e.getBlocksByType('mr_rutina')[0].setFieldValue(1, 'VALOR');
  const u = e.getBlocksByType('mr_usa')[0]; u.setFieldValue('System.Classes', 'VALOR'); u.setFieldValue('NO', 'NO');
  e.getBlocksByType('mr_inicio')[0].setFieldValue('proyecto', 'TRABAJO');
  Blockly.serialization.blocks.append({ type: 'mr_ruta', x: 500, y: 300 }, e); })()`);
await pausa(300);
comprobar('un bloque sin enganchar se avisa', await js("/sin enganchar.*1/.test(document.getElementById('regla-estado').textContent)"), await js("document.getElementById('regla-estado').textContent"));
await js("(() => { document.querySelector('input[name=nombre]').value = 'Hecha en el editor'; })()");
// Con setTimeout: el clic abre una pregunta y cambia de pagina, y la llamada se quedaria sin respuesta.
await js("setTimeout(() => document.querySelector('#regla-formulario button[type=submit]').click(), 0) && true");
comprobar('se guarda y vuelve al editor', await hasta("location.search.includes('guardada=1') && " + listo));
comprobar('vuelve igual y sin el suelto', await js("document.getElementById('regla-definicion').value") ===
  '{"sobre":"codigo","trabajo":"proyecto","condiciones":[{"tipo":"rutina","valor":"1","no":false},{"tipo":"usa","valor":"System.Classes","no":true}]}',
  await js("document.getElementById('regla-definicion').value"));
comprobar('y debajo sale lo que la cumple', await hasta("/Ventana\\.pas/.test(document.querySelector('details')?.textContent || '')"));
await foto('regla-guardada');
await ir('/mis-reglas');
await hasta("document.querySelectorAll('[hx-trigger=load] details').length > 1");
await foto('reglas-lista');
await ir('/atencion');
await hasta("document.querySelector('form[action=\"/mis-reglas/visto\"]')");
await foto('reglas-atencion');
comprobar('sin errores en la consola', errores.length === 0, errores.join(' | '));
ws.close();
process.exit(fallos ? 1 : 0);

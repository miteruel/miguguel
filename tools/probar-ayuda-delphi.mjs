// Copyright: Antonio Alcazar Ruiz 2026
// «Ayuda de Delphi» en el menú de la selección del visor, con Edge sin ventana. Lo lanza probar-ayuda-delphi.ps1 -Navegador.
// node probar-ayuda-delphi.mjs <puerto> <puerto de depuracion> <perfil> <carpeta de capturas>
import { spawn } from 'node:child_process';
import { writeFileSync } from 'node:fs';

const [puerto, depuracion, perfil, capturas] = process.argv.slice(2);
const edge = spawn(process.env['ProgramFiles(x86)'] + '\\Microsoft\\Edge\\Application\\msedge.exe', ['--headless=new', '--disable-gpu',
  '--remote-debugging-port=' + depuracion, '--user-data-dir=' + perfil, '--window-size=1200,800', 'about:blank']);
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
let pagina;
for (let i = 0; i < 60 && !pagina; i++) {
  await espera(250);
  try { pagina = (await (await fetch(`http://127.0.0.1:${depuracion}/json`)).json()).find((x) => x.type === 'page'); } catch { /* aún no */ }
}
const ws = new WebSocket(pagina.webSocketDebuggerUrl);
await new Promise((r) => { ws.onopen = r; });
let n = 0;
const pendientes = {};
ws.onmessage = (m) => { const d = JSON.parse(m.data); pendientes[d.id]?.(d.result); };
const pedir = (method, params = {}) => new Promise((r) => { pendientes[++n] = r; ws.send(JSON.stringify({ id: n, method, params })); });
const evaluar = async (expression) => (await pedir('Runtime.evaluate', { expression, returnByValue: true })).result.value;
const captura = async (nombre) => writeFileSync(`${capturas}/${nombre}.png`, Buffer.from((await pedir('Page.captureScreenshot')).data, 'base64'));
const ir = async (ruta) => { await pedir('Page.navigate', { url: `http://127.0.0.1:${puerto}${ruta}` }); await espera(1500); };
let fallos = 0;
const comprobar = (que, bien, dato = '') => { if (!bien) fallos++; console.log(`${bien ? 'OK   ' : 'FALLO'}    ${que}${bien ? '' : ' -> ' + dato}`); };

/** Doble clic de verdad en la aparición número cual de una palabra de una línea y «Ayuda de Delphi»; devuelve el texto de la caja. */
async function dobleClic(linea, palabra, cual = 0) {
  const punto = JSON.parse(await evaluar(`(() => {
    const cod = document.querySelector('#L${linea} .cod'); const r = document.createRange();
    const paseo = document.createTreeWalker(cod, NodeFilter.SHOW_TEXT); let quedan = ${cual};
    while (paseo.nextNode()) { let i = -1;
      while ((i = paseo.currentNode.data.indexOf('${palabra}', i + 1)) >= 0) if (quedan-- === 0) {
        r.setStart(paseo.currentNode, i); r.setEnd(paseo.currentNode, i + ${palabra.length});
        const c = r.getBoundingClientRect(); return JSON.stringify({ x: c.x + c.width / 2, y: c.y + c.height / 2 }); } }
    return 'null'; })()`));
  for (const clickCount of [1, 2]) {
    for (const type of ['mousePressed', 'mouseReleased']) await pedir('Input.dispatchMouseEvent', { type, ...punto, button: 'left', clickCount });
  }
  await espera(300);
  const boton = `document.querySelector('#menu-seleccion [data-accion="ayuda"]')`;
  if (!(await evaluar(`!!(${boton} && ${boton}.offsetHeight)`))) return '';
  if (palabra === 'TStringList') await captura('menu');
  await evaluar(`${boton}.click()`);
  await espera(900);
  return evaluar(`(document.querySelector('.ayuda-linea') || {}).innerText || ''`);
}

await ir('/archivo/ver?id=1');
let caja = await dobleClic(5, 'TStringList');
comprobar('TStringList abre su ayuda bajo la línea', /System\.Classes\.TStringList/.test(caja) && /list of strings/.test(caja), caja);
await captura('visor');
caja = await dobleClic(6, 'TList');
comprobar('TList<string> enseña primero la genérica', /Generics\.Collections\.TList[\s\S]*Classes\.TList/.test(caja), caja);
comprobar('solo queda una caja abierta', (await evaluar(`document.querySelectorAll('.ayuda-linea').length`)) === 1);
caja = await dobleClic(10, 'Add');
comprobar('Una.Add abre el de TStringList', /TStringList\.Add/.test(caja), caja);
await captura('miembro');
caja = await dobleClic(10, 'Format');
comprobar('Format abre la suya', /System\.SysUtils\.Format/.test(caja), caja);
await evaluar(`document.querySelector('.ayuda-linea .cerrar').click()`);
comprobar('se cierra', (await evaluar(`document.querySelectorAll('.ayuda-linea').length`)) === 0);
caja = await dobleClic(10, 'Format', 1);
comprobar('en un comentario no se ofrece', caja === '', caja);
for (const [ruta, nombre] of [['/manual/libro', 'libro'], ['/manual/libro-01-el-problema', 'capitulo'],
  ['/ayuda-delphi?pagina=system%3ASystem.Classes.TStringList.htm', 'pagina'], ['/ayuda-delphi?q=TStringList', 'buscar']]) {
  await ir(ruta);
  await captura(nombre);
}
await pedir('Emulation.setDeviceMetricsOverride', { width: 390, height: 800, deviceScaleFactor: 1, mobile: true });
for (const ruta of ['/manual/libro', '/manual/libro-B-referencia', '/ayuda-delphi?pagina=system%3ASystem.SysUtils.Format.htm']) {
  await ir(ruta);
  const sobra = await evaluar('document.documentElement.scrollWidth - innerWidth');
  comprobar(`en el móvil no se desborda ${ruta}`, sobra <= 0, sobra);
}
await captura('movil');
await pedir('Browser.close');
process.exit(fallos ? 1 : 0);

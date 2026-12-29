// Copyright: Antonio Alcazar Ruiz 2026
/* MiGuguel: editor de recetas (/recetas/editar). Dibuja con Blockly la lista de pasos que guarda el servidor y la devuelve en
 * el mismo formato: {"pasos":[{"nota":"..."},{"herramienta":"...","argumentos":{...}}]}. Los bloques solo llevan el nombre; los
 * datos de cada herramienta se rellenan en el panel de la derecha y viajan en block.data. Solo se carga en esa página. */
(function () {
  'use strict';

  var lienzo = document.getElementById('receta-lienzo');
  if (!lienzo || !window.Blockly) return;
  var formulario = document.getElementById('receta-formulario');
  var campoDefinicion = document.getElementById('receta-definicion');
  var panel = document.getElementById('receta-panel');
  var estado = document.getElementById('receta-estado');
  var buscador = document.getElementById('receta-buscar');
  var catalogo = JSON.parse(document.getElementById('receta-catalogo').textContent);
  var porNombre = {};
  catalogo.forEach(function (h) { porNombre[h.nombre] = h; });
  var elegido = null;
  var sucio = false;

  function llano(texto) {
    return texto.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
  }

  function color(variable) {
    return getComputedStyle(document.documentElement).getPropertyValue(variable).trim();
  }

  function tono(grupo) {
    var suma = 0;
    for (var i = 0; i < grupo.length; i++) suma = (suma * 31 + grupo.charCodeAt(i)) % 360;
    return suma;
  }

  function datosDe(bloque) {
    try { return JSON.parse(bloque.data || '{}'); } catch (e) { return {}; }
  }

  // El trabajo se elige al ejecutar: no se pide aquí.
  function propiedades(herramienta) {
    var todas = (herramienta.esquema && herramienta.esquema.properties) || {};
    return Object.keys(todas).filter(function (n) { return n !== 'root'; }).map(function (n) {
      return { nombre: n, tipo: todas[n].type, ayuda: todas[n].description || '',
        obligatorio: ((herramienta.esquema.required) || []).indexOf(n) >= 0 };
    });
  }

  function faltan(bloque) {
    var h = porNombre[bloque.type.slice(3)];
    if (!h) return [];
    var datos = datosDe(bloque);
    return propiedades(h).filter(function (p) { return p.obligatorio && !datos[p.nombre]; }).map(function (p) { return p.nombre; });
  }

  function pintarResumen(bloque) {
    var campo = bloque.getField('RESUMEN');
    if (!campo) return;
    var datos = datosDe(bloque);
    var texto = Object.keys(datos).map(function (n) { return n + ': ' + datos[n]; }).join(', ');
    if (texto.length > 46) texto = texto.slice(0, 45) + '…';
    var pendientes = faltan(bloque);
    campo.setValue(pendientes.length ? trf('falta: %s', pendientes.join(', ')) : texto);
  }

  // Bloques: el inicio, el título y uno por herramienta (mg_<nombre>).
  Blockly.Blocks.mi_inicio = {
    init: function () {
      this.appendDummyInput().appendField(tr('Al ejecutar la receta'));
      this.setNextStatement(true, 'paso');
      this.setColour(color('--acento'));
      this.setDeletable(false);
    }
  };
  Blockly.Blocks.mi_nota = {
    init: function () {
      this.appendDummyInput().appendField(tr('Título')).appendField(new Blockly.FieldTextInput(''), 'TEXTO');
      this.setPreviousStatement(true, 'paso');
      this.setNextStatement(true, 'paso');
      this.setColour(45);
      this.setTooltip(tr('Un título para separar las partes del informe.'));
    }
  };

  function definir(nombre, herramienta) {
    Blockly.Blocks['mg_' + nombre] = {
      init: function () {
        this.appendDummyInput().appendField(nombre).appendField('', 'RESUMEN');
        this.setPreviousStatement(true, 'paso');
        this.setNextStatement(true, 'paso');
        this.setColour(herramienta ? tono(herramienta.grupo) : '#888888');
        this.setTooltip(herramienta ? herramienta.frase : tr('Esta herramienta no está disponible: quítala para poder guardar.'));
      }
    };
  }
  catalogo.forEach(function (h) { definir(h.nombre, h); });

  function cajaDe(herramientas) {
    return herramientas.map(function (h) { return { kind: 'block', type: 'mg_' + h.nombre }; });
  }

  function encontradas() {
    var palabras = llano(buscador.value).split(/\s+/).filter(Boolean);
    if (!palabras.length) return [];
    function estan(texto) { return palabras.every(function (p) { return texto.indexOf(p) >= 0; }); }
    function porSuNombre(h) { return estan(llano(h.nombre.replace(/_/g, ' ') + ' ' + h.nombre)); }
    // Primero las que lo llevan en el nombre; dentro de cada grupo, el orden del catálogo (sort es estable).
    return catalogo.filter(function (h) { return porSuNombre(h) || estan(llano(h.nombre.replace(/_/g, ' ') + ' ' + h.frase)); })
      .sort(function (a, b) { return porSuNombre(b) - porSuNombre(a); });
  }

  function caja() {
    var grupos = [];
    catalogo.forEach(function (h) { if (grupos.indexOf(h.grupo) < 0) grupos.push(h.grupo); });
    var contenido = [];
    if (buscador.value.trim()) contenido.push({ kind: 'category', name: tr('Encontradas'), colour: '45', contents: cajaDe(encontradas()) });
    contenido.push({ kind: 'category', name: tr('Título'), colour: '45', contents: [{ kind: 'block', type: 'mi_nota' }] });
    grupos.forEach(function (g) {
      contenido.push({ kind: 'category', name: g, colour: String(tono(g)),
        contents: cajaDe(catalogo.filter(function (h) { return h.grupo === g; })) });
    });
    return { kind: 'categoryToolbox', contents: contenido };
  }

  function tema() {
    return Blockly.Theme.defineTheme('miguguel', {
      name: 'miguguel',
      base: Blockly.Themes.Classic,
      componentStyles: {
        workspaceBackgroundColour: color('--superficie'), toolboxBackgroundColour: color('--fondo'),
        toolboxForegroundColour: color('--texto'), flyoutBackgroundColour: color('--fondo'),
        flyoutForegroundColour: color('--texto'), flyoutOpacity: 1, scrollbarColour: color('--secundario')
      }
    });
  }

  var espacio = Blockly.inject(lienzo, {
    toolbox: caja(),
    media: '/estaticos/blockly/media/',
    renderer: 'zelos',
    theme: tema(),
    sounds: false,
    trashcan: true,
    maxInstances: { mi_inicio: 1 },
    zoom: { controls: true, wheel: false, startScale: 0.75, maxScale: 1.5, minScale: 0.4 },
    move: { scrollbars: true, drag: true, wheel: true }
  });
  // El tema de la página se cambia sin recargar (tema.js pone data-theme en <html>).
  new MutationObserver(function () { espacio.setTheme(tema()); })
    .observe(document.documentElement, { attributes: true, attributeFilter: ['data-theme'] });

  function aBloque(paso) {
    if (paso.herramienta) {
      if (!porNombre[paso.herramienta]) definir(paso.herramienta, null);
      return { type: 'mg_' + paso.herramienta, data: JSON.stringify(paso.argumentos || {}) };
    }
    return { type: 'mi_nota', fields: { TEXTO: paso.nota || '' } };
  }

  function cargar(definicion) {
    var pasos = [];
    try { pasos = JSON.parse(definicion).pasos || []; } catch (e) { /* Se empieza vacía. */ }
    var siguiente = null;
    for (var i = pasos.length - 1; i >= 0; i--) {
      var bloque = aBloque(pasos[i]);
      if (siguiente) bloque.next = { block: siguiente };
      siguiente = bloque;
    }
    var inicio = { type: 'mi_inicio', x: 30, y: 30 };
    if (siguiente) inicio.next = { block: siguiente };
    Blockly.serialization.blocks.append(inicio, espacio);
    espacio.getAllBlocks(false).forEach(pintarResumen);
  }

  function inicio() {
    return espacio.getBlocksByType('mi_inicio', false)[0];
  }

  function cadena() {
    var lista = [];
    for (var b = inicio() && inicio().getNextBlock(); b; b = b.getNextBlock()) lista.push(b);
    return lista;
  }

  function definicionActual() {
    return JSON.stringify({ pasos: cadena().map(function (b) {
      return b.type === 'mi_nota' ? { nota: b.getFieldValue('TEXTO') } : { herramienta: b.type.slice(3), argumentos: datosDe(b) };
    }) });
  }

  function sueltos() {
    var dentro = cadena().length + (inicio() ? 1 : 0);
    return espacio.getAllBlocks(false).filter(function (b) { return !b.isInsertionMarker(); }).length - dentro;
  }

  function contar() {
    var pasos = cadena().filter(function (b) { return b.type !== 'mi_nota'; }).length;
    var fuera = sueltos();
    estado.textContent = trf('Herramientas en la receta: %d.', pasos) +
      (fuera > 0 ? ' ' + trf('Bloques sin enganchar, que no se guardarán: %d.', fuera) : '');
  }

  function elemento(etiqueta, texto, clase) {
    var e = document.createElement(etiqueta);
    if (texto) e.textContent = texto;
    if (clase) e.className = clase;
    return e;
  }

  function pintarPanel() {
    panel.textContent = '';
    if (!elegido) {
      panel.appendChild(elemento('p', tr('Elige un bloque para ver qué hace y rellenar sus datos.'), 'meta'));
      return;
    }
    if (elegido.type.indexOf('mg_') !== 0) {
      panel.appendChild(elemento('p', elegido.type === 'mi_nota' ? tr('Un título para separar las partes del informe.') :
        tr('Aquí empieza la receta: engancha debajo lo que quieras ejecutar.'), 'meta'));
      return;
    }
    var bloque = elegido;
    var h = porNombre[bloque.type.slice(3)];
    panel.appendChild(elemento('h2', bloque.type.slice(3)));
    if (!h) {
      panel.appendChild(elemento('p', tr('Esta herramienta no está disponible: quítala para poder guardar.'), 'aviso'));
      return;
    }
    panel.appendChild(elemento('p', h.frase));
    var lista = propiedades(h);
    if (!lista.length) panel.appendChild(elemento('p', tr('No necesita ningún dato.'), 'meta'));
    lista.forEach(function (p) {
      var etiqueta = elemento('label', p.nombre + (p.obligatorio ? ' *' : ''));
      var campo = document.createElement('input');
      campo.type = p.tipo === 'integer' ? 'number' : 'text';
      campo.maxLength = 2000;
      campo.value = datosDe(bloque)[p.nombre] || '';
      campo.addEventListener('input', function () {
        var datos = datosDe(bloque);
        if (campo.value.trim()) datos[p.nombre] = campo.value.trim(); else delete datos[p.nombre];
        bloque.data = JSON.stringify(datos);
        pintarResumen(bloque);
        sucio = true;
      });
      etiqueta.appendChild(campo);
      panel.appendChild(etiqueta);
      if (p.ayuda) panel.appendChild(elemento('p', p.ayuda, 'meta'));
    });
  }

  cargar(campoDefinicion.value);
  contar();
  pintarPanel();
  espacio.clearUndo();

  espacio.addChangeListener(function (evento) {
    // Al pasar al panel, Blockly deja de tener el bloque elegido: el panel se queda con el último.
    if (evento.type === Blockly.Events.SELECTED && evento.newElementId) {
      var bloque = espacio.getBlockById(evento.newElementId);
      if (bloque) { elegido = bloque; pintarPanel(); }
    }
    if (evento.isUiEvent) return;
    if (evento.type === Blockly.Events.BLOCK_CREATE) espacio.getAllBlocks(false).forEach(pintarResumen);
    if (elegido && !espacio.getBlockById(elegido.id)) { elegido = null; pintarPanel(); }
    if (evento.type !== Blockly.Events.FINISHED_LOADING) sucio = sucio || evento.recordUndo;
    contar();
  });

  buscador.addEventListener('input', function () {
    espacio.updateToolbox(caja());
    var barra = espacio.getToolbox();
    if (buscador.value.trim()) barra.selectItemByPosition(0); else barra.clearSelection();
  });

  // Sin ratón: la primera encontrada (o la de la caja) se engancha al final.
  function anadir() {
    var h = encontradas()[0];
    if (!h) { estado.textContent = tr('Escribe en el buscador qué herramienta quieres.'); return; }
    var pasos = cadena();
    var ultimo = pasos.length ? pasos[pasos.length - 1] : inicio();
    var nuevo = Blockly.serialization.blocks.append({ type: 'mg_' + h.nombre }, espacio);
    ultimo.nextConnection.connect(nuevo.previousConnection);
    pintarResumen(nuevo);
    espacio.getToolbox().clearSelection();
    elegido = nuevo;
    pintarPanel();
    contar();
    sucio = true;
  }
  document.getElementById('receta-anadir').addEventListener('click', anadir);
  buscador.addEventListener('keydown', function (e) { if (e.key === 'Enter') { e.preventDefault(); anadir(); } });

  formulario.addEventListener('submit', function (e) {
    var fuera = sueltos();
    if (fuera > 0 && !window.confirm(trf('Hay %d bloques sin enganchar y no se guardarán. ¿Guardar de todos modos?', fuera))) {
      e.preventDefault();
      return;
    }
    campoDefinicion.value = definicionActual();
    sucio = false;
  });
  formulario.addEventListener('input', function () { sucio = true; });
  window.addEventListener('beforeunload', function (e) { if (sucio) e.preventDefault(); });
})();

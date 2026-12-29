// Copyright: Antonio Alcazar Ruiz 2026
/* MiGuguel: editor de reglas (/mis-reglas/editar). Dibuja con Blockly la regla que guarda el servidor y la devuelve en el mismo
 * formato: {"sobre":"codigo","trabajo":"","condiciones":[{"tipo":"ruta","valor":"...","no":false}]}. Las condiciones que hay y
 * sus textos los da el servidor. Solo se carga en esa página. */
(function () {
  'use strict';

  var lienzo = document.getElementById('receta-lienzo');
  if (!lienzo || !window.Blockly) return;
  var formulario = document.getElementById('regla-formulario');
  var campoDefinicion = document.getElementById('regla-definicion');
  var estado = document.getElementById('regla-estado');
  var botones = document.getElementById('regla-botones');
  var catalogo = JSON.parse(document.getElementById('regla-catalogo').textContent);
  var regla = JSON.parse(campoDefinicion.value);
  var TODOS = '*';
  var sucio = false;

  function color(variable) {
    return getComputedStyle(document.documentElement).getPropertyValue(variable).trim();
  }

  // Un trabajo que ya no está se sigue enseñando: si no, al guardar se cambiaría por otro sin decirlo.
  function trabajos() {
    var nombres = catalogo.trabajos.slice();
    if (regla.trabajo && nombres.indexOf(regla.trabajo) < 0) nombres.push(regla.trabajo);
    return [[tr('todos los trabajos'), TODOS]].concat(nombres.map(function (n) { return [n, n]; }));
  }

  Blockly.Blocks.mr_inicio = {
    init: function () {
      this.appendDummyInput()
        .appendField(regla.sobre === 'encargos' ? tr('Avisa si un encargo de') : tr('Avisa si un archivo Pascal de'))
        .appendField(new Blockly.FieldDropdown(trabajos()), 'TRABAJO')
        .appendField(tr('cumple todo esto:'));
      this.setNextStatement(true, 'condicion');
      this.setColour(color('--acento'));
      this.setDeletable(false);
    }
  };
  catalogo.condiciones.forEach(function (c, i) {
    Blockly.Blocks['mr_' + c.tipo] = {
      init: function () {
        var linea = this.appendDummyInput().appendField(new Blockly.FieldDropdown([[c.si, 'SI'], [c.no, 'NO']]), 'NO');
        if (c.valor === 'numero') linea.appendField(new Blockly.FieldNumber(1, 1, 1000000, 1), 'VALOR');
        if (c.valor === 'texto') linea.appendField(new Blockly.FieldTextInput(''), 'VALOR');
        if (c.sufijo) linea.appendField(c.sufijo);
        this.setPreviousStatement(true, 'condicion');
        this.setNextStatement(true, 'condicion');
        this.setColour((i * 70 + 200) % 360);
      }
    };
  });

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
    toolbox: { kind: 'flyoutToolbox', contents: catalogo.condiciones.map(function (c) { return { kind: 'block', type: 'mr_' + c.tipo }; }) },
    media: '/estaticos/blockly/media/',
    renderer: 'zelos',
    theme: tema(),
    sounds: false,
    trashcan: true,
    maxInstances: { mr_inicio: 1 },
    zoom: { controls: true, wheel: false, startScale: 0.75, maxScale: 1.5, minScale: 0.4 },
    move: { scrollbars: true, drag: true, wheel: true }
  });
  new MutationObserver(function () { espacio.setTheme(tema()); })
    .observe(document.documentElement, { attributes: true, attributeFilter: ['data-theme'] });

  function cargar() {
    var siguiente = null;
    for (var i = regla.condiciones.length - 1; i >= 0; i--) {
      var c = regla.condiciones[i];
      var bloque = { type: 'mr_' + c.tipo, fields: { NO: c.no ? 'NO' : 'SI' } };
      if (c.valor !== '') bloque.fields.VALOR = c.valor;
      if (siguiente) bloque.next = { block: siguiente };
      siguiente = bloque;
    }
    var primero = { type: 'mr_inicio', x: 30, y: 30, fields: { TRABAJO: regla.trabajo || TODOS } };
    if (siguiente) primero.next = { block: siguiente };
    Blockly.serialization.blocks.append(primero, espacio);
  }

  function inicio() {
    return espacio.getBlocksByType('mr_inicio', false)[0];
  }

  function cadena() {
    var lista = [];
    for (var b = inicio() && inicio().getNextBlock(); b; b = b.getNextBlock()) lista.push(b);
    return lista;
  }

  function definicionActual() {
    var trabajo = inicio().getFieldValue('TRABAJO');
    return JSON.stringify({ sobre: regla.sobre, trabajo: trabajo === TODOS ? '' : trabajo, condiciones: cadena().map(function (b) {
      var valor = b.getField('VALOR') ? String(b.getFieldValue('VALOR')) : '';
      return { tipo: b.type.slice(3), valor: valor, no: b.getFieldValue('NO') === 'NO' };
    }) });
  }

  function sueltos() {
    return espacio.getAllBlocks(false).filter(function (b) { return !b.isInsertionMarker(); }).length - cadena().length - (inicio() ? 1 : 0);
  }

  function contar() {
    var fuera = sueltos();
    estado.textContent = trf('Condiciones: %d.', cadena().length) +
      (fuera > 0 ? ' ' + trf('Bloques sin enganchar, que no se guardarán: %d.', fuera) : '');
  }

  // Sin ratón: cada botón engancha su condición al final.
  catalogo.condiciones.forEach(function (c) {
    var boton = document.createElement('button');
    boton.type = 'button';
    boton.className = 'secundario';
    boton.textContent = '+ ' + c.si;
    boton.addEventListener('click', function () {
      var condiciones = cadena();
      var ultimo = condiciones.length ? condiciones[condiciones.length - 1] : inicio();
      var nuevo = Blockly.serialization.blocks.append({ type: 'mr_' + c.tipo }, espacio);
      ultimo.nextConnection.connect(nuevo.previousConnection);
      sucio = true;
      contar();
    });
    botones.appendChild(boton);
  });

  cargar();
  contar();
  espacio.clearUndo();
  espacio.addChangeListener(function (evento) {
    if (evento.isUiEvent) return;
    if (evento.type !== Blockly.Events.FINISHED_LOADING) sucio = sucio || evento.recordUndo;
    contar();
  });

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

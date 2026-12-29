// Copyright: Antonio Alcazar Ruiz 2026
/* MiGuguel: selector de tema claro / oscuro / automático.
 *
 * Inserta un botón fijo en la esquina superior derecha. Cada pulsación pasa a: Automático (sigue al sistema),
 * Claro y Oscuro. La elección se guarda en localStorage y se aplica con data-theme en <html>.
 * El script de la cabecera de layout.html ya aplica la preferencia antes de pintar; aquí solo se completa.
 * Si localStorage no está disponible (ventana privada, datos bloqueados), el botón funciona en la sesión actual.
 */
(function () {
  'use strict';

  var CLAVE = 'miguguel.tema';
  var ORDEN = ['auto', 'claro', 'oscuro'];
  var ETIQUETAS = { auto: tr('Automático'), claro: tr('Claro'), oscuro: tr('Oscuro') };
  var ICONOS = { auto: '◐', claro: '☀', oscuro: '🌙' };

  var raiz = document.documentElement;
  var boton = null;
  var actual = 'auto';

  function leerPreferencia() {
    try {
      var valor = window.localStorage.getItem(CLAVE);
      return ORDEN.indexOf(valor) >= 0 ? valor : 'auto';
    } catch (e) {
      return 'auto';
    }
  }

  function guardarPreferencia(valor) {
    try {
      window.localStorage.setItem(CLAVE, valor);
    } catch (e) {
      // Sin almacenamiento: la elección vale solo para esta página.
    }
  }

  function aplicar(valor) {
    if (valor === 'auto') {
      raiz.removeAttribute('data-theme');
    } else {
      raiz.setAttribute('data-theme', valor === 'oscuro' ? 'dark' : 'light');
    }
  }

  function pintarBoton() {
    if (!boton) return;
    var texto = trf('Tema: %s. Pulsa para cambiar.', ETIQUETAS[actual]);
    boton.setAttribute('aria-label', texto);
    boton.setAttribute('title', texto);
    boton.textContent = ICONOS[actual];
  }

  function siguiente() {
    var posicion = ORDEN.indexOf(actual);
    return ORDEN[(posicion + 1) % ORDEN.length];
  }

  function alPulsar() {
    actual = siguiente();
    aplicar(actual);
    guardarPreferencia(actual);
    pintarBoton();
  }

  function crearBoton() {
    boton = document.createElement('button');
    boton.type = 'button';
    boton.id = 'tema-boton';
    boton.className = 'tema-boton';
    boton.addEventListener('click', alPulsar);
    actual = leerPreferencia();
    aplicar(actual);
    pintarBoton();
    document.body.appendChild(boton);
  }

  if (document.body) {
    crearBoton();
  } else {
    document.addEventListener('DOMContentLoaded', crearBoton);
  }
})();

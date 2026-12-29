// Copyright: Antonio Alcazar Ruiz 2026
/* MiGuguel: menu contextual sobre el texto seleccionado. JavaScript vanilla, sin dependencias.
 *
 * Al seleccionar un texto de la página (con el ratón o con el dedo) aparece un botón junto a la selección:
 * «Buscar en MiGuguel» lleva a /buscar con ese texto ya escrito en el campo de búsqueda.
 *
 * No aparece mientras se escribe en un campo de texto, si la selección es muy corta (menos de 2 caracteres) o
 * muy larga (más de 200), ni si el texto está vacío. Se cierra con Escape, con un clic fuera o al deseleccionar.
 */
(function () {
  'use strict';

  var MINIMO = 2;
  var MAXIMO = 200;
  var menu = null;
  var textoActual = '';

  function estilos() {
    if (document.getElementById('menu-seleccion-estilos')) return;
    var css = '#menu-seleccion{position:absolute;z-index:1000;display:none;background:var(--acento,#3457d5);' +
      'color:var(--acento-texto,#fff);border-radius:6px;box-shadow:0 2px 8px rgba(0,0,0,.25);font:14px system-ui,sans-serif;' +
      'padding:0;}' +
      '#menu-seleccion button{background:transparent;border:0;color:inherit;font:inherit;padding:6px 10px;cursor:pointer;' +
      'white-space:nowrap;max-width:320px;overflow:hidden;text-overflow:ellipsis;}' +
      '#menu-seleccion button:hover,#menu-seleccion button:focus{outline:2px solid rgba(255,255,255,.6);outline-offset:-2px;}';
    var hoja = document.createElement('style');
    hoja.id = 'menu-seleccion-estilos';
    hoja.textContent = css;
    document.head.appendChild(hoja);
  }

  function crearMenu() {
    if (menu) return menu;
    estilos();
    menu = document.createElement('div');
    menu.id = 'menu-seleccion';
    menu.setAttribute('role', 'menu');
    var boton = document.createElement('button');
    boton.type = 'button';
    boton.setAttribute('role', 'menuitem');
    boton.setAttribute('data-accion', 'misma');
    boton.addEventListener('click', function () {
      if (textoActual !== '') {
        window.location.href = '/buscar?q=' + encodeURIComponent(textoActual);
      }
    });
    var nueva = document.createElement('button');
    nueva.type = 'button';
    nueva.setAttribute('role', 'menuitem');
    nueva.setAttribute('data-accion', 'nueva');
    nueva.textContent = tr('Buscar en ventana nueva');
    nueva.addEventListener('click', function () {
      if (textoActual !== '') {
        window.open('/buscar?q=' + encodeURIComponent(textoActual), '_blank', 'noopener');
      }
    });
    menu.appendChild(boton);
    menu.appendChild(nueva);
    document.body.appendChild(menu);
    return menu;
  }

  function enCampoDeTexto(nodo) {
    var elemento = nodo && nodo.nodeType === 1 ? nodo : (nodo ? nodo.parentElement : null);
    while (elemento) {
      if (elemento.isContentEditable) return true;
      var etiqueta = elemento.tagName;
      if (etiqueta === 'INPUT' || etiqueta === 'TEXTAREA' || etiqueta === 'SELECT') return true;
      elemento = elemento.parentElement;
    }
    return false;
  }

  function ocultar() {
    if (menu) menu.style.display = 'none';
    textoActual = '';
  }

  function mostrarSiHaySeleccion() {
    var seleccion = window.getSelection();
    if (!seleccion || seleccion.rangeCount === 0 || seleccion.isCollapsed) {
      ocultar();
      return;
    }
    var texto = seleccion.toString().replace(/\s+/g, ' ').trim();
    if (texto.length < MINIMO || texto.length > MAXIMO || enCampoDeTexto(seleccion.anchorNode)) {
      ocultar();
      return;
    }
    var rango = seleccion.getRangeAt(0);
    var caja = rango.getBoundingClientRect();
    if (caja.width === 0 && caja.height === 0) {
      ocultar();
      return;
    }
    var m = crearMenu();
    textoActual = texto;
    var boton = m.querySelector('[data-accion="misma"]');
    var etiqueta = texto.length > 40 ? texto.slice(0, 40) + '…' : texto;
    boton.textContent = trf('Buscar en MiGuguel: «%s»', etiqueta);
    boton.title = texto;
    m.style.display = 'block';
    m.style.left = (window.scrollX + caja.left) + 'px';
    m.style.top = (window.scrollY + caja.bottom + 6) + 'px';
    // Una página puede añadir su botón (visor.js).
    document.dispatchEvent(new CustomEvent('menu-seleccion', { detail: { menu: m, seleccion: seleccion, ocultar: ocultar } }));
  }

  // Se comprueba al soltar el ratón o el dedo, cuando la selección ya está hecha.
  document.addEventListener('mouseup', function (evento) {
    if (menu && menu.contains(evento.target)) return;
    setTimeout(mostrarSiHaySeleccion, 0);
  });
  document.addEventListener('touchend', function (evento) {
    if (menu && menu.contains(evento.target)) return;
    setTimeout(mostrarSiHaySeleccion, 0);
  });
  document.addEventListener('mousedown', function (evento) {
    if (menu && !menu.contains(evento.target)) ocultar();
  });
  document.addEventListener('keydown', function (evento) {
    if (evento.key === 'Escape') ocultar();
  });
  window.addEventListener('scroll', function () {
    ocultar();
  }, true);
})();

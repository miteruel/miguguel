// Copyright: Antonio Alcazar Ruiz 2026
/* MiGuguel: buscador y favoritas de la página Herramientas. Las favoritas viven solo en este navegador (localStorage) y se
 * guardan por su enlace: una tarjeta que ya no exista se ignora. Sin JavaScript, la página sale entera como siempre. */
(function () {
  'use strict';

  var CLAVE = 'miguguel.herramientas.v1';
  var grupos = Array.prototype.slice.call(document.querySelectorAll('.grupo-herramientas'));
  if (!grupos.length) return;

  function leer() {
    try {
      var lista = JSON.parse(localStorage.getItem(CLAVE) || '[]');
      return Array.isArray(lista) ? lista.filter(function (x) { return typeof x === 'string'; }) : [];
    } catch (e) { return []; }
  }

  function guardar(lista) {
    try { localStorage.setItem(CLAVE, JSON.stringify(lista)); } catch (e) { /* Sin almacenamiento duran hasta recargar. */ }
  }

  // Sin tildes ni mayúsculas: «calibracion» encuentra «Calibración».
  function llano(texto) {
    return texto.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
  }

  var favoritas = leer();
  var tarjetas = [];

  function pintarEstrella(boton, puesta) {
    boton.textContent = puesta ? '★' : '☆';
    boton.setAttribute('aria-pressed', puesta ? 'true' : 'false');
    boton.title = puesta ? tr('Quitar de tus favoritas') : tr('Poner en tus favoritas');
    boton.setAttribute('aria-label', boton.title);
  }

  // El botón va al lado del enlace y no dentro: un botón dentro de un enlace no es HTML válido.
  function enmarcar(tarjeta, enlace) {
    var marco = document.createElement('div');
    marco.className = 'tarjeta-marco';
    var boton = document.createElement('button');
    boton.type = 'button';
    boton.className = 'estrella';
    pintarEstrella(boton, favoritas.indexOf(enlace) >= 0);
    boton.addEventListener('click', function () { cambiar(enlace); });
    marco.appendChild(tarjeta);
    marco.appendChild(boton);
    return marco;
  }

  grupos.forEach(function (grupo) {
    var titulo = grupo.querySelector('h2');
    Array.prototype.slice.call(grupo.querySelectorAll('a.tarjeta')).forEach(function (tarjeta) {
      var sitio = tarjeta.nextSibling;
      var padre = tarjeta.parentElement;
      var enlace = tarjeta.getAttribute('href');
      var marco = enmarcar(tarjeta, enlace);
      padre.insertBefore(marco, sitio);
      tarjetas.push({
        enlace: enlace, marco: marco, tarjeta: tarjeta,
        texto: llano(tarjeta.textContent + ' ' + (titulo ? titulo.textContent : ''))
      });
    });
  });

  var caja = document.createElement('input');
  caja.type = 'search';
  caja.className = 'buscar-herramienta';
  caja.placeholder = tr('Buscar una herramienta');
  caja.setAttribute('aria-label', caja.placeholder);
  var nada = document.createElement('p');
  nada.className = 'vacio';
  nada.hidden = true;
  nada.textContent = tr('Ninguna herramienta con ese texto.');
  var seccion = document.createElement('section');
  seccion.className = 'grupo-herramientas';
  var padre = grupos[0].parentElement;
  [caja, nada, seccion].forEach(function (x) { padre.insertBefore(x, grupos[0]); });

  function pintarFavoritas() {
    seccion.textContent = '';
    var titulo = document.createElement('h2');
    titulo.textContent = tr('Tus favoritas');
    var rejilla = document.createElement('div');
    rejilla.className = 'tarjetas';
    favoritas.forEach(function (enlace) {
      for (var i = 0; i < tarjetas.length; i++) {
        if (tarjetas[i].enlace !== enlace) continue;
        rejilla.appendChild(enmarcar(tarjetas[i].tarjeta.cloneNode(true), enlace));
        return;
      }
    });
    seccion.appendChild(titulo);
    seccion.appendChild(rejilla);
    seccion.hidden = !rejilla.children.length || caja.value.trim() !== '';
  }

  function cambiar(enlace) {
    var sitio = favoritas.indexOf(enlace);
    if (sitio >= 0) favoritas.splice(sitio, 1); else favoritas.push(enlace);
    guardar(favoritas);
    tarjetas.forEach(function (t) {
      if (t.enlace === enlace) pintarEstrella(t.marco.querySelector('.estrella'), sitio < 0);
    });
    pintarFavoritas();
  }

  function filtrar() {
    var palabras = llano(caja.value).split(/\s+/).filter(Boolean);
    var hay = false;
    tarjetas.forEach(function (t) {
      var sale = palabras.every(function (p) { return t.texto.indexOf(p) >= 0; });
      t.marco.hidden = !sale;
      hay = hay || sale;
    });
    grupos.forEach(function (g) { g.hidden = !g.querySelector('.tarjeta-marco:not([hidden])'); });
    nada.hidden = hay;
    seccion.hidden = palabras.length > 0 || !seccion.querySelector('.tarjeta-marco');
  }

  caja.addEventListener('input', filtrar);
  caja.addEventListener('keydown', function (e) {
    if (e.key !== 'Enter' || !caja.value.trim()) return;
    for (var i = 0; i < tarjetas.length; i++) {
      if (!tarjetas[i].marco.hidden) { location.href = tarjetas[i].enlace; return; }
    }
  });
  pintarFavoritas();
})();

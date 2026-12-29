// Copyright: Antonio Alcazar Ruiz 2026
/*
 * MiGuguel: búsquedas recientes y guardadas (solo en el navegador, localStorage).
 *
 * Qué hace:
 *  - Guarda las últimas 15 búsquedas distintas. Una búsqueda se registra cuando la URL /buscar
 *    lleva 2 segundos sin cambiar, al enviar el formulario o al pulsar una pestaña.
 *  - Permite guardar favoritas con nombre (botón «☆ Guardar» junto al buscador).
 *  - Muestra el panel «Recientes y guardadas» en la página de búsqueda (campo vacío) y en la portada.
 *
 * Seguridad: el DOM se construye con createElement y textContent; nunca se usa innerHTML con datos
 * guardados o de la URL. Lo leído de localStorage se valida campo a campo.
 * Resiliencia: si localStorage no está disponible, la página funciona igual sin panel ni botón.
 */
(function () {
  'use strict';

  var CLAVE = 'miguguel.busquedas.v1';
  var MAX_RECIENTES = 15;
  var MAX_GUARDADAS = 100;
  var PAUSA_REGISTRO_MS = 2000;
  var MODOS = ['contenido', 'archivos', 'carpetas', 'semantica', 'hibrida', 'preguntar'];

  var temporizador = null;
  // Contenedores donde se pinta el panel (se repintan tras cada cambio).
  var paneles = [];

  /* ---------- Almacenamiento (todo dentro de try/catch) ---------- */

  function almacenamientoDisponible() {
    try {
      var s = window.localStorage;
      if (!s) { return false; }
      var prueba = '__miguguel_prueba__';
      s.setItem(prueba, prueba);
      s.removeItem(prueba);
      return true;
    } catch (e) {
      return false;
    }
  }

  function texto(valor, maximo) {
    return typeof valor === 'string' ? valor.trim().slice(0, maximo) : '';
  }

  function limpiarBusqueda(x) {
    if (!x || typeof x !== 'object') { return null; }
    var q = texto(x.q, 300);
    if (!q) { return null; }
    var modo = MODOS.indexOf(x.modo) >= 0 ? x.modo : 'contenido';
    var t = typeof x.t === 'number' && isFinite(x.t) ? x.t : 0;
    return { q: q, modo: modo, raiz: texto(x.raiz, 200), carpeta: texto(x.carpeta, 300), t: t };
  }

  function limpiarGuardada(x) {
    var b = limpiarBusqueda(x);
    if (!b) { return null; }
    b.nombre = texto(x.nombre, 80) || b.q;
    return b;
  }

  function vacio() {
    return { recientes: [], guardadas: [] };
  }

  function leer() {
    var datos = vacio();
    try {
      var bruto = window.localStorage.getItem(CLAVE);
      if (!bruto) { return datos; }
      var obj = JSON.parse(bruto);
      if (!obj || typeof obj !== 'object') { return datos; }
      if (Array.isArray(obj.recientes)) {
        datos.recientes = obj.recientes.map(limpiarBusqueda).filter(Boolean).slice(0, MAX_RECIENTES);
      }
      if (Array.isArray(obj.guardadas)) {
        datos.guardadas = obj.guardadas.map(limpiarGuardada).filter(Boolean).slice(0, MAX_GUARDADAS);
      }
    } catch (e) {
      // JSON malformado o almacenamiento bloqueado: se trata como vacío.
      return vacio();
    }
    return datos;
  }

  function escribir(datos) {
    try {
      window.localStorage.setItem(CLAVE, JSON.stringify(datos));
      return true;
    } catch (e) {
      return false;
    }
  }

  /* ---------- Búsquedas: claves, URLs y lectura de formularios ---------- */

  function clave(b) {
    return [b.q, b.modo, b.raiz || '', b.carpeta || ''].join('\u0001');
  }

  function urlDeBusqueda(b) {
    var p = new URLSearchParams();
    p.set('q', b.q);
    p.set('modo', b.modo);
    if (b.raiz) { p.set('raiz', b.raiz); }
    if (b.carpeta) { p.set('carpeta', b.carpeta); }
    return '/buscar?' + p.toString();
  }

  // Devuelve la búsqueda que representa una URL /buscar?..., o null si no es de búsqueda.
  function busquedaDesdeUrl(url) {
    var u;
    try {
      u = new URL(url, window.location.href);
    } catch (e) {
      return null;
    }
    if (u.pathname !== '/buscar') { return null; }
    return limpiarBusqueda({
      q: u.searchParams.get('q') || '',
      modo: u.searchParams.get('modo') || 'contenido',
      raiz: u.searchParams.get('raiz') || '',
      carpeta: u.searchParams.get('carpeta') || ''
    });
  }

  // Lee la búsqueda tal como está en el formulario (aunque htmx aún no haya actualizado la URL).
  function busquedaDesdeFormulario(form) {
    function valor(nombre) {
      var campo = form.elements.namedItem(nombre);
      return campo && typeof campo.value === 'string' ? campo.value : '';
    }
    return limpiarBusqueda({
      q: valor('q'),
      modo: valor('modo') || 'contenido',
      raiz: valor('raiz'),
      carpeta: valor('carpeta'),
      t: Date.now()
    });
  }

  function esFormularioDeBusqueda(form) {
    try {
      return new URL(form.action, window.location.href).pathname === '/buscar';
    } catch (e) {
      return false;
    }
  }

  /* ---------- Registro ---------- */

  function registrarReciente(b) {
    if (!b || !b.q || !almacenamientoDisponible()) { return; }
    var datos = leer();
    var k = clave(b);
    datos.recientes = [b].concat(datos.recientes.filter(function (x) { return clave(x) !== k; }))
      .slice(0, MAX_RECIENTES);
    escribir(datos);
    repintarPaneles();
  }

  function indiceGuardada(datos, b) {
    var k = clave(b);
    for (var i = 0; i < datos.guardadas.length; i++) {
      if (clave(datos.guardadas[i]) === k) { return i; }
    }
    return -1;
  }

  // Programa el registro de la URL actual: solo si no cambia durante 2 segundos.
  function programarRegistroDesdeUrl() {
    window.clearTimeout(temporizador);
    temporizador = window.setTimeout(function () {
      temporizador = null;
      registrarReciente(busquedaDesdeUrl(window.location.href));
    }, PAUSA_REGISTRO_MS);
  }

  /* ---------- Construcción del DOM (solo createElement y textContent) ---------- */

  function crear(etiqueta, clase, texto) {
    var el = document.createElement(etiqueta);
    if (clase) { el.className = clase; }
    if (texto !== undefined) { el.textContent = texto; }
    return el;
  }

  function descripcionBusqueda(b) {
    var partes = [b.modo];
    if (b.raiz) { partes.push(trf('raíz: %s', b.raiz)); }
    if (b.carpeta) { partes.push(trf('carpeta: %s', b.carpeta)); }
    return partes.join(' · ');
  }

  function elementoBusqueda(b, nombreMostrado, guardada) {
    var li = crear('li', 'busqueda-item');
    var enlace = crear('a', 'busqueda-enlace');
    enlace.href = urlDeBusqueda(b);
    enlace.appendChild(crear('span', 'busqueda-titulo', nombreMostrado));
    enlace.appendChild(crear('span', 'busqueda-detalle', descripcionBusqueda(b)));
    li.appendChild(enlace);
    if (guardada) {
      var quitar = crear('button', 'busqueda-quitar', tr('Quitar'));
      quitar.type = 'button';
      quitar.setAttribute('aria-label', trf('Quitar de guardadas: %s', nombreMostrado));
      quitar.addEventListener('click', function () {
        var datos = leer();
        var i = indiceGuardada(datos, b);
        if (i >= 0) {
          datos.guardadas.splice(i, 1);
          escribir(datos);
        }
        repintarPaneles();
        actualizarBotonGuardar();
      });
      li.appendChild(quitar);
    }
    return li;
  }

  function construirGrupo(titulo, items) {
    var grupo = crear('div', 'busquedas-grupo');
    var cabecera = crear('h2', null, titulo);
    grupo.appendChild(cabecera);
    grupo.appendChild(items);
    return grupo;
  }

  function construirPanel(datos, conHint, hintOriginal) {
    var sec = crear('section', 'busquedas');
    sec.setAttribute('aria-label', tr('Recientes y guardadas'));

    if (conHint && hintOriginal) {
      sec.appendChild(hintOriginal.cloneNode(true));
    }

    if (datos.guardadas.length) {
      var listaGuardadas = crear('ul', 'busquedas-lista');
      datos.guardadas.forEach(function (g) {
        listaGuardadas.appendChild(elementoBusqueda(g, g.nombre, true));
      });
      sec.appendChild(construirGrupo(tr('Guardadas'), listaGuardadas));
    }

    var cabecera = crear('div', 'busquedas-cabecera');
    cabecera.appendChild(crear('h2', null, tr('Recientes')));
    if (datos.recientes.length) {
      var borrar = crear('button', 'busquedas-borrar', tr('Borrar historial'));
      borrar.type = 'button';
      borrar.addEventListener('click', function () {
        var d = leer();
        d.recientes = [];
        escribir(d);
        repintarPaneles();
      });
      cabecera.appendChild(borrar);
    }

    var grupoRecientes = crear('div', 'busquedas-grupo');
    grupoRecientes.appendChild(cabecera);
    if (datos.recientes.length) {
      var listaRecientes = crear('ul', 'busquedas-lista');
      datos.recientes.forEach(function (r) {
        listaRecientes.appendChild(elementoBusqueda(r, r.q, false));
      });
      grupoRecientes.appendChild(listaRecientes);
    } else {
      grupoRecientes.appendChild(crear('p', 'busquedas-vacia',
        tr('Aquí aparecerán tus últimas búsquedas.')));
    }
    sec.appendChild(grupoRecientes);
    return sec;
  }

  // Vacía el contenedor y lo rellena con el panel actualizado.
  function pintarEn(contenedor, conHint, hintOriginal) {
    var datos = leer();
    var sinNada = !datos.recientes.length && !datos.guardadas.length;
    var panel = construirPanel(datos, conHint, hintOriginal);
    while (contenedor.firstChild) { contenedor.removeChild(contenedor.firstChild); }
    if (sinNada && !conHint) {
      contenedor.hidden = true;
      return;
    }
    contenedor.hidden = false;
    contenedor.appendChild(panel);
  }

  function repintarPaneles() {
    paneles = paneles.filter(function (p) {
      return p.elemento.isConnected;
    });
    paneles.forEach(function (p) {
      pintarEn(p.elemento, p.conHint, p.hint);
    });
  }

  /* ---------- Página de búsqueda: panel en lugar del aviso de campo vacío ---------- */

  function buscarAvisoVacio() {
    // Tras un cambio htmx el fragmento trae su propio <div id="resultados">: por eso no se fija el nivel.
    // El aviso de la búsqueda vacía lo marca el servidor (data-aviso): su texto cambia con el idioma.
    var p = document.querySelector('#resultados p.vacio[data-aviso="sin-consulta"]');
    if (!p) { return null; }
    var formulario = document.getElementById('buscador');
    // En «Preguntar» el formulario tiene el campo oculto «go» y el aviso es otro: no se toca.
    if (!formulario || formulario.querySelector('input[name="go"]')) { return null; }
    return p;
  }

  function ubicarPanelBusqueda() {
    if (!almacenamientoDisponible()) { return; }
    var aviso = buscarAvisoVacio();
    if (!aviso) { return; }
    var contenedor = crear('div', 'busquedas-contenedor');
    aviso.parentNode.replaceChild(contenedor, aviso);
    paneles.push({ elemento: contenedor, conHint: true, hint: aviso });
    pintarEn(contenedor, true, aviso);
  }

  /* ---------- Botón «Guardar» y formulario con nombre ---------- */

  function montarGuardar(formulario) {
    var caja = crear('div', 'guardar-busqueda');
    var boton = crear('button', 'guardar-boton', '☆ ' + tr('Guardar'));
    boton.type = 'button';
    boton.setAttribute('aria-pressed', 'false');

    var formNombre = crear('form', 'guardar-nombre');
    formNombre.hidden = true;
    var campo = crear('input');
    campo.type = 'text';
    campo.maxLength = 80;
    campo.placeholder = tr('Nombre de la búsqueda');
    campo.setAttribute('aria-label', tr('Nombre de la búsqueda guardada'));
    var aceptar = crear('button', null, tr('Guardar'));
    aceptar.type = 'submit';
    var cancelar = crear('button', null, tr('Cancelar'));
    cancelar.type = 'button';
    formNombre.appendChild(campo);
    formNombre.appendChild(aceptar);
    formNombre.appendChild(cancelar);

    var aviso = crear('p', 'guardar-aviso');
    aviso.setAttribute('role', 'status');
    aviso.setAttribute('aria-live', 'polite');

    caja.appendChild(boton);
    caja.appendChild(formNombre);
    caja.appendChild(aviso);
    formulario.insertAdjacentElement('afterend', caja);

    function mostrarAviso(mensaje) {
      aviso.textContent = mensaje;
    }

    boton.addEventListener('click', function () {
      var b = busquedaDesdeFormulario(formulario);
      if (!b || !b.q) {
        formNombre.hidden = true;
        mostrarAviso(tr('Escribe una búsqueda antes de guardarla.'));
        return;
      }
      var datos = leer();
      var i = indiceGuardada(datos, b);
      if (i >= 0) {
        // Ya está guardada: el botón la quita.
        datos.guardadas.splice(i, 1);
        escribir(datos);
        formNombre.hidden = true;
        mostrarAviso(tr('Búsqueda quitada de guardadas.'));
        repintarPaneles();
        actualizarBotonGuardar();
        return;
      }
      formNombre.hidden = false;
      campo.value = b.q;
      campo.focus();
      campo.select();
      mostrarAviso('');
    });

    formNombre.addEventListener('submit', function (evento) {
      evento.preventDefault();
      var b = busquedaDesdeFormulario(formulario);
      if (!b || !b.q) {
        mostrarAviso(tr('Escribe una búsqueda antes de guardarla.'));
        return;
      }
      var nombre = texto(campo.value, 80) || b.q;
      var datos = leer();
      var i = indiceGuardada(datos, b);
      if (i >= 0) { datos.guardadas.splice(i, 1); }
      datos.guardadas.unshift({ nombre: nombre, q: b.q, modo: b.modo, raiz: b.raiz, carpeta: b.carpeta, t: Date.now() });
      datos.guardadas = datos.guardadas.slice(0, MAX_GUARDADAS);
      if (!escribir(datos)) {
        mostrarAviso(tr('No se pudo guardar la búsqueda en este navegador.'));
        return;
      }
      formNombre.hidden = true;
      mostrarAviso(trf('Guardada como «%s».', nombre));
      repintarPaneles();
      actualizarBotonGuardar();
    });

    cancelar.addEventListener('click', function () {
      formNombre.hidden = true;
      boton.focus();
    });

    // El estado del botón sigue al formulario (texto escrito, modo, raíz o carpeta).
    formulario.addEventListener('input', actualizarBotonGuardar);
    formulario.addEventListener('change', actualizarBotonGuardar);

    actualizarBotonGuardar();
  }

  function actualizarBotonGuardar() {
    var formulario = document.getElementById('buscador');
    var boton = document.querySelector('.guardar-boton');
    if (!formulario || !boton) { return; }
    var b = busquedaDesdeFormulario(formulario);
    var guardada = !!b && !!b.q && indiceGuardada(leer(), b) >= 0;
    boton.textContent = guardada ? '★ ' + tr('Guardada (quitar)') : '☆ ' + tr('Guardar');
    boton.setAttribute('aria-pressed', guardada ? 'true' : 'false');
  }

  /* ---------- Eventos ---------- */

  function alEnviarFormulario(evento) {
    var form = evento.target;
    if (!(form instanceof HTMLFormElement) || !esFormularioDeBusqueda(form)) { return; }
    // El formulario «Guardar» tiene su propio envío: no es una búsqueda.
    if (form.classList.contains('guardar-nombre')) { return; }
    var b = busquedaDesdeFormulario(form);
    if (b && b.q) {
      window.clearTimeout(temporizador);
      temporizador = null;
      registrarReciente(b);
    }
  }

  function alPulsarPestana(evento) {
    var enlace = evento.target && evento.target.closest ? evento.target.closest('.pestanas a') : null;
    if (!enlace) { return; }
    registrarReciente(busquedaDesdeUrl(enlace.href));
  }

  function alCambiarHistorial() {
    if (window.location.pathname === '/buscar') {
      programarRegistroDesdeUrl();
    }
    actualizarBotonGuardar();
  }

  function iniciar() {
    if (!almacenamientoDisponible()) { return; }

    var formulario = document.getElementById('buscador');
    if (formulario) {
      montarGuardar(formulario);
      ubicarPanelBusqueda();
    }

    var portada = document.getElementById('busquedas-recientes');
    if (portada) {
      paneles.push({ elemento: portada, conHint: false, hint: null });
      pintarEn(portada, false, null);
    }

    if (window.location.pathname === '/buscar') {
      programarRegistroDesdeUrl();
    }

    document.addEventListener('submit', alEnviarFormulario, true);
    document.addEventListener('click', alPulsarPestana, true);
    document.addEventListener('htmx:pushedIntoHistory', alCambiarHistorial);
    window.addEventListener('popstate', alCambiarHistorial);
    document.addEventListener('htmx:afterSettle', function () {
      ubicarPanelBusqueda();
      actualizarBotonGuardar();
    });
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', iniciar);
  } else {
    iniciar();
  }
})();

// Copyright: Antonio Alcazar Ruiz 2026
/* MiGuguel: en el visor, pulsar un número de línea enseña debajo qué commit y qué encargo la cambiaron por última vez. Volver a
 * pulsarlo lo cierra. Sin JavaScript queda el formulario «Motivo de la línea» de «Cómo se llegó aquí». */
(function () {
  'use strict';

  var codigo = document.querySelector('.codigo[data-archivo]');
  if (!codigo) return;
  codigo.classList.add('con-motivo');
  codigo.title = tr('Pulsa un número de línea para ver de qué encargo salió');

  codigo.addEventListener('click', function (evento) {
    var numero = evento.target.closest('.num');
    if (!numero || !codigo.contains(numero)) return;
    var linea = numero.parentNode;
    var abierta = linea.nextElementSibling;
    if (abierta && abierta.classList.contains('motivo-linea') && !abierta.classList.contains('ayuda-linea')) {
      abierta.remove();
      return;
    }
    var caja = document.createElement('div');
    caja.className = 'motivo-linea';
    caja.textContent = tr('Preguntando a git…');
    linea.after(caja);
    fetch('/archivo/linea?id=' + codigo.dataset.archivo + '&linea=' + numero.textContent, { headers: { 'HX-Request': 'true' } })
      .then(function (respuesta) {
        if (!respuesta.ok) throw new Error(respuesta.status);
        return respuesta.text();
      })
      // El servidor escapa todo lo que no es suyo.
      .then(function (html) { caja.innerHTML = html; })
      .catch(function () { caja.textContent = tr('No se pudo saber de dónde sale esta línea.'); });
  });
})();

/* MiGuguel: en el visor, al seleccionar un nombre el menú de la selección (menu-seleccion.js) lleva además «Ayuda de Delphi»,
 * que enseña debajo de la línea lo que dice de él la ayuda instalada en el equipo. */
(function () {
  'use strict';

  var codigo = document.querySelector('.codigo[data-ayuda]');
  if (!codigo) return;
  var elegido = null;

  /** El nombre seleccionado, su línea y lo que lo rodea; null si no es un solo identificador de código. */
  function mirar(seleccion) {
    var nombre = seleccion.toString().trim();
    if (!/^[A-Za-z_]\w*$/.test(nombre)) return null;
    var rango = seleccion.getRangeAt(0);
    var inicio = rango.startContainer.nodeType === 1 ? rango.startContainer : rango.startContainer.parentElement;
    var texto = inicio && inicio.closest('.cod');
    // Ni palabras reservadas, ni comentarios, ni cadenas, ni números.
    if (!texto || !codigo.contains(texto) || inicio.closest('.pas-kw, .pas-cm, .pas-st, .pas-nm, .pas-dr')) return null;
    var antes = document.createRange();
    antes.selectNodeContents(texto);
    antes.setEnd(rango.startContainer, rango.startOffset);
    var despues = document.createRange();
    despues.selectNodeContents(texto);
    // Un doble clic en el final de la línea puede acabar la selección en la siguiente.
    if (texto.contains(rango.endContainer)) despues.setStart(rango.endContainer, rango.endOffset);
    else despues.collapse(false);
    // Qué aparición del nombre en la línea es, sin contar comentarios ni cadenas.
    var previo = document.createElement('div');
    previo.appendChild(antes.cloneContents());
    previo.querySelectorAll('.pas-cm, .pas-st').forEach(function (trozo) { trozo.replaceWith(' '); });
    var vez = (previo.textContent.match(new RegExp('\\b' + nombre + '\\b', 'gi')) || []).length;
    return {
      linea: texto.parentNode,
      consulta: '/ayuda-delphi/nombre?archivo=' + codigo.dataset.ayuda + '&nombre=' + nombre +
        (/\.\s*$/.test(antes.toString()) ? '&miembro=1&linea=' + texto.parentNode.id.slice(1) + '&vez=' + vez : '') + (/^\s*</.test(despues.toString()) ? '&generico=1' : '')
    };
  }

  function abrir(donde) {
    var abierta = codigo.querySelector('.ayuda-linea');
    if (abierta) abierta.remove();
    var caja = document.createElement('div');
    caja.className = 'motivo-linea ayuda-linea';
    var cerrar = document.createElement('button');
    cerrar.type = 'button';
    cerrar.className = 'cerrar';
    cerrar.textContent = tr('Cerrar');
    cerrar.addEventListener('click', function () { caja.remove(); });
    var contenido = document.createElement('div');
    contenido.textContent = tr('Buscando en la ayuda de Delphi…');
    caja.append(cerrar, contenido);
    donde.linea.after(caja);
    fetch(donde.consulta, { headers: { 'HX-Request': 'true' } })
      .then(function (respuesta) {
        if (!respuesta.ok) throw new Error(respuesta.status);
        return respuesta.text();
      })
      // El servidor escapa todo lo que no es suyo.
      .then(function (html) { contenido.innerHTML = html; })
      .catch(function () { contenido.textContent = tr('No se pudo leer la ayuda de Delphi.'); });
  }

  document.addEventListener('menu-seleccion', function (evento) {
    var menu = evento.detail.menu;
    var boton = menu.querySelector('[data-accion="ayuda"]');
    if (!boton) {
      boton = document.createElement('button');
      boton.type = 'button';
      boton.setAttribute('role', 'menuitem');
      boton.setAttribute('data-accion', 'ayuda');
      boton.textContent = tr('Ayuda de Delphi');
      boton.addEventListener('click', function () {
        var donde = elegido;
        evento.detail.ocultar();
        if (donde) abrir(donde);
      });
      menu.appendChild(boton);
    }
    elegido = mirar(evento.detail.seleccion);
    boton.hidden = !elegido;
  });
})();

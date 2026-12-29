// Copyright: Antonio Alcazar Ruiz 2026
/* MiGuguel: envuelve cada tabla .tabla en un contenedor con desplazamiento horizontal, para que las columnas no se
 * aplasten en ventanas estrechas. Las tablas que ya tienen un contenedor propio se dejan como están. Se vuelve a
 * comprobar tras cada intercambio de htmx, porque ahí aparecen tablas nuevas. */
(function () {
  'use strict';

  var CONTENEDORES = ['tabla-envoltura', 'tabla-ancha', 'tabla-scroll', 'analisis-tabla'];

  function yaEnvuelta(tabla) {
    var padre = tabla.parentElement;
    if (!padre) return true;
    for (var i = 0; i < CONTENEDORES.length; i++) {
      if (padre.classList.contains(CONTENEDORES[i])) return true;
    }
    return false;
  }

  function envolver(raiz) {
    var tablas = (raiz || document).querySelectorAll('table.tabla');
    for (var i = 0; i < tablas.length; i++) {
      var tabla = tablas[i];
      if (yaEnvuelta(tabla)) continue;
      var envoltura = document.createElement('div');
      envoltura.className = 'tabla-envoltura';
      tabla.parentElement.insertBefore(envoltura, tabla);
      envoltura.appendChild(tabla);
    }
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', function () { envolver(document); });
  } else {
    envolver(document);
  }
  document.addEventListener('htmx:afterSwap', function (evento) {
    envolver(evento.target);
  });
})();

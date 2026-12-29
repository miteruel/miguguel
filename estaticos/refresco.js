// Recarga automática de las páginas de seguimiento (hallazgos, comprobaciones). El selector lo pone TPlantillas.SelectorRefresco:
// <select data-refresco-select>. Por defecto, el valor marcado en el HTML (10 s); la elección de cada navegador se guarda en
// localStorage. No recarga mientras el foco esté en un campo, para no perder lo que se escribe.
(function () {
  var CLAVE = 'miguguel.refresco';
  var temporizador = null;

  function leerGuardado() {
    try {
      var valor = localStorage.getItem(CLAVE);
      return valor === null ? null : parseInt(valor, 10);
    } catch (e) {
      return null;
    }
  }

  function guardar(segundos) {
    try {
      localStorage.setItem(CLAVE, String(segundos));
    } catch (e) {
      // Sin almacenamiento (ventana privada, datos bloqueados): la elección vale solo para esta página.
    }
  }

  function escribiendo() {
    var activo = document.activeElement;
    return !!activo && /^(INPUT|TEXTAREA|SELECT)$/.test(activo.tagName);
  }

  function programar(segundos) {
    if (temporizador !== null) {
      clearTimeout(temporizador);
      temporizador = null;
    }
    if (!segundos) {
      return;
    }
    temporizador = setTimeout(function () {
      if (escribiendo()) {
        programar(segundos);
        return;
      }
      location.reload();
    }, segundos * 1000);
  }

  function iniciar() {
    var selector = document.querySelector('select[data-refresco-select]');
    if (!selector) {
      return;
    }
    var segundos = leerGuardado();
    var opcion = null;
    for (var i = 0; i < selector.options.length; i++) {
      if (parseInt(selector.options[i].value, 10) === segundos) {
        opcion = selector.options[i];
      }
    }
    if (opcion) {
      selector.value = opcion.value;
    } else {
      segundos = parseInt(selector.value, 10) || 0;
    }
    programar(segundos);
    selector.addEventListener('change', function () {
      var nuevos = parseInt(selector.value, 10) || 0;
      guardar(nuevos);
      programar(nuevos);
    });
  }

  document.addEventListener('DOMContentLoaded', iniciar);
})();

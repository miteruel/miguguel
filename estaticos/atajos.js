// Copyright: Antonio Alcazar Ruiz 2026
/* MiGuguel: atajos de teclado del panel. JavaScript vanilla, sin dependencias.
 *
 * / enfoca el buscador        j / k  resultado siguiente / anterior
 * c copia la ruta             o      abre en el Explorador
 * ?  muestra u oculta la ayuda        Esc  sale del campo o cierra la ayuda
 *
 * Los atajos se ignoran mientras se escribe en un campo de texto (salvo Escape) y con Ctrl, Meta o Alt.
 * Los resultados llegan por htmx: se delega en document y se consulta el DOM en cada pulsación.
 */
(function () {
  'use strict';

  var CLASE_ACTIVO = 'resultado-activo';
  var SELECTOR_RESULTADO = 'article.resultado';
  // El botón «Abrir en el Explorador» se reconoce por su acción, no por su texto: el texto cambia con el idioma.
  var SELECTOR_BOTON_ABRIR = 'button[hx-post^="/archivo/abrir"], button[hx-post^="/carpeta/abrir"]';
  var TIPOS_QUE_NO_ESCRIBEN = ['checkbox', 'radio', 'button', 'submit', 'reset', 'file', 'range', 'color', 'hidden', 'image'];

  var ayuda = null;
  var elementoAnterior = null;
  var avisoCaja = null;
  var temporizadorAviso = null;

  function esCampoDeTexto(el) {
    if (!el) return false;
    if (el.isContentEditable) return true;
    if (el.tagName === 'TEXTAREA' || el.tagName === 'SELECT') return true;
    if (el.tagName === 'INPUT') return TIPOS_QUE_NO_ESCRIBEN.indexOf((el.type || '').toLowerCase()) === -1;
    return false;
  }

  function sinMovimiento() {
    return !!(window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches);
  }

  function resultados() {
    return Array.prototype.slice.call(document.querySelectorAll(SELECTOR_RESULTADO));
  }

  function resultadoActivo() {
    return document.querySelector(SELECTOR_RESULTADO + '.' + CLASE_ACTIVO);
  }

  function reiniciarSeleccion() {
    Array.prototype.forEach.call(document.querySelectorAll('.' + CLASE_ACTIVO), function (el) {
      el.classList.remove(CLASE_ACTIVO);
    });
  }

  function seleccionar(el) {
    reiniciarSeleccion();
    el.classList.add(CLASE_ACTIVO);
    el.scrollIntoView({ block: 'center', behavior: sinMovimiento() ? 'auto' : 'smooth' });
  }

  // Al llegar al principio o al final no se da la vuelta: la selección se queda donde está.
  function mover(delta) {
    var lista = resultados();
    if (lista.length === 0) return;
    var actual = resultadoActivo();
    var indice = actual ? lista.indexOf(actual) : -1;
    if (indice === -1) {
      seleccionar(lista[0]);
      return;
    }
    var nuevo = indice + delta;
    if (nuevo < 0 || nuevo >= lista.length) return;
    seleccionar(lista[nuevo]);
  }

  function copiarRespaldo(texto) {
    var area = document.createElement('textarea');
    area.value = texto;
    area.setAttribute('readonly', '');
    area.style.position = 'fixed';
    area.style.opacity = '0';
    document.body.appendChild(area);
    area.select();
    var copiado = false;
    try {
      copiado = document.execCommand('copy');
    } catch (error) {
      copiado = false;
    }
    document.body.removeChild(area);
    return copiado;
  }

  function copiarTexto(texto) {
    if (navigator.clipboard && navigator.clipboard.writeText) {
      return navigator.clipboard.writeText(texto).then(function () {
        return true;
      }, function () {
        return copiarRespaldo(texto);
      });
    }
    return Promise.resolve(copiarRespaldo(texto));
  }

  function aviso(texto) {
    if (!avisoCaja) return;
    avisoCaja.textContent = texto;
    avisoCaja.classList.add('visible');
    clearTimeout(temporizadorAviso);
    temporizadorAviso = setTimeout(function () {
      avisoCaja.classList.remove('visible');
    }, 1800);
  }

  function copiarRuta() {
    var resultado = resultadoActivo();
    if (!resultado) {
      aviso(tr('Selecciona un resultado con j o k'));
      return;
    }
    var migas = resultado.querySelector('.migas');
    var ruta = migas ? migas.textContent.trim() : '';
    if (!ruta) {
      aviso(tr('Este resultado no tiene ruta'));
      return;
    }
    copiarTexto(ruta).then(function (ok) {
      aviso(ok ? tr('Ruta copiada') : tr('No se pudo copiar la ruta'));
    });
  }

  function abrirEnExplorador() {
    var resultado = resultadoActivo();
    if (!resultado) {
      aviso(tr('Selecciona un resultado con j o k'));
      return;
    }
    var boton = resultado.querySelector(SELECTOR_BOTON_ABRIR);
    if (boton) {
      boton.click();
      return;
    }
    aviso(tr('Este resultado no tiene botón para abrir'));
  }

  function crearAyuda() {
    ayuda = document.createElement('section');
    ayuda.id = 'atajos-ayuda';
    ayuda.className = 'atajos-ayuda';
    ayuda.setAttribute('role', 'dialog');
    ayuda.setAttribute('aria-modal', 'false');
    ayuda.setAttribute('aria-labelledby', 'atajos-titulo');
    ayuda.hidden = true;
    ayuda.innerHTML =
      '<div class="atajos-caja">' +
      '<h2 id="atajos-titulo">' + tr('Atajos de teclado') + '</h2>' +
      '<dl class="atajos-lista">' +
      '<dt><kbd>/</kbd></dt><dd>' + tr('Enfocar el campo de búsqueda') + '</dd>' +
      '<dt><kbd>j</kbd> <kbd>k</kbd></dt><dd>' + tr('Resultado siguiente y anterior') + '</dd>' +
      '<dt><kbd>c</kbd></dt><dd>' + tr('Copiar la ruta del resultado seleccionado') + '</dd>' +
      '<dt><kbd>o</kbd></dt><dd>' + tr('Abrir el resultado en el Explorador') + '</dd>' +
      '<dt><kbd>?</kbd></dt><dd>' + tr('Mostrar u ocultar esta ayuda') + '</dd>' +
      '<dt><kbd>Esc</kbd></dt><dd>' + tr('Salir del campo de texto o cerrar la ayuda') + '</dd>' +
      '</dl>' +
      '<p class="atajos-nota">' + tr('Los atajos no se activan mientras escribes en un campo.') + '</p>' +
      '<button type="button" class="atajos-cerrar">' + tr('Cerrar') + '</button>' +
      '</div>';
    ayuda.querySelector('.atajos-cerrar').addEventListener('click', function () {
      ocultarAyuda(true);
    });
    document.body.appendChild(ayuda);
  }

  function mostrarAyuda() {
    if (!ayuda) return;
    elementoAnterior = document.activeElement;
    ayuda.hidden = false;
    ayuda.querySelector('.atajos-cerrar').focus();
  }

  function ocultarAyuda(restaurarFoco) {
    if (!ayuda || ayuda.hidden) return;
    ayuda.hidden = true;
    var anterior = elementoAnterior;
    elementoAnterior = null;
    if (restaurarFoco && anterior && document.body.contains(anterior) && !esCampoDeTexto(anterior) && anterior.focus) {
      anterior.focus();
    }
  }

  function alPulsar(e) {
    if (e.defaultPrevented || e.isComposing || typeof e.key !== 'string') return;
    var campo = esCampoDeTexto(document.activeElement);
    var ayudaAbierta = !!ayuda && !ayuda.hidden;

    if (e.key === 'Escape' || e.key === 'Esc') {
      if (campo) document.activeElement.blur();
      if (ayudaAbierta) ocultarAyuda(true);
      if (campo || ayudaAbierta) e.preventDefault();
      return;
    }

    if (campo || e.ctrlKey || e.metaKey || e.altKey) return;

    var tecla = e.key.length === 1 ? e.key.toLowerCase() : e.key;
    switch (tecla) {
      case '/':
        var buscador = document.querySelector('input[name=q]');
        if (!buscador) return;
        e.preventDefault();
        buscador.focus();
        break;
      case 'j':
        mover(1);
        break;
      case 'k':
        mover(-1);
        break;
      case 'c':
        copiarRuta();
        break;
      case 'o':
        abrirEnExplorador();
        break;
      case '?':
        e.preventDefault();
        if (ayudaAbierta) ocultarAyuda(true);
        else mostrarAyuda();
        break;
      default:
        break;
    }
  }

  function iniciar() {
    avisoCaja = document.createElement('div');
    avisoCaja.id = 'atajos-aviso';
    avisoCaja.className = 'atajos-aviso';
    avisoCaja.setAttribute('role', 'status');
    avisoCaja.setAttribute('aria-live', 'polite');
    document.body.appendChild(avisoCaja);

    crearAyuda();
    document.addEventListener('keydown', alPulsar);
    // Tras cada reemplazo de resultados por htmx la selección anterior ya no existe: se reinicia.
    document.addEventListener('htmx:afterSwap', reiniciarSeleccion);
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', iniciar);
  } else {
    iniciar();
  }
})();

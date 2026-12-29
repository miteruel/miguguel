// Copyright: Antonio Alcazar Ruiz 2026
/*
 * MiGuguel: autocompletado de identificadores en el campo de búsqueda (combobox ARIA, sin dependencias).
 *
 * Qué hace:
 *  - Mientras se escribe, pide a /sugerir/simbolos los nombres de símbolos que empiezan por la última palabra del
 *    campo. Retardo de 150 ms; cada tecla cancela la petición anterior (AbortController).
 *  - Teclado: ↓ y ↑ mueven la selección, Tab o Intro aceptan la sugerencia resaltada (sustituye solo la última
 *    palabra), Esc cierra. Sin sugerencia resaltada, Intro envía la búsqueda como siempre.
 *  - Aceptar dispara la búsqueda de htmx una vez: el formulario busca con «keyup changed», así que se envía un keyup.
 *  - Solo en los modos contenido, archivos, carpetas y usos. En preguntar y ejemplo el campo es otra cosa.
 *
 * Seguridad: el DOM se construye con createElement y textContent; nunca innerHTML con datos del servidor.
 * Resiliencia: si la petición falla, la lista se cierra sin más. Sin htmx, aceptar solo rellena el campo.
 */
(function () {
  'use strict';

  var RETARDO_MS = 150;
  var MAX_SUGERENCIAS = 10;
  var MODOS = ['contenido', 'archivos', 'carpetas', 'usos'];
  // Una palabra de identificador: letras, cifras y guion bajo, dos o más. Lo demás (-, comillas, clave:, *) no se sugiere.
  var PATRON_PALABRA = /^[\p{L}\p{N}_]{2,}$/u;
  var ID_LISTA = 'autocompletar-lista';

  var campo = null;     // input[name=q] del formulario #buscador
  var lista = null;     // ul role=listbox, colgada del body
  var datos = [];       // sugerencias mostradas: [{nombre, tipo}]
  var nodos = [];       // <li> mostrados, en el mismo orden que datos
  var resaltada = -1;
  var abierta = false;
  var temporizador = null;
  var peticion = null;  // AbortController de la petición en curso

  /* ---------- Lectura del campo y del formulario ---------- */

  // Última palabra del campo, si es un identificador sugerible; si no, ''.
  function palabraActual() {
    var coincidencia = /\S*$/.exec(campo.value);
    var palabra = coincidencia ? coincidencia[0] : '';
    return PATRON_PALABRA.test(palabra) ? palabra : '';
  }

  function modoActivo() {
    var modo = campo.form ? campo.form.querySelector('input[name="modo"]') : null;
    return !!modo && MODOS.indexOf(modo.value) !== -1;
  }

  function valorDelFormulario(nombre) {
    var control = campo.form ? campo.form.querySelector('[name="' + nombre + '"]') : null;
    return control ? control.value : '';
  }

  /* ---------- Lista desplegable ---------- */

  function crearLista() {
    lista = document.createElement('ul');
    lista.id = ID_LISTA;
    lista.className = 'autocompletar';
    lista.setAttribute('role', 'listbox');
    lista.setAttribute('aria-label', tr('Nombres de símbolos sugeridos'));
    lista.hidden = true;
    // Pulsar una sugerencia no quita el foco del campo; el clic lo acepta en el evento click.
    lista.addEventListener('mousedown', function (e) { e.preventDefault(); });
    lista.addEventListener('click', function (e) {
      var opcion = e.target && e.target.closest ? e.target.closest('[role="option"]') : null;
      if (opcion) {
        aceptar(Number(opcion.dataset.indice));
      }
    });
    document.body.appendChild(lista);
  }

  // Coloca la lista bajo el campo. Está en coordenadas del documento, así que sigue al desplazarse.
  function situar() {
    var rectangulo = campo.getBoundingClientRect();
    var ancho = Math.min(rectangulo.width, document.documentElement.clientWidth - 32);
    lista.style.left = Math.max(16, rectangulo.left + window.pageXOffset) + 'px';
    lista.style.top = (rectangulo.bottom + window.pageYOffset + 4) + 'px';
    lista.style.width = ancho + 'px';
  }

  function vaciar() {
    while (lista.firstChild) {
      lista.removeChild(lista.firstChild);
    }
    datos = [];
    nodos = [];
    resaltada = -1;
  }

  function pintar(sugerencias, palabra) {
    vaciar();
    datos = sugerencias;
    sugerencias.forEach(function (sugerencia, indice) {
      var opcion = document.createElement('li');
      opcion.id = ID_LISTA + '-' + indice;
      opcion.className = 'autocompletar-opcion';
      opcion.setAttribute('role', 'option');
      opcion.setAttribute('aria-selected', 'false');
      opcion.dataset.indice = String(indice);

      // La parte escrita va en negrita; el resto, normal. Todo como texto.
      var nombre = document.createElement('span');
      nombre.className = 'autocompletar-nombre';
      var escrita = document.createElement('strong');
      escrita.textContent = sugerencia.nombre.slice(0, palabra.length);
      nombre.appendChild(escrita);
      nombre.appendChild(document.createTextNode(sugerencia.nombre.slice(palabra.length)));

      var tipo = document.createElement('span');
      tipo.className = 'autocompletar-tipo';
      tipo.textContent = sugerencia.tipo;

      opcion.appendChild(nombre);
      opcion.appendChild(tipo);
      lista.appendChild(opcion);
      nodos.push(opcion);
    });
  }

  function mostrar(sugerencias, palabra) {
    if (sugerencias.length === 0) {
      cerrar();
      return;
    }
    pintar(sugerencias, palabra);
    lista.hidden = false;
    abierta = true;
    campo.setAttribute('aria-expanded', 'true');
    situar();
  }

  function cerrar() {
    cancelarPeticion();
    if (lista) {
      lista.hidden = true;
    }
    abierta = false;
    vaciar();
    if (campo) {
      campo.setAttribute('aria-expanded', 'false');
      campo.removeAttribute('aria-activedescendant');
    }
  }

  function resaltar(indice) {
    if (resaltada >= 0 && nodos[resaltada]) {
      nodos[resaltada].setAttribute('aria-selected', 'false');
      nodos[resaltada].classList.remove('activa');
    }
    resaltada = indice;
    var opcion = nodos[indice];
    if (!opcion) {
      campo.removeAttribute('aria-activedescendant');
      return;
    }
    opcion.setAttribute('aria-selected', 'true');
    opcion.classList.add('activa');
    campo.setAttribute('aria-activedescendant', opcion.id);
    desplazarA(opcion);
  }

  // La lista tiene altura máxima con desplazamiento: la opción resaltada debe quedar visible.
  function desplazarA(opcion) {
    var arriba = opcion.offsetTop;
    var abajo = opcion.offsetTop + opcion.offsetHeight;
    if (arriba < lista.scrollTop) {
      lista.scrollTop = arriba;
    } else if (abajo > lista.scrollTop + lista.clientHeight) {
      lista.scrollTop = abajo - lista.clientHeight;
    }
  }

  /* ---------- Peticiones ---------- */

  function cancelarPeticion() {
    if (temporizador !== null) {
      clearTimeout(temporizador);
      temporizador = null;
    }
    if (peticion) {
      peticion.abort();
      peticion = null;
    }
  }

  // Del JSON del servidor solo se aceptan nombres y tipos de texto, como mucho MAX_SUGERENCIAS.
  function leerSugerencias(json) {
    var salida = [];
    if (!json || !Array.isArray(json.sugerencias)) {
      return salida;
    }
    json.sugerencias.forEach(function (s) {
      if (s && typeof s.nombre === 'string' && typeof s.tipo === 'string' && s.nombre !== '' &&
          salida.length < MAX_SUGERENCIAS) {
        salida.push({ nombre: s.nombre, tipo: s.tipo });
      }
    });
    return salida;
  }

  function pedir() {
    temporizador = null;
    var palabra = palabraActual();
    if (!palabra || !modoActivo()) {
      cerrar();
      return;
    }
    cancelarPeticion();
    var control = new AbortController();
    peticion = control;
    var url = '/sugerir/simbolos?q=' + encodeURIComponent(palabra);
    var raiz = valorDelFormulario('raiz');
    if (raiz) {
      url += '&raiz=' + encodeURIComponent(raiz);
    }
    fetch(url, { signal: control.signal, headers: { Accept: 'application/json' } })
      .then(function (respuesta) {
        if (!respuesta.ok) {
          throw new Error('HTTP ' + respuesta.status);
        }
        return respuesta.json();
      })
      .then(function (json) {
        if (peticion !== control) {
          return; // Una petición posterior la ha sustituido.
        }
        peticion = null;
        if (palabraActual() !== palabra || !modoActivo()) {
          cerrar();
          return;
        }
        mostrar(leerSugerencias(json), palabra);
      })
      .catch(function () {
        // Un fallo de red o una cancelación no es un error para el usuario: la lista simplemente no aparece.
        if (peticion === control) {
          peticion = null;
          cerrar();
        }
      });
  }

  function alEscribir() {
    cancelarPeticion();
    if (!modoActivo() || !palabraActual()) {
      cerrar();
      return;
    }
    temporizador = setTimeout(pedir, RETARDO_MS);
  }

  /* ---------- Aceptar ---------- */

  // Dispara la búsqueda de htmx una vez. El formulario busca con «keyup changed»: el campo ya tiene otro valor.
  function dispararBusqueda() {
    if (window.htmx && typeof window.htmx.trigger === 'function') {
      window.htmx.trigger(campo, 'keyup');
    }
  }

  function aceptar(indice) {
    var sugerencia = datos[indice];
    if (!sugerencia) {
      return;
    }
    var valor = campo.value;
    var inicio = valor.search(/\S*$/);
    campo.value = valor.slice(0, inicio) + sugerencia.nombre;
    cerrar();
    campo.focus();
    campo.setSelectionRange(campo.value.length, campo.value.length);
    dispararBusqueda();
  }

  /* ---------- Teclado ---------- */

  function alTeclear(e) {
    if (!campo || e.target !== campo || e.isComposing) {
      return;
    }
    if (!abierta) {
      // Con la lista cerrada (por ejemplo tras Esc), ↓ vuelve a pedir sugerencias para la palabra actual.
      if (e.key === 'ArrowDown' && modoActivo() && palabraActual()) {
        e.preventDefault();
        cancelarPeticion();
        pedir();
      }
      return;
    }
    switch (e.key) {
      case 'ArrowDown':
        e.preventDefault();
        e.stopPropagation();
        resaltar(resaltada < nodos.length - 1 ? resaltada + 1 : 0);
        break;
      case 'ArrowUp':
        e.preventDefault();
        e.stopPropagation();
        resaltar(resaltada > 0 ? resaltada - 1 : nodos.length - 1);
        break;
      case 'Tab':
        if (resaltada >= 0 && !e.shiftKey) {
          e.preventDefault();
          aceptar(resaltada);
        }
        break;
      case 'Enter':
        if (resaltada >= 0) {
          e.preventDefault();
          e.stopPropagation();
          aceptar(resaltada);
        } else {
          // Sin sugerencia resaltada, Intro envía la búsqueda como siempre.
          cerrar();
        }
        break;
      case 'Escape':
        e.preventDefault();
        e.stopPropagation();
        cerrar();
        break;
      default:
        break;
    }
  }

  /* ---------- Arranque ---------- */

  // Enlaza el campo si existe en la página (solo la de búsqueda lo tiene).
  function buscarCampo() {
    var elemento = document.querySelector('#buscador input[name="q"]');
    if (!elemento || elemento === campo) {
      return;
    }
    campo = elemento;
    if (!lista) {
      crearLista();
    }
    campo.setAttribute('role', 'combobox');
    campo.setAttribute('aria-autocomplete', 'list');
    campo.setAttribute('aria-controls', ID_LISTA);
    campo.setAttribute('aria-expanded', 'false');
  }

  function iniciar() {
    buscarCampo();
    document.addEventListener('input', function (e) {
      if (campo && e.target === campo) {
        alEscribir();
      }
    });
    // Captura: se ejecuta antes que los atajos de teclado, que escuchan en el documento.
    document.addEventListener('keydown', alTeclear, true);
    document.addEventListener('focusout', function (e) {
      if (campo && e.target === campo) {
        cerrar();
      }
    });
    document.addEventListener('htmx:afterSettle', buscarCampo);
    window.addEventListener('resize', function () {
      if (abierta) {
        situar();
      }
    });
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', iniciar);
  } else {
    iniciar();
  }
})();

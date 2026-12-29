// Copyright: Antonio Alcazar Ruiz 2026
// Lectura en voz alta de la página: un botón fijo que lee el texto principal con la síntesis de voz del navegador.
// Si el navegador no tiene síntesis de voz, no aparece nada.
(function () {
  if (!('speechSynthesis' in window) || typeof SpeechSynthesisUtterance === 'undefined') {
    return;
  }

  var TEXTO_LEER = '🔊 ' + tr('Leer página');
  var TEXTO_PARAR = '■ ' + tr('Parar');
  var LIMITE_CARACTERES = 4000;

  var boton = document.createElement('button');
  boton.type = 'button';
  boton.className = 'boton-voz';
  boton.textContent = TEXTO_LEER;
  boton.setAttribute('aria-label', tr('Leer la página en voz alta'));

  function parar() {
    try {
      window.speechSynthesis.cancel();
    } catch (e) {
      // Sin síntesis disponible no hay nada que parar.
    }
    boton.textContent = TEXTO_LEER;
  }

  boton.addEventListener('click', function () {
    try {
      if (window.speechSynthesis.speaking) {
        parar();
        return;
      }
      var principal = document.querySelector('main') || document.body;
      var texto = (principal.innerText || '').replace(/\s+/g, ' ').trim().slice(0, LIMITE_CARACTERES);
      if (!texto) {
        return;
      }
      var lectura = new SpeechSynthesisUtterance(texto);
      lectura.lang = document.documentElement.lang || 'es';
      lectura.onend = parar;
      lectura.onerror = parar;
      boton.textContent = TEXTO_PARAR;
      window.speechSynthesis.speak(lectura);
    } catch (e) {
      parar();
    }
  });

  document.body.appendChild(boton);
})();

// Copyright: Antonio Alcazar Ruiz 2026
// Importar trabajos desde JSON: al elegir un archivo, su texto pasa al cuadro para revisarlo antes de importar.
(function () {
  'use strict';

  document.addEventListener('change', function (evento) {
    var entrada = evento.target;
    if (!entrada || entrada.id !== 'importar-archivo' || !entrada.files || entrada.files.length === 0) {
      return;
    }
    var lector = new FileReader();
    lector.onload = function () {
      document.getElementById('importar-texto').value = lector.result;
    };
    lector.readAsText(entrada.files[0], 'UTF-8');
  });
})();

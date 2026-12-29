// Copyright: Antonio Alcazar Ruiz 2026
/* MiGuguel: descargar el informe de una receta como un HTML suelto, sin scripts. Solo se carga en /recetas/informe. */
(function () {
  'use strict';

  var boton = document.getElementById('receta-descargar');
  var informe = document.getElementById('receta-informe');
  if (!boton || !informe) return;

  function escapar(texto) {
    return texto.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  }

  boton.addEventListener('click', function () {
    var copia = informe.cloneNode(true);
    // Fuera de MiGuguel, un enlace relativo no lleva a ningún sitio.
    copia.querySelectorAll('a[href]').forEach(function (a) { a.setAttribute('href', new URL(a.getAttribute('href'), location.href).href); });
    var aMedias = copia.querySelector('.receta-hueco, [hx-get]');
    copia.querySelectorAll('*').forEach(function (e) {
      Array.prototype.slice.call(e.attributes).forEach(function (a) { if (a.name.indexOf('hx-') === 0) e.removeAttribute(a.name); });
    });
    var nombre = informe.dataset.nombre;
    var html = '<!doctype html><html lang="' + document.documentElement.lang + '"><head><meta charset="utf-8"><title>' + escapar(nombre) +
      '</title><style>body{font-family:system-ui,sans-serif;max-width:1000px;margin:24px auto;padding:0 16px;line-height:1.5}' +
      'pre{white-space:pre-wrap;overflow-wrap:anywhere;border:1px solid #ccc;border-radius:8px;padding:10px;font-size:13px}' +
      '.hw-error,.aviso{border-left:4px solid #c62f3f;padding-left:10px}.meta{color:#555;font-size:14px}</style></head><body><h1>' +
      escapar(nombre) + '</h1>' + (aMedias ? '<p class="aviso">' + escapar(tr('Informe a medias: se descargó antes de terminar.')) + '</p>' : '') +
      copia.innerHTML + '</body></html>';
    var enlace = document.createElement('a');
    enlace.href = URL.createObjectURL(new Blob([html], { type: 'text/html' }));
    enlace.download = nombre.replace(/[\\/:*?"<>|]+/g, '-') + '.html';
    enlace.click();
    setTimeout(function () { URL.revokeObjectURL(enlace.href); }, 1000);
  });
})();

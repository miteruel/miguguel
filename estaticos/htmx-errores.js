// Avisos cuando una petición htmx falla: htmx no cambia el contenido ante un error, y sin esto el usuario no ve nada.
(function () {
  function avisar(destino, texto) {
    if (!destino || !destino.parentNode) {
      return;
    }
    var aviso = document.createElement('p');
    aviso.className = 'aviso';
    aviso.setAttribute('role', 'alert');
    aviso.textContent = texto;
    destino.parentNode.insertBefore(aviso, destino);
    setTimeout(function () {
      if (aviso.parentNode) {
        aviso.parentNode.removeChild(aviso);
      }
    }, 15000);
  }
  document.body.addEventListener('htmx:responseError', function (e) {
    var estado = e.detail && e.detail.xhr ? e.detail.xhr.status : 0;
    avisar(e.detail && e.detail.target, trf('No se pudo completar la acción (error %d). Prueba de nuevo; si sigue, mira el registro de errores.', estado));
  });
  document.body.addEventListener('htmx:sendError', function (e) {
    avisar(e.detail && e.detail.target, tr('No hay conexión con MiGuguel. Revisa que el servidor esté en marcha.'));
  });
})();
// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Prompts;

// Crear y editar los textos de los prompts de Procesos IA desde la web. El texto se guarda en prompts\<id>.txt junto
// al programa. Los del programa tienen un texto por defecto en el código; los propios no tienen.

interface

uses
  Web.HTTPApp;

type
  TControladorPrompts = class sealed
  public
    class procedure Nuevo(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Crear(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Editar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Guardar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Restaurar(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Semantica.Prompts,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  RutaEditar = '/prompts/editar?id=';

procedure Pagina(AResponse: TWebResponse; AStatus: Integer; const ATitulo, AContenido: string);
begin
  AResponse.StatusCode := AStatus;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', ATitulo)
    .Replace('<!--CONTENIDO-->', AContenido);
end;

procedure Redirigir(AResponse: TWebResponse; const ARuta: string);
begin
  // Post/Redirect/Get: tras guardar, la página se carga sin repetir el envío.
  AResponse.StatusCode := 303;
  AResponse.ContentType := 'text/plain; charset=utf-8';
  AResponse.SetCustomHeader('Location', ARuta);
  AResponse.Content := '';
end;

function PaginaDeError(const AMensaje: string): string;
begin
  Result := '<h2>' + Tr('No se puede completar') + '</h2><p class="aviso">' + TPlantillas.Escapar(AMensaje) + '</p>' +
    '<p><a href="/procesos">' + Tr('Volver a Procesos IA') + '</a></p>';
end;

function CampoTexto(const ATexto, ABoton: string): string;
begin
  Result := '<label>' + Tr('Texto') + ' <textarea name="texto" rows="16" maxlength="' + IntToStr(TCatalogoPrompts.MaximoCaracteres) +
    '">' + TPlantillas.Escapar(ATexto) + '</textarea></label>' +
    '<button type="submit">' + ABoton + '</button>';
end;

class procedure TControladorPrompts.Nuevo(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  Pagina(AResponse, 200, Tr('Nuevo prompt'), '<h2>' + Tr('Nuevo prompt') + '</h2>' +
    '<p class="meta">' + TrF('El nombre tiene letras minúsculas, números, puntos, guiones y guiones bajos (hasta %d ' +
    'caracteres). Se guarda en <code>prompts\</code> y aparece en Procesos IA para usarlo en las consultas.',
    [TCatalogoPrompts.MaximoIdPrompt]) + '</p>' +
    '<form method="post" action="/prompts/crear">' +
    '<label>' + Tr('Nombre') + ' <input name="id" maxlength="' + IntToStr(TCatalogoPrompts.MaximoIdPrompt) +
    '" required></label>' +
    CampoTexto('', Tr('Crear prompt')) + '</form>' +
    '<p><a href="/procesos">' + Tr('Volver a Procesos IA') + '</a></p>');
end;

class procedure TControladorPrompts.Crear(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: string;
begin
  LId := LowerCase(Trim(ParametroCuerpo(ARequest, 'id')));
  try
    TCatalogoPrompts.Crear(LId, ParametroCuerpo(ARequest, 'texto'));
  except
    on E: EArgumentException do
    begin
      Pagina(AResponse, 400, Tr('Prompt no creado'), PaginaDeError(E.Message));
      Exit;
    end;
  end;
  Redirigir(AResponse, RutaEditar + LId + '&aviso=creado');
end;

class procedure TControladorPrompts.Editar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId, LAviso, LTexto, LDefecto, LOrigen, LBoton: string;
  LPropio: Boolean;
begin
  LId := Trim(ParametroConsulta(ARequest, 'id'));
  LAviso := ParametroConsulta(ARequest, 'aviso');
  try
    LDefecto := TCatalogoPrompts.Defecto(LId);
  except
    on E: EArgumentException do
    begin
      Pagina(AResponse, 404, Tr('Prompt no encontrado'), PaginaDeError(E.Message));
      Exit;
    end;
  end;
  LTexto := TCatalogoPrompts.Plantilla(LId);
  LPropio := TCatalogoPrompts.Propio(LId);
  if LPropio then
  begin
    LOrigen := TrF('Prompt propio: archivo <code>prompts\%s.txt</code>. No tiene texto por defecto.',
      [TPlantillas.Escapar(LId)]);
    LBoton := Tr('Quitar este prompt');
  end
  else
  begin
    LOrigen := IfThen(TCatalogoPrompts.Personalizado(LId),
      TrF('Texto personalizado: archivo <code>prompts\%s.txt</code>.', [TPlantillas.Escapar(LId)]),
      TrF('Texto por defecto del programa. Al guardar se crea <code>prompts\%s.txt</code>, que manda sobre el del ' +
      'programa.', [TPlantillas.Escapar(LId)]));
    LBoton := Tr('Restaurar el texto por defecto');
  end;

  Pagina(AResponse, 200, Tr('Editar prompt'), '<h2>' + TrF('Prompt «%s»', [TPlantillas.Escapar(LId)]) + '</h2>' +
    IfThen(LAviso = 'creado', '<p class="aviso">' + Tr('Prompt creado. Ya aparece en Procesos IA.') + '</p>', '') +
    IfThen(LAviso = 'guardado', '<p class="aviso">' + Tr('Texto guardado. Se usa en la siguiente consulta.') + '</p>', '') +
    IfThen(LAviso = 'restaurado', IfThen(LPropio,
      '<p class="aviso">' + TrF('Prompt quitado de la lista. Su archivo queda como <code>%s.txt.anterior</code>.',
      [TPlantillas.Escapar(LId)]) + '</p>',
      '<p class="aviso">' + TrF('Texto por defecto restaurado. El personalizado queda como <code>%s.txt.anterior</code>.',
      [TPlantillas.Escapar(LId)]) + '</p>'), '') +
    '<p class="meta">' + LOrigen + '</p>' +
    IfThen(LTexto.Contains('{idioma}') or LDefecto.Contains('{idioma}'), '<p class="meta">' +
      TrF('Al llamar al modelo, %s se cambia por el idioma de la petición («español», «inglés»...).',
      ['<code>{idioma}</code>']) + '</p>', '') +
    '<form method="post" action="/prompts/guardar">' +
    '<input type="hidden" name="id" value="' + TPlantillas.Escapar(LId) + '">' +
    CampoTexto(LTexto, Tr('Guardar')) + '</form>' +
    '<form method="post" action="/prompts/restaurar">' +
    '<input type="hidden" name="id" value="' + TPlantillas.Escapar(LId) + '">' +
    '<button type="submit">' + LBoton + '</button></form>' +
    IfThen(LPropio, '', '<details><summary>' + Tr('Texto por defecto del programa') + '</summary><pre>' +
      TPlantillas.Escapar(LDefecto) + '</pre></details>') +
    '<p><a href="/procesos">' + Tr('Volver a Procesos IA') + '</a></p>');
end;

class procedure TControladorPrompts.Guardar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: string;
begin
  LId := Trim(ParametroCuerpo(ARequest, 'id'));
  try
    TCatalogoPrompts.Guardar(LId, ParametroCuerpo(ARequest, 'texto'));
  except
    on E: EArgumentException do
    begin
      Pagina(AResponse, 400, Tr('Prompt no guardado'), PaginaDeError(E.Message));
      Exit;
    end;
  end;
  Redirigir(AResponse, RutaEditar + LId + '&aviso=guardado');
end;

class procedure TControladorPrompts.Restaurar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: string;
begin
  LId := Trim(ParametroCuerpo(ARequest, 'id'));
  try
    TCatalogoPrompts.Restaurar(LId);
  except
    on E: EArgumentException do
    begin
      Pagina(AResponse, 400, Tr('Prompt no restaurado'), PaginaDeError(E.Message));
      Exit;
    end;
  end;
  Redirigir(AResponse, RutaEditar + LId + '&aviso=restaurado');
end;

end.

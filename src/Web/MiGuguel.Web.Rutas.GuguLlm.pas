// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Rutas.GuguLlm;

interface

uses
  Web.HTTPApp,
  MiGuguel.Web.Rutas;

function DefinicionesGuguLlm: TArray<TDefinicionRuta>;
function DespacharGuguLlm(ARuta: TRutaWeb; ARequest: TWebRequest; AResponse: TWebResponse): Boolean;

implementation

uses
  MiGuguel.Web.Controladores.Dialogos,
  MiGuguel.Web.Controladores.GuguLlm;

function DefinicionesGuguLlm: TArray<TDefinicionRuta>;
begin
  Result := [
    Definir('GET', '/auditoria-gugu', rwAuditoriaGugu),
    Definir('GET', '/auditoria-gugu/exportar', rwAuditoriaGuguExportar),
    Definir('GET', '/sobres-gugu', rwSobresGugu),
    Definir('GET', '/sobres-gugu/sesion', rwSobresGuguSesion),
    Definir('POST', '/sobres-gugu/crear', rwSobresGuguCrear),
    Definir('POST', '/sobres-gugu/unirse', rwSobresGuguUnirse),
    Definir('POST', '/sobres-gugu/enviar', rwSobresGuguEnviar),
    Definir('POST', '/sobres-gugu/cerrar', rwSobresGuguCerrar),
    Definir('POST', '/sobres-gugu/clave', rwSobresGuguClave),
    Definir('POST', '/sobres-gugu/token', rwSobresGuguToken),
    Definir('GET', '/dialogos', rwDialogos),
    Definir('GET', '/dialogo', rwDialogo),
    Definir('POST', '/dialogos/archivar', rwDialogosArchivar)
  ];
end;

function DespacharGuguLlm(ARuta: TRutaWeb; ARequest: TWebRequest; AResponse: TWebResponse): Boolean;
begin
  Result := True;
  case ARuta of
    rwAuditoriaGugu: TControladorGuguLlm.Pagina(ARequest, AResponse);
    rwAuditoriaGuguExportar: TControladorGuguLlm.Exportar(ARequest, AResponse);
    rwSobresGugu: TControladorGuguLlm.Sobres(ARequest, AResponse);
    rwSobresGuguSesion: TControladorGuguLlm.Sesion(ARequest, AResponse);
    rwSobresGuguCrear: TControladorGuguLlm.Crear(ARequest, AResponse);
    rwSobresGuguUnirse: TControladorGuguLlm.Unirse(ARequest, AResponse);
    rwSobresGuguEnviar: TControladorGuguLlm.Enviar(ARequest, AResponse);
    rwSobresGuguCerrar: TControladorGuguLlm.Cerrar(ARequest, AResponse);
    rwSobresGuguClave: TControladorGuguLlm.Clave(ARequest, AResponse);
    rwSobresGuguToken: TControladorGuguLlm.Token(ARequest, AResponse);
    rwDialogos: TControladorDialogos.Pagina(ARequest, AResponse);
    rwDialogo: TControladorDialogos.Detalle(ARequest, AResponse);
    rwDialogosArchivar: TControladorDialogos.Archivar(ARequest, AResponse);
  else
    Result := False;
  end;
end;

initialization
  TRegistroRutas.Registrar(DefinicionesGuguLlm, DespacharGuguLlm);

end.

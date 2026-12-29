// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Servicios;

// Servicios de la capa web detrás de interfaces (fase 1 de la inyección de dependencias). El adaptador por defecto
// reenvía a TPlantillas y no cambia el comportamiento. TServiciosWeb.FijarPlantillas permite otra implementación.

interface

type
  /// <summary>Plantillas HTML de la aplicación: renderizado y escapado.</summary>
  IPlantillas = interface
    function Renderizar(const ANombre: string): string;
    function Escapar(const ATexto: string): string;
  end;

  /// <summary>Reenvía a TPlantillas.</summary>
  TAdaptadorPlantillas = class(TInterfacedObject, IPlantillas)
  public
    function Renderizar(const ANombre: string): string;
    function Escapar(const ATexto: string): string;
  end;

  /// <summary>Punto de composición de la capa web. Fijar nil vuelve al adaptador por defecto.</summary>
  TServiciosWeb = class sealed
  public
    class function Plantillas: IPlantillas; static;
    class procedure FijarPlantillas(AServicio: IPlantillas); static;
  end;

implementation

uses
  MiGuguel.Web.Plantillas;

var
  GPlantillas: IPlantillas;

function TAdaptadorPlantillas.Renderizar(const ANombre: string): string;
begin
  Result := TPlantillas.Renderizar(ANombre);
end;

function TAdaptadorPlantillas.Escapar(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

class function TServiciosWeb.Plantillas: IPlantillas;
begin
  if GPlantillas = nil then
    GPlantillas := TAdaptadorPlantillas.Create;
  Result := GPlantillas;
end;

class procedure TServiciosWeb.FijarPlantillas(AServicio: IPlantillas);
begin
  GPlantillas := AServicio;
end;

end.

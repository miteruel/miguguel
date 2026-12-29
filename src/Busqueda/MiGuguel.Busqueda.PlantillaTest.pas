// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.PlantillaTest;

// Esqueleto de un test DUnitX para una rutina, con sus llamadas reales del código (primero las de los tests). No inventa
// valores: el test queda fallando con un TODO hasta que alguien lo complete con un caso real. Solo lee.

interface

uses
  MiGuguel.Datos.Trabajos;

type
  TPlantillaTest = class sealed
  public
    /// <summary>Plantilla en Pascal para la rutina ANombre (sin clase) del trabajo. Vacía con un mensaje si no existe.</summary>
    class function Generar(const ATrabajo: TTrabajo; const ANombre: string): string; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Busqueda.Revision,
  MiGuguel.Datos.Conexion;

const
  MaximoEjemplos = 3;

type
  TRutinaEncontrada = record
    Padre: string;
    Nombre: string;
    Firma: string;
    Unidad: string;
    Ruta: string;
  end;

/// <summary>La primera rutina con ese nombre en el trabajo, con su unidad. False si no hay ninguna.</summary>
function BuscarRutina(ATrabajoId: Integer; const ANombre: string; out ARutina: TRutinaEncontrada): Boolean;
var
  LConsulta: TFDQuery;
begin
  Result := False;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT s.padre, s.nombre, s.firma, a.nombre, a.ruta FROM simbolos s ' +
        'JOIN archivos a ON a.id = s.archivo_id ' +
        'WHERE a.trabajo_id = ? AND s.nombre_minusculas = ? AND s.tipo IN (''procedure'', ''function'', ''constructor'', ''destructor'') ' +
        'ORDER BY (s.linea_fin - s.linea_inicio) DESC, a.ruta_minusculas, s.linea_inicio LIMIT 1',
        [ATrabajoId, LowerCase(ANombre)]);
      if not LConsulta.Eof then
      begin
        ARutina.Padre := LConsulta.Fields[0].AsString;
        ARutina.Nombre := LConsulta.Fields[1].AsString;
        ARutina.Firma := LConsulta.Fields[2].AsString;
        ARutina.Unidad := ChangeFileExt(LConsulta.Fields[3].AsString, '');
        ARutina.Ruta := LConsulta.Fields[4].AsString;
        Result := True;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;
end;

/// <summary>Nombre de fixture válido en Pascal a partir del nombre de la unidad: MiGuguel.Datos.X → TTestsMiGuguelDatosX.</summary>
function NombreFixture(const AUnidad: string): string;
var
  LPartes: TArray<string>;
  LParte: string;
begin
  Result := 'TTests';
  LPartes := AUnidad.Split(['.']);
  for LParte in LPartes do
    Result := Result + LParte;
end;

/// <summary>Texto de una línea de un archivo, sin sangría. Vacío si no se puede leer.</summary>
function TextoLinea(const ARuta: string; ALinea: Integer): string;
var
  LLineas: TArray<string>;
begin
  Result := '';
  try
    LLineas := TFile.ReadAllLines(ARuta, TEncoding.UTF8);
    if (ALinea >= 1) and (ALinea <= Integer(Length(LLineas))) then
      Result := Trim(LLineas[ALinea - 1]);
  except
    Result := '';
  end;
end;

class function TPlantillaTest.Generar(const ATrabajo: TTrabajo; const ANombre: string): string;
var
  LRutina: TRutinaEncontrada;
  LEjemplos: TArray<TEjemploUso>;
  LEjemplo: TEjemploUso;
  LNombreProc, LLinea: string;
  LSb: TStringBuilder;
  I: Integer;
begin
  if not BuscarRutina(ATrabajo.Id, ANombre, LRutina) then
    Exit(TrF('No hay ninguna rutina llamada «%s» en el trabajo «%s».', [ANombre, ATrabajo.Nombre]));

  // Nombre del procedimiento de prueba: Clase_Rutina_Caso, sin puntos ni caracteres raros.
  if LRutina.Padre <> '' then
    LNombreProc := LRutina.Padre + '_' + LRutina.Nombre
  else
    LNombreProc := LRutina.Nombre;
  LNombreProc := LNombreProc + '_CasoReal';

  LSb := TStringBuilder.Create;
  try
    LSb.AppendLine(TrF('// Plantilla de prueba para «%s» (%s).', [LRutina.Firma, LRutina.Unidad]));
    LSb.AppendLine(Tr('// Completa los valores con un caso real y quita el Fail: hasta entonces la prueba falla a ' +
        'propósito.'));
    LSb.AppendLine('[Test] procedure ' + LNombreProc + ';');
    LSb.AppendLine(TrF('// En %s (la clase de prueba de esa unidad), así:', [NombreFixture(LRutina.Unidad)]));
    LSb.AppendLine('procedure ' + NombreFixture(LRutina.Unidad) + '.' + LNombreProc + ';');
    LSb.AppendLine('var');
    LSb.AppendLine('  ' + Tr('// TODO: declara los parámetros de la firma y dales valores reales.'));
    LSb.AppendLine('begin');

    LEjemplos := TEjemplosUso.Buscar(LRutina.Nombre, MaximoEjemplos);
    if Length(LEjemplos) = 0 then
      LSb.AppendLine('  ' + Tr('// Ninguna llamada indexada: mira el archivo para ver cómo se usa.'))
    else
    begin
      LSb.AppendLine('  ' + Tr('// Llamadas reales (las de tests primero). Copia la que mejor se parezca a lo que ' +
          'quieres probar:'));
      for I := 0 to Integer(High(LEjemplos)) do
      begin
        LEjemplo := LEjemplos[I];
        LLinea := TextoLinea(LEjemplo.Ruta, LEjemplo.Linea);
        LSb.AppendLine('  //   ' + ExtractFileName(LEjemplo.Ruta) + ':' + IntToStr(LEjemplo.Linea) +
          IfThen(LEjemplo.EnTest, ' (test)', '') + '  ' + LLinea);
      end;
    end;
    LSb.AppendLine('  Assert.Fail(''TODO: completa la prueba con un caso real'');');
    LSb.AppendLine('end;');
    Result := LSb.ToString;
  finally
    LSb.Free;
  end;
end;

end.

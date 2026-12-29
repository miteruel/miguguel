// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Informe;

interface

uses
  MiGuguel.Busqueda.Informes;

type
  /// <summary>
  /// Informe de revisión de un trabajo en Markdown: mapa, cambios de la última indexación, cambios juntos sin uses,
  /// decisiones de la carpeta y rutinas sin usos con su confianza. Lo usan la descarga /informe y el MCP.
  /// </summary>
  TInforme = class sealed
  public const
    MaxCambiosJuntos = 10;
    MaxDecisiones = 20;
    MaxRutinas = 15;
  public
    /// <summary>Informe completo del trabajo ATrabajoId, llamado ANombre y con raíz ARaiz.</summary>
    class function Markdown(ATrabajoId: Integer; const ANombre, ARaiz: string): string; static;
    /// <summary>
    /// El apartado de rutinas sin usos, con todas las que hay: cuántas de cada confianza y las MaxRutinas primeras, de la
    /// confianza más alta a la más baja.
    /// </summary>
    class function TextoRutinas(const ARutinas: TArray<TRutinaSinUsos>): string; static;
    /// <summary>Nombre apto para un archivo: letras, números, guion y guion bajo; el resto se cambia por guion.</summary>
    class function NombreSeguro(const ATexto: string): string; static;
  end;

implementation

uses
  MiGuguel.Busqueda.Confianza,
  System.Generics.Collections,
  System.SysUtils,
  System.Math,
  MiGuguel.Busqueda.CoCambios,
  MiGuguel.Busqueda.Mapa,
  MiGuguel.Datos.Decisiones,
  MiGuguel.Nucleo.Idioma;

procedure SeccionMapa(const ANombre: string; ASalida: TStringBuilder);
var
  LMapa: TMapaCapas;
  LNodo: TNodoMapa;
  LCiclicos: TList<string>;
begin
  LMapa := TMapa.Construir(ANombre);
  ASalida.AppendLine(Tr('## Mapa'));
  ASalida.AppendLine(TrF('- %d unidades, %d dependencias, %d grupos en ciclo.', [LMapa.TotalNodos,
    LMapa.TotalAristas, LMapa.Ciclos]));
  if Length(LMapa.Nodos) = 0 then
    Exit;
  LCiclicos := TList<string>.Create;
  try
    for LNodo in LMapa.Nodos do
      if LNodo.EnCiclo then
        LCiclicos.Add(LNodo.Nombre);
    if LCiclicos.Count > 0 then
      ASalida.AppendLine(TrF('- Unidades en ciclo: %s', [string.Join(', ', LCiclicos.ToArray)]));
  finally
    LCiclicos.Free;
  end;
  ASalida.AppendLine;
end;

procedure SeccionCambios(const ANombre: string; ASalida: TStringBuilder);
var
  LResumen: TArray<TResumenCambios>;
  LLinea: TResumenCambios;
begin
  ASalida.AppendLine(Tr('## Cambios en la última indexación'));
  LResumen := TInformes.ResumenDeCambios(ANombre);
  if Length(LResumen) = 0 then
    ASalida.AppendLine(Tr('- Sin cambios registrados.'))
  else
    for LLinea in LResumen do
      ASalida.Append('- ').Append(LLinea.Tipo).Append(': ').Append(LLinea.Cantidad).Append(' (').Append(LLinea.Fecha)
        .AppendLine(')');
  ASalida.AppendLine;
end;

procedure SeccionCambiosJuntos(ATrabajoId: Integer; const ANombre: string; ASalida: TStringBuilder);
var
  LPares: TArray<TParCambio>;
  I: Integer;
begin
  ASalida.AppendLine(Tr('## Cambios juntos sin uses'));
  LPares := TCoCambios.Pares(ATrabajoId, ANombre);
  if Length(LPares) = 0 then
    ASalida.AppendLine(Tr('- Ninguna pareja.'))
  else
    for I := 0 to Integer(Length(LPares)) - 1 do
    begin
      if I >= TInforme.MaxCambiosJuntos then
        Break;
      ASalida.AppendLine(TrF('- %s ↔ %s: %d veces', [LPares[I].Ruta1, LPares[I].Ruta2, LPares[I].Veces]));
    end;
  ASalida.AppendLine;
end;

procedure SeccionDecisiones(const ARaiz: string; ASalida: TStringBuilder);
var
  LDecisiones: TArray<TDecision>;
  LDecision: TDecision;
begin
  ASalida.AppendLine(Tr('## Decisiones recientes'));
  LDecisiones := TDecisiones.DeRaiz(ARaiz, TInforme.MaxDecisiones);
  if Length(LDecisiones) = 0 then
    ASalida.AppendLine(Tr('- Ninguna decisión registrada.'))
  else
    for LDecision in LDecisiones do
      ASalida.Append('- ').Append(LDecision.Creada).Append(' · ').Append(LDecision.Ruta).Append(': ')
        .AppendLine(LDecision.Texto);
  ASalida.AppendLine;
end;

class function TInforme.TextoRutinas(const ARutinas: TArray<TRutinaSinUsos>): string;
const
  Niveles: array[0..2] of string = ('alta', 'media', 'baja');
var
  LSalida: TStringBuilder;
  LPorNivel: array[0..2] of TArray<TRutinaSinUsos>;
  LRutina: TRutinaSinUsos;
  LNivel: string;
  I, J, LMostradas: Integer;
begin
  for LRutina in ARutinas do
  begin
    LNivel := TConfianzaMuerta.Nivel(LRutina.Nombre, LRutina.Ruta);
    I := 2;
    if LNivel = Niveles[0] then
      I := 0
    else if LNivel = Niveles[1] then
      I := 1;
    LPorNivel[I] := LPorNivel[I] + [LRutina];
  end;
  LSalida := TStringBuilder.Create;
  try
    LSalida.AppendLine(TrF('- %d en total. Confianza alta: %d, media: %d, baja: %d.', [Length(ARutinas),
      Length(LPorNivel[0]), Length(LPorNivel[1]), Length(LPorNivel[2])]));
    LMostradas := 0;
    for I := 0 to 2 do
      for J := 0 to Min(Integer(Length(LPorNivel[I])), MaxRutinas - LMostradas) - 1 do
      begin
        LRutina := LPorNivel[I][J];
        LSalida.Append('- [').Append(Niveles[I]).Append('] ').Append(LRutina.Nombre).Append(' · ').Append(LRutina.Ruta)
          .Append(':').Append(LRutina.LineaInicio).AppendLine;
        Inc(LMostradas);
      end;
    Result := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

procedure SeccionRutinas(const ANombre: string; ASalida: TStringBuilder);
var
  LTotal: Integer;
begin
  ASalida.AppendLine(Tr('## Rutinas sin usos'));
  ASalida.AppendLine(TInforme.TextoRutinas(TInformes.SinUsos(ANombre, '', 1, LTotal, MaxInt)));
end;

class function TInforme.NombreSeguro(const ATexto: string): string;
var
  C: Char;
begin
  Result := '';
  for C in ATexto do
    if CharInSet(C, ['a'..'z', 'A'..'Z', '0'..'9', '-', '_']) then
      Result := Result + C
    else
      Result := Result + '-';
  if Result = '' then
    Result := 'trabajo';
end;

class function TInforme.Markdown(ATrabajoId: Integer; const ANombre, ARaiz: string): string;
var
  LSalida: TStringBuilder;
begin
  LSalida := TStringBuilder.Create;
  try
    LSalida.AppendLine(TrF('# Informe de revisión: %s', [ANombre]));
    LSalida.AppendLine;
    LSalida.AppendLine(TrF('Carpeta: %s', [ARaiz]));
    LSalida.AppendLine;
    SeccionMapa(ANombre, LSalida);
    SeccionCambios(ANombre, LSalida);
    SeccionCambiosJuntos(ATrabajoId, ANombre, LSalida);
    SeccionDecisiones(ARaiz, LSalida);
    SeccionRutinas(ANombre, LSalida);
    Result := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

end.

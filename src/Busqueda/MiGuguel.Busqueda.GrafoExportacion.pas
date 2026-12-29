// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.GrafoExportacion;

interface

uses
  MiGuguel.Busqueda.Grafo;

type
  /// <summary>
  /// Exporta un grafo de dependencias a formatos de herramientas externas: GraphML (Gephi, yEd) y DOT (Graphviz).
  /// Todo el texto se genera en memoria; la web lo descarga como archivo.
  /// </summary>
  TExportacionGrafo = class sealed
  public
    class function GraphMl(AGrafo: TGrafoUnidades): string; static;
    class function Dot(AGrafo: TGrafoUnidades): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.SysUtils;

function EscaparXml(const ATexto: string): string;
begin
  Result := StringReplace(ATexto, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, '<', '&lt;', [rfReplaceAll]);
  Result := StringReplace(Result, '>', '&gt;', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '&quot;', [rfReplaceAll]);
  Result := StringReplace(Result, '''', '&apos;', [rfReplaceAll]);
end;

function EntreComillasDot(const ATexto: string): string;
begin
  Result := '"' + StringReplace(StringReplace(ATexto, '\', '\\', [rfReplaceAll]), '"', '\"', [rfReplaceAll]) + '"';
end;

class function TExportacionGrafo.GraphMl(AGrafo: TGrafoUnidades): string;
var
  LSalida: TStringBuilder;
  LNodos: TArray<string>;
  LAristas: TArray<TAristaUnidad>;
  LIndices: TDictionary<string, Integer>;
  LArista: TAristaUnidad;
  I: Integer;
begin
  LNodos := AGrafo.Nodos;
  LAristas := AGrafo.Aristas;
  LIndices := TDictionary<string, Integer>.Create;
  LSalida := TStringBuilder.Create;
  try
    LSalida.AppendLine('<?xml version="1.0" encoding="UTF-8"?>')
      .AppendLine('<graphml xmlns="http://graphml.graphdrawing.org/xmlns">')
      .AppendLine('  <key id="nombre" for="node" attr.name="nombre" attr.type="string"/>')
      .AppendLine('  <key id="seccion" for="edge" attr.name="seccion" attr.type="string"/>')
      .AppendLine('  <graph id="dependencias" edgedefault="directed">');
    for I := 0 to Integer(High(LNodos)) do
    begin
      LIndices.Add(LowerCase(LNodos[I]), I);
      LSalida.AppendLine('    <node id="n' + IntToStr(I) + '"><data key="nombre">' + EscaparXml(LNodos[I]) +
        '</data></node>');
    end;
    for LArista in LAristas do
      LSalida.AppendLine('    <edge source="n' + IntToStr(LIndices[LowerCase(LArista.Desde)]) + '" target="n' +
        IntToStr(LIndices[LowerCase(LArista.Hacia)]) + '"><data key="seccion">' + EscaparXml(LArista.Seccion) +
        '</data></edge>');
    LSalida.AppendLine('  </graph>').AppendLine('</graphml>');
    Result := LSalida.ToString;
  finally
    LSalida.Free;
    LIndices.Free;
  end;
end;

class function TExportacionGrafo.Dot(AGrafo: TGrafoUnidades): string;
var
  LSalida: TStringBuilder;
  LNodos: TArray<string>;
  LAristas: TArray<TAristaUnidad>;
  LArista: TAristaUnidad;
  I: Integer;
begin
  LNodos := AGrafo.Nodos;
  LAristas := AGrafo.Aristas;
  LSalida := TStringBuilder.Create;
  try
    LSalida.AppendLine('digraph dependencias {')
      .AppendLine('  rankdir=LR;')
      .AppendLine('  node [shape=box, fontname="Segoe UI"];');
    for I := 0 to Integer(High(LNodos)) do
      LSalida.AppendLine('  ' + EntreComillasDot(LNodos[I]) + ';');
    for LArista in LAristas do
    begin
      LSalida.Append('  ' + EntreComillasDot(LArista.Desde) + ' -> ' + EntreComillasDot(LArista.Hacia));
      // Las dependencias en la implementation se dibujan discontinuas: son las menos fuertes.
      if LArista.Seccion = 'implementation' then
        LSalida.Append(' [style=dashed]');
      LSalida.AppendLine(';');
    end;
    LSalida.AppendLine('}');
    Result := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

end.

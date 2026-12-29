// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.CoberturaDeCambio;

interface

uses
  MiGuguel.Busqueda.DiffSemantico;

type
  TNivelCobertura = (ncNombrada, ncSoloUnidad, ncNinguna);

  /// <summary>Una rutina tocada y cuánto la cubren las pruebas, por nombre.</summary>
  TCoberturaRutina = record
    Archivo: string;
    Unidad: string;
    Rutina: string;
    Linea: Integer;
    /// <summary>Qué le pasó: nueva, cuerpo cambiado, firma cambiada...</summary>
    Cambio: string;
    Nivel: TNivelCobertura;
    /// <summary>Hasta tres archivos de pruebas que la nombran (o que nombran la unidad, si no la nombran a ella).</summary>
    Pruebas: string;
  end;

  /// <summary>
  /// De las rutinas tocadas en un diff, cuáles no nombra ninguna prueba. Cruza por nombre sobre los .pas de la carpeta de
  /// pruebas, como pruebas_de: una rutina cuenta como cubierta si una misma prueba menciona su unidad y el nombre de la
  /// rutina (pedir las dos cosas evita que un nombre genérico, como Nombre o Fecha, la dé por cubierta). Es una aproximación:
  /// una prueba que ejercita la rutina sin nombrarla, o un comentario que la nombra, la desvirtúan.
  /// </summary>
  TCoberturaDeCambio = class sealed
  public
    class function Evaluar(const ACarpetaPruebas: string; const AArchivos: TArray<TDiffArchivo>;
      out AError: string): TArray<TCoberturaRutina>; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.PruebasDe;

type
  TTextoDePrueba = record
    Nombre: string;
    Texto: string;
    /// <summary>El texto en minúsculas, calculado una vez: se busca muchas veces.</summary>
    TextoBajo: string;
  end;

function LeerTexto(const ARuta: string): string;
var
  LBytes: TBytes;
begin
  LBytes := TFile.ReadAllBytes(ARuta);
  try
    Result := TEncoding.UTF8.GetString(LBytes);
  except
    on EEncodingError do
      Result := TEncoding.ANSI.GetString(LBytes);
  end;
end;

/// <summary>
/// True si ANombre aparece en el texto como palabra completa. A diferencia de TPruebasDe.Menciona, acepta un punto delante: una
/// llamada calificada (TFoo.Bar) nombra la rutina Bar. Los dos argumentos van ya en minúsculas.
/// </summary>
function MencionaRutina(const ATextoBajo, ANombreBajo: string): Boolean;
var
  P, LLargo: Integer;
  LAntes, LDespues: Boolean;
begin
  Result := False;
  LLargo := Length(ANombreBajo);
  if LLargo = 0 then
    Exit;
  P := PosEx(ANombreBajo, ATextoBajo, 1);
  while P > 0 do
  begin
    LAntes := (P = 1) or not CharInSet(ATextoBajo[P - 1], ['a'..'z', '0'..'9', '_']);
    LDespues := (P + LLargo > Length(ATextoBajo)) or not CharInSet(ATextoBajo[P + LLargo], ['a'..'z', '0'..'9', '_']);
    if LAntes and LDespues then
      Exit(True);
    P := PosEx(ANombreBajo, ATextoBajo, P + 1);
  end;
end;

/// <summary>El nombre sin la clase: TFoo.Bar da Bar.</summary>
function NombreSimple(const ANombre: string): string;
var
  P: Integer;
begin
  P := LastDelimiter('.', ANombre);
  if P > 0 then
    Result := Copy(ANombre, P + 1, MaxInt)
  else
    Result := ANombre;
end;

function EsDePruebas(const ARuta: string): Boolean;
var
  LBajo: string;
begin
  LBajo := LowerCase(ARuta).Replace('/', '\');
  Result := StartsText('tests\', LBajo) or (Pos('\tests\', LBajo) > 0);
end;

class function TCoberturaDeCambio.Evaluar(const ACarpetaPruebas: string; const AArchivos: TArray<TDiffArchivo>;
  out AError: string): TArray<TCoberturaRutina>;
var
  LPruebas: TList<TTextoDePrueba>;
  LResultado: TList<TCoberturaRutina>;
  LPrueba: TTextoDePrueba;
  LRuta, LUnidad, LSimple, LNombradas, LDeUnidad: string;
  LArchivo: TDiffArchivo;
  LCambio: TCambioRutina;
  LFila: TCoberturaRutina;
  LMencionaUnidad, LMencionaRutina: Boolean;
  LNombradasN, LDeUnidadN: Integer;
begin
  AError := '';
  Result := nil;
  if not TDirectory.Exists(ACarpetaPruebas) then
  begin
    AError := TrF('No hay carpeta de pruebas en «%s».', [ACarpetaPruebas]);
    Exit;
  end;
  LPruebas := TList<TTextoDePrueba>.Create;
  LResultado := TList<TCoberturaRutina>.Create;
  try
    for LRuta in TDirectory.GetFiles(ACarpetaPruebas, '*.pas', TSearchOption.soAllDirectories) do
    begin
      LPrueba.Nombre := ExtractFileName(LRuta);
      LPrueba.Texto := LeerTexto(LRuta);
      LPrueba.TextoBajo := LowerCase(LPrueba.Texto);
      LPruebas.Add(LPrueba);
    end;
    for LArchivo in AArchivos do
    begin
      // Un archivo borrado no tiene rutinas que cubrir, y los cambios en las propias pruebas no piden pruebas.
      if (LArchivo.Estado = 'borrado') or EsDePruebas(LArchivo.Ruta) then
        Continue;
      // Con «/» o con «\»: git da una y Windows la otra, y ExtractFileName solo separa por la segunda.
      LUnidad := ChangeFileExt(ExtractFileName(LArchivo.Ruta.Replace('/', '\')), '');
      for LCambio in LArchivo.Cambios do
      begin
        if LCambio.Tipo = tcrQuitada then
          Continue;
        LSimple := NombreSimple(LCambio.Nombre);
        LNombradas := '';
        LDeUnidad := '';
        LNombradasN := 0;
        LDeUnidadN := 0;
        for LPrueba in LPruebas do
        begin
          LMencionaUnidad := TPruebasDe.Menciona(LPrueba.Texto, LUnidad);
          if not LMencionaUnidad then
            Continue;
          LMencionaRutina := MencionaRutina(LPrueba.TextoBajo, LowerCase(LSimple));
          if LMencionaRutina then
          begin
            Inc(LNombradasN);
            if LNombradasN <= 3 then
              LNombradas := LNombradas + IfThen(LNombradas <> '', ', ', '') + LPrueba.Nombre;
          end
          else
          begin
            Inc(LDeUnidadN);
            if LDeUnidadN <= 3 then
              LDeUnidad := LDeUnidad + IfThen(LDeUnidad <> '', ', ', '') + LPrueba.Nombre;
          end;
        end;
        LFila := Default(TCoberturaRutina);
        LFila.Archivo := LArchivo.Ruta;
        LFila.Unidad := LUnidad;
        LFila.Rutina := LCambio.Nombre;
        LFila.Linea := LCambio.Linea;
        LFila.Cambio := TDiffSemantico.NombreTipo(LCambio.Tipo);
        if LNombradasN > 0 then
        begin
          LFila.Nivel := ncNombrada;
          LFila.Pruebas := LNombradas;
        end
        else if LDeUnidadN > 0 then
        begin
          LFila.Nivel := ncSoloUnidad;
          LFila.Pruebas := LDeUnidad;
        end
        else
          LFila.Nivel := ncNinguna;
        LResultado.Add(LFila);
      end;
    end;
    Result := LResultado.ToArray;
  finally
    LResultado.Free;
    LPruebas.Free;
  end;
end;

end.
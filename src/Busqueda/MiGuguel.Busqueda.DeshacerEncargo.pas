// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.DeshacerEncargo;

interface

uses
  System.SysUtils,
  MiGuguel.Datos.Encargos,
  MiGuguel.Busqueda.CambiosEncargo;

type
  /// <summary>Qué pasaría con un archivo si se deshiciera el encargo.</summary>
  TEstadoDeshacer = (
    /// <summary>Está como lo dejó el encargo: volvería a como estaba antes.</summary>
    edLimpio,
    /// <summary>Alguien lo cambió después, en otras líneas: se quitaría solo lo del encargo.</summary>
    edMezcla,
    /// <summary>Alguien cambió después las mismas líneas, o lo borró: no se puede decidir solo.</summary>
    edChoque,
    /// <summary>Ya no queda nada de lo que hizo el encargo.</summary>
    edYaEsta,
    /// <summary>El encargo parece haberlo creado, pero el archivo es de antes.</summary>
    edDuda,
    /// <summary>No se guardó su contenido, o ya caducó.</summary>
    edSinGuardar);

  TArchivoDeshacer = record
    Archivo: TArchivoEncargo;
    Estado: TEstadoDeshacer;
    /// <summary>Los encargos que lo cambiaron después, si ya no está como lo dejó este.</summary>
    Posteriores: TArray<Integer>;
  end;

  /// <summary>
  /// Qué se desharía de un encargo, archivo por archivo. Solo mira: compara lo que había antes, lo que dejó el encargo y lo que
  /// hay ahora, y las mezclas se prueban sobre copias temporales. No escribe en el proyecto.
  /// </summary>
  TDeshacerEncargo = class sealed
  public const
    /// <summary>Con más archivos solo se miran estos.</summary>
    MaxArchivos = 500;
    /// <summary>De un archivo más grande no se guarda el contenido.</summary>
    MaxBytes = 4 * 1024 * 1024;
  public
    /// <summary>Los que cambió el encargo. ATotal: cuántos hay, aunque no se miren todos.</summary>
    class function Plan(const AEncargo: TEncargo; out ATotal: Integer): TArray<TArchivoDeshacer>; static;
    /// <summary>
    /// Las líneas que cambiarían en ese archivo al deshacer, de lo que hay ahora a lo que quedaría. En un choque, lo que hizo
    /// el encargo, que es lo que hay que quitar a mano. False si no se sabe.
    /// </summary>
    class function Lineas(const AEncargo: TEncargo; const AArchivo: TArchivoEncargo; out AEstado: TEstadoDeshacer;
      out ACambio: TCambioArchivo): Boolean; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.IOUtils,
  MiGuguel.Nucleo.Git,
  MiGuguel.Datos.FotosEncargo;

function Iguales(const A, B: TBytes): Boolean;
begin
  Result := (Length(A) = Length(B)) and ((Length(A) = 0) or CompareMem(@A[0], @B[0], Length(A)));
end;

/// <summary>Quita de AAhora lo que va de AAntes a ADespues. False si choca con algo.</summary>
function Mezclar(const AAhora, ADespues, AAntes: TBytes; out AResultado: TBytes): Boolean;
var
  LCarpeta: string;
begin
  LCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-mezcla-' + TGUID.NewGuid.ToString.Trim(['{', '}']));
  TDirectory.CreateDirectory(LCarpeta);
  try
    TFile.WriteAllBytes(TPath.Combine(LCarpeta, 'ahora'), AAhora);
    TFile.WriteAllBytes(TPath.Combine(LCarpeta, 'despues'), ADespues);
    TFile.WriteAllBytes(TPath.Combine(LCarpeta, 'antes'), AAntes);
    // El código es el número de choques, o más de 127 si no son texto.
    Result := TGit.EjecutarBytes(LCarpeta, ['merge-file', '-p', '-q', 'ahora', 'despues', 'antes'], AResultado) = 0;
  finally
    TDirectory.Delete(LCarpeta, True);
  end;
end;

/// <summary>Cómo está el archivo y, si se sabe, lo que hay ahora y lo que quedaría.</summary>
function Mirar(const AEncargo: TEncargo; const AArchivo: TArchivoEncargo; out AAhora, AResultado: TBytes): TEstadoDeshacer;
var
  LAntes, LDespues: TBytes;
  LHuella, LCreado: string;
begin
  AAhora := nil;
  AResultado := nil;
  Result := edSinGuardar;
  if (AArchivo.Antes = '') or (AArchivo.Despues = '') or not TCambiosEncargo.EstaEnSuTrabajo(AArchivo) or
    not TFotosEncargo.Leer(AArchivo.Antes, LAntes) or not TFotosEncargo.Leer(AArchivo.Despues, LDespues) then
    Exit;
  LHuella := TFotosEncargo.Borrado;
  if TFile.Exists(AArchivo.Ruta) then
  begin
    try
      if TFile.GetSize(AArchivo.Ruta) > TDeshacerEncargo.MaxBytes then
        Exit(edChoque);
      AAhora := TFile.ReadAllBytes(AArchivo.Ruta);
    except
      // Lo tiene abierto otro programa.
      on E: Exception do
        Exit;
    end;
    LHuella := TFotosEncargo.Huella(AAhora);
  end;
  AResultado := LAntes;
  if LHuella = AArchivo.Antes then
    Exit(edYaEsta);
  if LHuella = AArchivo.Despues then
  begin
    Result := edLimpio;
    if AArchivo.Antes = TFotosEncargo.Borrado then
    begin
      // Pudo estar ya, pero ignorado por git, o llamarse de otra forma: borrarlo perdería algo.
      LCreado := FormatDateTime('yyyy-mm-dd hh:nn:ss', TFile.GetCreationTime(AArchivo.Ruta));
      if LCreado < AEncargo.Inicio then
        Result := edDuda;
    end;
    Exit;
  end;
  if (LHuella = TFotosEncargo.Borrado) or (AArchivo.Antes = TFotosEncargo.Borrado) or (AArchivo.Despues = TFotosEncargo.Borrado) then
    Exit(edChoque);
  LAntes := TFotosEncargo.ConFinesDe(LAntes, AAhora);
  LDespues := TFotosEncargo.ConFinesDe(LDespues, AAhora);
  AResultado := LAntes;
  if Iguales(AAhora, LDespues) then
    Exit(edLimpio);
  if Iguales(AAhora, LAntes) then
    Exit(edYaEsta);
  if not Mezclar(AAhora, LDespues, LAntes, AResultado) then
    Exit(edChoque);
  Result := edMezcla;
  if Iguales(AAhora, AResultado) then
    Result := edYaEsta;
end;

class function TDeshacerEncargo.Plan(const AEncargo: TEncargo; out ATotal: Integer): TArray<TArchivoDeshacer>;
var
  LLista: TList<TArchivoDeshacer>;
  LArchivo: TArchivoEncargo;
  LUno: TArchivoDeshacer;
  LToque: TToqueArchivo;
  LAhora, LResultado: TBytes;
begin
  ATotal := 0;
  LLista := TList<TArchivoDeshacer>.Create;
  try
    for LArchivo in TEncargos.Archivos(AEncargo.Id) do
    begin
      if LArchivo.Cambio = 'confirmado' then
        Continue;
      Inc(ATotal);
      if LLista.Count >= MaxArchivos then
        Continue;
      LUno.Archivo := LArchivo;
      LUno.Posteriores := nil;
      LUno.Estado := Mirar(AEncargo, LArchivo, LAhora, LResultado);
      if LUno.Estado in [edMezcla, edChoque] then
        for LToque in TEncargos.DeArchivo(LArchivo.Ruta, 10) do
          if (LToque.Encargo.Id > AEncargo.Id) and (LToque.Cambio <> 'confirmado') then
            LUno.Posteriores := LUno.Posteriores + [LToque.Encargo.Id];
      LLista.Add(LUno);
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TDeshacerEncargo.Lineas(const AEncargo: TEncargo; const AArchivo: TArchivoEncargo; out AEstado: TEstadoDeshacer;
  out ACambio: TCambioArchivo): Boolean;
var
  LAhora, LResultado: TBytes;
begin
  ACambio := Default(TCambioArchivo);
  AEstado := Mirar(AEncargo, AArchivo, LAhora, LResultado);
  Result := AEstado <> edSinGuardar;
  if AEstado = edChoque then
    ACambio := TCambiosEncargo.DeArchivo(AEncargo, AArchivo)
  else if Result then
    ACambio := TCambiosEncargo.Entre(LAhora, LResultado);
end;

end.

// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.ProyectosDelphi;

// Los proyectos de Delphi (.dproj, .groupproj) de un trabajo, para los plugins que analizan un proyecto (Atlas, pastree): dónde
// buscarlos y cómo elegir uno a partir de lo que pide el cliente sin aceptar nunca una ruta suya. Solo lee el disco.

interface

type
  TProyectosDelphi = class sealed
  public const
    /// <summary>Niveles de subcarpetas por debajo de la raíz en los que Buscar mira.</summary>
    MaxNiveles = 3;
    /// <summary>Proyectos que Buscar devuelve como mucho.</summary>
    MaxProyectos = 200;
    /// <summary>Carpetas que nunca tienen proyectos propios del trabajo: historia del IDE, compilados, control de versiones y terceros.</summary>
    CarpetasSinProyectos: array[0..9] of string = ('__history', '__recovery', '.git', '.svn', 'dcu', 'vendor', 'terceros',
      '_archivados', 'node_modules', 'win64');
  public
    /// <summary>
    /// Los archivos de ACarpeta y de sus subcarpetas hasta MaxNiveles niveles que cumplen alguno de APatrones («*.dproj»), como
    /// rutas relativas a ACarpeta («App.dproj», «cliente\Cliente.dproj»): nivel a nivel desde la raíz y, dentro de cada carpeta,
    /// en el orden de APatrones y por nombre. Salta CarpetasSinProyectos, las que empiezan por punto y las de AExclusiones (las
    /// del trabajo); una carpeta que no se puede leer no corta la búsqueda. Como mucho MaxProyectos. Vacío si no existe.
    /// </summary>
    class function Buscar(const ACarpeta: string; const AExclusiones: TArray<string>;
      const APatrones: array of string): TArray<string>; static;
    /// <summary>
    /// El proyecto que se usa, siempre uno de AProyectos (nunca el texto del cliente): con APedido vacío, el primero; si no, el
    /// que tiene esa ruta relativa (con \ o /) o, si no lo hay, el único con ese nombre de archivo. False si no hay ninguno o
    /// si el nombre lo comparten varios (entonces hay que dar la ruta relativa).
    /// </summary>
    class function Elegir(const AProyectos: TArray<string>; const APedido: string; out AElegido: string): Boolean; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.IOUtils,
  System.StrUtils,
  System.SysUtils;

class function TProyectosDelphi.Buscar(const ACarpeta: string; const AExclusiones: TArray<string>;
  const APatrones: array of string): TArray<string>;
var
  LLista, LNivel, LSiguiente: TList<string>;
  LRaiz, LCarpeta, LSub, LArchivo, LNombre, LExcluida, LPatron: string;
  LArchivos, LSubcarpetas: TArray<string>;
  LProfundidad: Integer;
  LSaltar: Boolean;
begin
  LLista := TList<string>.Create;
  LNivel := TList<string>.Create;
  LSiguiente := TList<string>.Create;
  try
    if TDirectory.Exists(ACarpeta) then
    begin
      LRaiz := IncludeTrailingPathDelimiter(ExpandFileName(ACarpeta));
      LNivel.Add(LRaiz);
      for LProfundidad := 0 to MaxNiveles do
      begin
        LSiguiente.Clear;
        for LCarpeta in LNivel do
        begin
          try
            for LPatron in APatrones do
            begin
              LArchivos := TDirectory.GetFiles(LCarpeta, LPatron, TSearchOption.soTopDirectoryOnly);
              TArray.Sort<string>(LArchivos);
              for LArchivo in LArchivos do
                if LLista.Count < MaxProyectos then
                  LLista.Add(Copy(LArchivo, Length(LRaiz) + 1, MaxInt));
            end;
            if LProfundidad < MaxNiveles then
              LSubcarpetas := TDirectory.GetDirectories(LCarpeta)
            else
              LSubcarpetas := nil;
          except
            // Una carpeta sin permiso de lectura (o que desaparece mientras se mira) no corta la búsqueda.
            on EInOutError do
              Continue;
            on EOSError do
              Continue;
          end;
          for LSub in LSubcarpetas do
          begin
            LNombre := ExtractFileName(ExcludeTrailingPathDelimiter(LSub));
            LSaltar := StartsStr('.', LNombre) or MatchText(LNombre, CarpetasSinProyectos);
            for LExcluida in AExclusiones do
              if SameText(Trim(LExcluida), LNombre) then
                LSaltar := True;
            if not LSaltar then
              LSiguiente.Add(IncludeTrailingPathDelimiter(LSub));
          end;
        end;
        LSiguiente.Sort;
        LNivel.Clear;
        LNivel.AddRange(LSiguiente);
        if (LNivel.Count = 0) or (LLista.Count >= MaxProyectos) then
          Break;
      end;
    end;
    Result := LLista.ToArray;
  finally
    LSiguiente.Free;
    LNivel.Free;
    LLista.Free;
  end;
end;

class function TProyectosDelphi.Elegir(const AProyectos: TArray<string>; const APedido: string; out AElegido: string): Boolean;
var
  LProyecto, LPedido: string;
  LPorNombre: Integer;
begin
  AElegido := '';
  if Length(AProyectos) = 0 then
    Exit(False);
  LPedido := Trim(StringReplace(APedido, '/', '\', [rfReplaceAll]));
  if LPedido = '' then
  begin
    AElegido := AProyectos[0];
    Exit(True);
  end;
  for LProyecto in AProyectos do
    if SameText(LProyecto, LPedido) then
    begin
      AElegido := LProyecto;
      Exit(True);
    end;
  // Solo el nombre: vale si no hay otro proyecto con el mismo nombre en otra carpeta.
  LPorNombre := 0;
  for LProyecto in AProyectos do
    if SameText(ExtractFileName(LProyecto), LPedido) then
    begin
      Inc(LPorNombre);
      AElegido := LProyecto;
    end;
  Result := LPorNombre = 1;
  if not Result then
    AElegido := '';
end;

end.

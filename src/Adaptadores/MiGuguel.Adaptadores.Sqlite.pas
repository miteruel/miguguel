// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Adaptadores.Sqlite;

interface

uses
  MiGuguel.Adaptadores.Interfaz;

type
  /// <summary>
  /// Bases SQLite de terceros (.db): cada tabla es una cabecera y cada fila una línea «col=valor». Se abren en solo
  /// lectura. El índice de MiGuguel (la base activa, miguguel.db y las bases de datos\) nunca se indexa.
  /// </summary>
  TAdaptadorSqlite = class(TInterfacedObject, IAdaptadorFormato)
  public
    const
      MaximoFilas = 20000;
  public
    function Extensiones: TArray<string>;
    function Extraer(const ARuta: string): TArray<TFragmentoExtraido>;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.StrUtils,
  System.SysUtils,
  Data.DB,
  FireDAC.Comp.Client,
  FireDAC.Stan.Intf,
  FireDAC.Stan.Option,
  MiGuguel.Nucleo.RutasPropias;

function EsIndiceDeMiGuguel(const ARuta: string): Boolean;
begin
  Result := TRutasPropias.EsPropia(ARuta);
end;

function TAdaptadorSqlite.Extensiones: TArray<string>;
begin
  Result := ['db'];
end;

function TAdaptadorSqlite.Extraer(const ARuta: string): TArray<TFragmentoExtraido>;
var
  LConexion: TFDConnection;
  LConsulta: TFDQuery;
  LTablas: TList<string>;
  LColumnas: TList<string>;
  LFragmentos: TList<TFragmentoExtraido>;
  LFragmento: TFragmentoExtraido;
  LTabla, LColumna, LTexto: string;
  LFilas, I: Integer;
  LRegla: TFDMapRule;
begin
  if EsIndiceDeMiGuguel(ARuta) then
    raise EAdaptadorError.Create(Tr('Es el índice de MiGuguel: no se indexa.'));

  LFilas := 0;
  LTablas := TList<string>.Create;
  LColumnas := TList<string>.Create;
  LFragmentos := TList<TFragmentoExtraido>.Create;
  LConexion := TFDConnection.Create(nil);
  try
    LConexion.DriverName := 'SQLite';
    LConexion.LoginPrompt := False;
    // FireDAC lee una columna INTEGER de SQLite en 32 bits: 3000000000 llegaría al índice como -1294967296.
    // Igual que en TFabricaConexiones.AbrirConexion, todos los enteros se leen en 64 bits.
    LConexion.FormatOptions.OwnMapRules := True;
    LRegla := LConexion.FormatOptions.MapRules.Add;
    LRegla.SourceDataType := dtInt32;
    LRegla.TargetDataType := dtInt64;
    LConexion.Params.Database := ARuta;
    LConexion.Params.Values['OpenMode'] := 'ReadOnly';
    LConexion.Connected := True;

    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := LConexion;
      LConsulta.Open('SELECT name FROM sqlite_master WHERE type = ''table'' AND name NOT LIKE ''sqlite_%'' ORDER BY name');
      while not LConsulta.Eof do
      begin
        LTablas.Add(LConsulta.Fields[0].AsString);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      LConsulta.Free;
    end;

    for LTabla in LTablas do
    begin
      LColumnas.Clear;
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := LConexion;
        LConsulta.Open('SELECT name FROM pragma_table_info(?)', [LTabla]);
        while not LConsulta.Eof do
        begin
          LColumnas.Add(LConsulta.Fields[0].AsString);
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;

      LTexto := '';
      for LColumna in LColumnas do
        LTexto := LTexto + IfThen(LTexto = '', '', ', ') + LColumna;
      LFragmento.Ubicacion := 'tabla ' + LTabla;
      LFragmento.Texto := 'columnas: ' + LTexto;
      LFragmentos.Add(LFragmento);

      if LFilas >= MaximoFilas then
        Continue;
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := LConexion;
        LConsulta.Open('SELECT * FROM "' + LTabla + '"');
        I := 0;
        while not LConsulta.Eof do
        begin
          Inc(I);
          Inc(LFilas);
          if LFilas > MaximoFilas then
            Break;
          LTexto := '';
          for LColumna in LColumnas do
          begin
            // La columna se toma por posición del resultado, así que los nombres no llegan al SQL.
            LTexto := LTexto + IfThen(LTexto = '', '', ' | ');
            if LConsulta.FindField(LColumna) <> nil then
            begin
              if LConsulta.FieldByName(LColumna).DataType = ftBlob then
                LTexto := LTexto + LColumna + '=(binario)'
              else
                LTexto := LTexto + LColumna + '=' + LConsulta.FieldByName(LColumna).AsString;
            end;
          end;
          LFragmento.Ubicacion := 'tabla ' + LTabla + ' fila ' + IntToStr(I);
          LFragmento.Texto := LTexto;
          LFragmentos.Add(LFragmento);
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;
    end;

    LConexion.Connected := False;
    Result := LFragmentos.ToArray;
  finally
    LConexion.Free;
    LFragmentos.Free;
    LColumnas.Free;
    LTablas.Free;
  end;
end;

end.

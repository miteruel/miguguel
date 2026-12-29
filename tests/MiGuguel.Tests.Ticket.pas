// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Ticket;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsSecuencia = class
  public
    [Test] procedure MermaidTieneCabeceraYUnaFlechaPorLlamada;
    [Test] procedure MermaidSinLlamadasDeclaraLaRaiz;
    [Test] procedure MermaidEscapaLasComillas;
  end;

  [TestFixture]
  TTestsCapsula = class
  public
    [Test] procedure LaIntencionVaPrimeroYLasParejasLoSuben;
    [Test] procedure ElLimiteRecortaLaLista;
    [Test] procedure SinResultadosNoHayArchivos;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Busqueda.Capsula,
  MiGuguel.Busqueda.CoCambios,
  MiGuguel.Busqueda.Intencion,
  MiGuguel.Busqueda.Secuencia;

function Arista(const ADesde, AHacia: string): TArista;
begin
  Result.Desde := ADesde;
  Result.Hacia := AHacia;
end;

function Resultado(const ARuta, ACriterios: string): TResultadoIntencion;
begin
  Result.ArchivoId := 0;
  Result.Ruta := ARuta;
  Result.Criterios := ACriterios;
  Result.Simbolo := '';
end;

procedure TTestsSecuencia.MermaidTieneCabeceraYUnaFlechaPorLlamada;
var
  LTexto: string;
begin
  LTexto := TSecuencia.Mermaid('TFactura.Calcular', [Arista('TFactura.Calcular', 'TImpuesto.Tasa'),
    Arista('TImpuesto.Tasa', 'TRedondeo.Aplicar')]);
  Assert.IsTrue(LTexto.StartsWith('flowchart TD'), 'empieza por la cabecera de Mermaid');
  Assert.AreEqual(2, Integer(Length(LTexto.Split(['-->'])) - 1), 'una flecha por llamada');
  Assert.IsTrue(Pos('["TRedondeo.Aplicar"]', LTexto) > 0, 'cada nodo declara su texto');
end;

procedure TTestsSecuencia.MermaidSinLlamadasDeclaraLaRaiz;
var
  LTexto: string;
begin
  LTexto := TSecuencia.Mermaid('Sumar', nil);
  Assert.IsTrue(Pos('n1["Sumar"]', LTexto) > 0);
  Assert.AreEqual(0, Integer(Length(LTexto.Split(['-->'])) - 1));
end;

procedure TTestsSecuencia.MermaidEscapaLasComillas;
var
  LTexto: string;
begin
  LTexto := TSecuencia.Mermaid('a"b', nil);
  Assert.IsTrue(Pos('["a''b"]', LTexto) > 0, 'las comillas dentro del texto se cambian por apóstrofos');
end;

procedure TTestsCapsula.LaIntencionVaPrimeroYLasParejasLoSuben;
var
  LIntencion: TArray<TResultadoIntencion>;
  LPares: TArray<TParCambio>;
  LPar: TParCambio;
  LArchivos: TArray<TArchivoCapsula>;
  LArchivo: TArchivoCapsula;
  LEncontrado: Boolean;
begin
  SetLength(LIntencion, 3);
  LIntencion[0] := Resultado('C:\p\a.pas', 'léxico #1');
  LIntencion[1] := Resultado('C:\p\b.pas', 'léxico #2');
  LIntencion[2] := Resultado('C:\p\c.pas', 'semántico #1');
  SetLength(LPares, 1);
  LPar.Ruta1 := 'C:\p\b.pas';
  LPar.Ruta2 := 'C:\p\d.pas';
  LPar.Veces := 3;
  LPar.Ultima := '2026-10-21 10:00:00';
  LPares[0] := LPar;

  LArchivos := TCapsula.Combinar(LIntencion, LPares, 10);
  Assert.AreEqual('C:\p\a.pas', LArchivos[0].Ruta, 'el primero de la intención gana');
  LEncontrado := False;
  for LArchivo in LArchivos do
    if SameText(LArchivo.Ruta, 'C:\p\d.pas') then
    begin
      LEncontrado := True;
      Assert.AreEqual(3, LArchivo.Puntuacion, 'sube por los cambios juntos con b');
      Assert.IsTrue(Pos('cambia junto con', LArchivo.Motivos) > 0);
    end;
  Assert.IsTrue(LEncontrado, 'd.pas entra por cambiar junto con b.pas');
  Assert.AreEqual(4, Integer(Length(LArchivos)));
end;

procedure TTestsCapsula.ElLimiteRecortaLaLista;
var
  LIntencion: TArray<TResultadoIntencion>;
  LArchivos: TArray<TArchivoCapsula>;
begin
  SetLength(LIntencion, 4);
  LIntencion[0] := Resultado('C:\p\a.pas', 'léxico #1');
  LIntencion[1] := Resultado('C:\p\b.pas', 'léxico #2');
  LIntencion[2] := Resultado('C:\p\c.pas', 'léxico #3');
  LIntencion[3] := Resultado('C:\p\d.pas', 'léxico #4');
  LArchivos := TCapsula.Combinar(LIntencion, nil, 2);
  Assert.AreEqual(2, Integer(Length(LArchivos)));
end;

procedure TTestsCapsula.SinResultadosNoHayArchivos;
begin
  Assert.AreEqual(0, Integer(Length(TCapsula.Combinar(nil, nil, 10))));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsSecuencia);
  TDUnitX.RegisterTestFixture(TTestsCapsula);

end.

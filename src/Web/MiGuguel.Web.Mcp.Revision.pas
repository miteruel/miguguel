// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Mcp.Revision;

interface

uses
  System.JSON;

procedure RegistrarHerramientasRevision(ALista: TJSONArray);
function DespacharRevision(const ANombre: string; AArgumentos: TJSONObject): TJSONObject;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.Generics.Collections,
  System.IOUtils,
  System.Math,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Registro,
  MiGuguel.Busqueda.Afirmaciones,
  MiGuguel.Busqueda.DondeVaEsto,
  MiGuguel.Busqueda.DiffSemantico,
  MiGuguel.Busqueda.CoberturaDeCambio,
  MiGuguel.Busqueda.BancoBusqueda,
  MiGuguel.Busqueda.DecisionesAbiertas,
  MiGuguel.Busqueda.PlanDeCambio,
  MiGuguel.Busqueda.ContextoSesion,
  MiGuguel.Busqueda.FalsosPositivos,
  MiGuguel.Busqueda.Lectura,
  MiGuguel.Datos.Buzon,
  MiGuguel.Datos.Coordinacion,
  MiGuguel.Busqueda.Asistencia,
  MiGuguel.Busqueda.Vision,
  MiGuguel.Busqueda.Conocimiento,
  MiGuguel.Busqueda.CoCambios,
  MiGuguel.Busqueda.Capsula,
  MiGuguel.Nucleo.EnlaceRevision,
  MiGuguel.Busqueda.Carnet,
  MiGuguel.Busqueda.Cuaderno,
  MiGuguel.Busqueda.Recorrido,
  MiGuguel.Busqueda.Revision,
  MiGuguel.Busqueda.Secuencia,
  MiGuguel.Busqueda.Dependencias,
  MiGuguel.Busqueda.Glosario,
  MiGuguel.Busqueda.Impacto,
  MiGuguel.Busqueda.Informe,
  MiGuguel.Busqueda.Mapa,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Decisiones,
  MiGuguel.Datos.Instantaneas,
  MiGuguel.Datos.Notas,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Nucleo.Configuracion,
  MiGuguel.Nucleo.EstadoDeCambios,
  MiGuguel.Semantica.Buscador,
  MiGuguel.Semantica.Ollama,
  MiGuguel.Web.Mcp.Comun;

/// <summary>Id del trabajo del argumento root si lo hay (0 = todos). Si el nombre no existe, un error de herramienta.</summary>
function TrabajoOpcional(AArgumentos: TJSONObject; out AId: Integer): TJSONObject;
var
  LNombre: string;
  LTrabajo: TTrabajo;
begin
  Result := nil;
  AId := 0;
  LNombre := Trim(ArgumentoTexto(AArgumentos, 'root'));
  if LNombre = '' then
    Exit;
  if TrabajoPorNombre(LNombre, LTrabajo) then
    AId := LTrabajo.Id
  else
    Result := ResultadoTexto(TrF('No hay ningún trabajo llamado «%s».', [LNombre]), True);
end;


function HerramientaReglas(AArgumentos: TJSONObject): TJSONObject;
var
  LId: Integer;
begin
  Result := TrabajoOpcional(AArgumentos, LId);
  if Result = nil then
    Result := ResultadoTexto(TVision.Reglas(LId, TVision.MaximoReglasMcp), False);
end;


function HerramientaCapas(AArgumentos: TJSONObject): TJSONObject;
var
  LId: Integer;
begin
  Result := TrabajoOpcional(AArgumentos, LId);
  if Result = nil then
    Result := ResultadoTexto(TVision.Capas(LId), False);
end;


function HerramientaProyectoResumen(AArgumentos: TJSONObject): TJSONObject;
var
  LRuta, LTexto: string;
  LEncontrado: Boolean;
begin
  LRuta := ArgumentoTexto(AArgumentos, 'path');
  if LRuta = '' then
    Exit(ResultadoTexto(Tr('Falta el argumento «path».'), True));
  LTexto := TVision.ProyectoResumen(LRuta, LEncontrado);
  Result := ResultadoTexto(LTexto, not LEncontrado);
end;


function HerramientaRiesgoCambio(AArgumentos: TJSONObject): TJSONObject;
var
  LNombre, LTexto, LMotivo: string;
  LDatos: TDatosRiesgo;
  LEstructura: TJSONObject;
  LMotivos: TJSONArray;
begin
  Result := Obligatorio(AArgumentos, 'name', LNombre);
  if Result <> nil then
    Exit;
  LTexto := TAsistencia.RiesgoCambio(LNombre, LDatos);
  LEstructura := TJSONObject.Create;
  LEstructura.AddPair('nombre', LNombre);
  LEstructura.AddPair('conocido', TJSONBool.Create(LDatos.Conocido));
  LEstructura.AddPair('riesgo', LDatos.Nivel);
  LMotivos := TJSONArray.Create;
  for LMotivo in LDatos.Motivos do
    LMotivos.Add(LMotivo);
  LEstructura.AddPair('motivos', LMotivos);
  LEstructura.AddPair('usos_codigo', TJSONNumber.Create(LDatos.UsosCodigo));
  LEstructura.AddPair('usos_tests', TJSONNumber.Create(LDatos.UsosTests));
  LEstructura.AddPair('definiciones', TJSONNumber.Create(LDatos.Definiciones));
  Result := ConEstructura(ResultadoTexto(LTexto, False), LEstructura);
end;


function HerramientaCambiosPendientes(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
begin
  // Un trabajo que no existe es un error de la herramienta, no una respuesta normal.
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result = nil then
    Result := ResultadoTexto(TAsistencia.CambiosPendientes(LTrabajo.Nombre), False);
end;


function HerramientaPuertaDeCommit(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LPasa: Boolean;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  Result := ResultadoTexto(TAsistencia.PuertaDeCommit(LTrabajo.Nombre, LPasa), False);
end;


function HerramientaResumenSemanal(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result = nil then
    Result := ResultadoTexto(Tr('Resumen de la última semana') + sLineBreak + TCuaderno.Construir(LTrabajo.Id,
      LTrabajo.Nombre, LTrabajo.RutaRaiz, FormatDateTime('yyyy-mm-dd hh:nn:ss', Now - 7)), False);
end;


function HerramientaEnlaceRevision(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LBase: string;
  LHoras: Integer;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  // ArgumentoEntero recorta a MaximoResultadosMcp (20): el enlace duraba menos de lo que dice la herramienta.
  LHoras := ArgumentoEnteroEntre(AArgumentos, 'hours', 24, 1, TEnlaceRevision.HorasMaximas);
  // Con GuguPuerto activo, el revisor de otro equipo llega por la red: hay que cambiar el nombre del equipo por su IP.
  if TAplicacion.Configuracion.GuguPuerto > 0 then
    LBase := 'http://IP_DE_ESTE_EQUIPO:' + IntToStr(TAplicacion.Configuracion.GuguPuerto)
  else
    LBase := 'http://127.0.0.1:' + IntToStr(TAplicacion.Configuracion.Puerto);
  Result := ResultadoTexto(TrF('Enlace de solo lectura, caduca en %d horas:', [LHoras]) + sLineBreak +
    TEnlaceRevision.Url(TEnlaceRevision.Secreto, LTrabajo.Id, LHoras, LBase, LTrabajo.FechaFin) + sLineBreak +
    Tr('Si el revisor está en otro equipo, sustituye IP_DE_ESTE_EQUIPO por la IP de este ' +
      'ordenador en la red local.'), False);
end;


function HerramientaRecorrido(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LPaso: TPasoRecorrido;
  LNumero: Integer;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  LNumero := ArgumentoEntero(AArgumentos, 'step', 1);
  if (LNumero < 1) or (LNumero > TRecorrido.TotalPasos) then
    Exit(ResultadoTexto(TrF('El recorrido tiene %d pasos (step de 1 a %d).', [TRecorrido.TotalPasos,
      TRecorrido.TotalPasos]), True));
  LPaso := TRecorrido.Paso(LTrabajo.Id, LTrabajo.Nombre, LTrabajo.RutaRaiz, LNumero);
  Result := ResultadoTexto(TrF('## Paso %d de %d: %s', [LNumero, TRecorrido.TotalPasos, LPaso.Titulo]) + sLineBreak +
    LPaso.Texto + sLineBreak + sLineBreak + TrF('**Pregunta:** %s', [LPaso.Pregunta]) +
    IfThen(LNumero < TRecorrido.TotalPasos, sLineBreak + sLineBreak + TrF('Siguiente: recorrido con step=%d.',
    [LNumero + 1]), ''), False);
end;


function HerramientaCuaderno(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  Result := ResultadoTexto(TCuaderno.Construir(LTrabajo.Id, LTrabajo.Nombre, LTrabajo.RutaRaiz,
    ArgumentoTexto(AArgumentos, 'since')), False);
end;


function HerramientaCarnet(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  Result := ResultadoTexto(TCarnet.Construir(LTrabajo.Id, LTrabajo.Nombre, LTrabajo.RutaRaiz), False);
end;


function HerramientaDiagramaLlamadas(AArgumentos: TJSONObject): TJSONObject;
var
  LNombreTrabajo, LRutina: string;
  LTrabajo: TTrabajo;
  LAristas: TArray<TArista>;
begin
  Result := Obligatorio(AArgumentos, 'root', LNombreTrabajo);
  if Result <> nil then
    Exit;
  Result := Obligatorio(AArgumentos, 'name', LRutina);
  if Result <> nil then
    Exit;
  if not TrabajoPorNombre(LNombreTrabajo, LTrabajo) then
    Exit(ResultadoTexto(TrF('No hay ningún trabajo llamado «%s».', [LNombreTrabajo]), True));
  LAristas := TSecuencia.Arbol(LTrabajo.Id, LRutina, ArgumentoEntero(AArgumentos, 'depth', 2));
  if Length(LAristas) = 0 then
    Exit(ResultadoTexto(TrF('«%s» no tiene llamadas indexadas en «%s». Revisa el nombre (sin clase) o reindexa ' +
        'el trabajo.', [LRutina, LNombreTrabajo]), False));
  Result := ResultadoTexto('```mermaid' + sLineBreak + TSecuencia.Mermaid(LRutina, LAristas) + '```', False);
end;


function HerramientaCapsulaTicket(AArgumentos: TJSONObject): TJSONObject;
var
  LNombreTrabajo, LTicket: string;
  LTrabajo: TTrabajo;
  LArchivos: TArray<TArchivoCapsula>;
  LArchivo: TArchivoCapsula;
  LTexto: TStringBuilder;
begin
  Result := Obligatorio(AArgumentos, 'root', LNombreTrabajo);
  if Result <> nil then
    Exit;
  Result := Obligatorio(AArgumentos, 'ticket', LTicket);
  if Result <> nil then
    Exit;
  if not TrabajoPorNombre(LNombreTrabajo, LTrabajo) then
    Exit(ResultadoTexto(TrF('No hay ningún trabajo llamado «%s».', [LNombreTrabajo]), True));
  LArchivos := TCapsula.Preparar(LTicket, LNombreTrabajo, LTrabajo.Id, SemanticaDisponible);
  if Length(LArchivos) = 0 then
    Exit(ResultadoTexto(Tr('Ningún archivo encaja con ese texto. Prueba con nombres de rutinas, clases o ' +
        'unidades.'), False));
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(Tr('Archivos probables para la tarea, de más a menos probable:'));
    for LArchivo in LArchivos do
      LTexto.Append('- [').Append(LArchivo.Puntuacion).Append('] ').Append(LArchivo.Ruta).Append(' — ')
        .AppendLine(LArchivo.Motivos);
    LTexto.AppendLine;
    LTexto.AppendLine(Tr('Para pegar en la conversación:'));
    LTexto.AppendLine('```');
    for LArchivo in LArchivos do
      LTexto.AppendLine(LArchivo.Ruta);
    LTexto.AppendLine('```');
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;


function HerramientaRastroRutina(AArgumentos: TJSONObject): TJSONObject;
var
  LNombreTrabajo, LRutina: string;
  LTrabajo: TTrabajo;
  LRastros: TArray<TRastroRutina>;
  LRastro: TRastroRutina;
  LPunto: TPuntoRastro;
  LTexto: TStringBuilder;
  I, LCambios: Integer;
begin
  Result := Obligatorio(AArgumentos, 'root', LNombreTrabajo);
  if Result <> nil then
    Exit;
  Result := Obligatorio(AArgumentos, 'name', LRutina);
  if Result <> nil then
    Exit;
  if not TrabajoPorNombre(LNombreTrabajo, LTrabajo) then
    Exit(ResultadoTexto(TrF('No hay ningún trabajo llamado «%s».', [LNombreTrabajo]), True));
  // Separado por rutina: varias con el mismo nombre (sin clase) en archivos distintos no son una que cambia de firma.
  LRastros := TInstantaneas.RastroPorSitio(LTrabajo.Id, LRutina);
  if Length(LRastros) = 0 then
    Exit(ResultadoTexto(TrF('Sin datos de «%s» en las indexaciones guardadas. Puede que no sea el nombre de una ' +
        'rutina, o que el trabajo no se haya reindexado desde esta versión.', [LRutina]), False));
  LTexto := TStringBuilder.Create;
  try
    if Length(LRastros) > 1 then
      LTexto.AppendLine(TrF('«%s» es el nombre de %d rutinas distintas; el rastro de cada una por separado:', [LRutina,
        Length(LRastros)]));
    for LRastro in LRastros do
    begin
      LTexto.Append('## ').Append(LRastro.Ruta);
      if LRastro.Orden > 1 then
        LTexto.Append(' ').Append(TrF('(la %d.ª con ese nombre en el archivo)', [LRastro.Orden]));
      LTexto.AppendLine;
      LCambios := 0;
      for I := 0 to Integer(Length(LRastro.Puntos)) - 1 do
      begin
        LPunto := LRastro.Puntos[I];
        if I = 0 then
          LTexto.Append('- ').Append(TrF('%s: primera vez, firma: %s', [LPunto.Corrida, LPunto.Firma]))
        else if LPunto.Firma <> LRastro.Puntos[I - 1].Firma then
        begin
          Inc(LCambios);
          LTexto.Append('- ').Append(TrF('%s: cambió de «%s» a «%s»', [LPunto.Corrida, LRastro.Puntos[I - 1].Firma,
            LPunto.Firma]));
        end
        else
          Continue;
        LTexto.Append(' ').AppendLine(TrF('(llamadas desde tests: %d)', [LPunto.UsosTests]));
      end;
      LTexto.AppendLine(TrF('%d indexaciones; cambios de firma: %d.', [Length(LRastro.Puntos), LCambios]));
    end;
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;


function HerramientaPreguntasRevision(AArgumentos: TJSONObject): TJSONObject;
var
  LNombreTrabajo: string;
  LTrabajo: TTrabajo;
  LPreguntas: TArray<string>;
  LPregunta: string;
  LTexto: TStringBuilder;
begin
  Result := Obligatorio(AArgumentos, 'root', LNombreTrabajo);
  if Result <> nil then
    Exit;
  if not TrabajoPorNombre(LNombreTrabajo, LTrabajo) then
    Exit(ResultadoTexto(TrF('No hay ningún trabajo llamado «%s».', [LNombreTrabajo]), True));
  LPreguntas := TPreguntasRevision.DeCambios(LTrabajo.Id, EnsureRange(ArgumentoEntero(AArgumentos, 'limit', 30), 1, 100));
  if Length(LPreguntas) = 0 then
    Exit(ResultadoTexto(Tr('Ninguna rutina cambiada en la última indexación tiene una forma que pida pregunta.'), False));
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(Tr('Antes de dar por bueno el cambio, responde:'));
    for LPregunta in LPreguntas do
      LTexto.Append('- ').AppendLine(LPregunta);
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;


function HerramientaEjemplosUso(AArgumentos: TJSONObject): TJSONObject;
var
  LNombre: string;
  LEjemplos: TArray<TEjemploUso>;
  LEjemplo: TEjemploUso;
  LTexto: TStringBuilder;
begin
  Result := Obligatorio(AArgumentos, 'name', LNombre);
  if Result <> nil then
    Exit;
  LEjemplos := TEjemplosUso.Buscar(LNombre, EnsureRange(ArgumentoEntero(AArgumentos, 'limit', 10), 1, 50));
  if Length(LEjemplos) = 0 then
    Exit(ResultadoTexto(TrF('Ninguna llamada indexada a «%s».', [LNombre]), False));
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(TrF('Llamadas a «%s» (primero las de tests, que muestran cómo se usa):', [LNombre]));
    for LEjemplo in LEjemplos do
      LTexto.Append('- ').Append(LEjemplo.Ruta).Append(':').Append(LEjemplo.Linea)
        .AppendLine(IfThen(LEjemplo.EnTest, ' ' + Tr('(test)'), ''));
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;


/// <summary>La ruta sin el prefijo de la raíz del trabajo, para que el contexto no gaste líneas en rutas largas.</summary>
function RutaRelativa(const ARuta, ARaiz: string): string;
begin
  if (ARaiz <> '') and SameText(Copy(ARuta, 1, Length(ARaiz) + 1), IncludeTrailingPathDelimiter(ARaiz)) then
    Result := Copy(ARuta, Length(ARaiz) + 2, MaxInt)
  else
    Result := ARuta;
end;

function HerramientaVerificarAfirmacion(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LFrase: string;
  LAfirmacion: TAfirmacion;
  LResultado: TResultadoAfirmacion;
  LEvidencia: TEvidencia;
  LTexto: TStringBuilder;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  Result := Obligatorio(AArgumentos, 'afirmacion', LFrase);
  if Result <> nil then
    Exit;
  LAfirmacion := TAfirmaciones.Interpretar(LFrase);
  LResultado := TAfirmaciones.Verificar(LTrabajo.Id, LAfirmacion);
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(TrF('Afirmación: %s', [Trim(LFrase)]));
    LTexto.AppendLine(TrF('Veredicto: %s', [TAfirmaciones.NombreVeredicto(LResultado.Veredicto)]));
    LTexto.AppendLine(LResultado.Explicacion);
    if Length(LResultado.Evidencia) > 0 then
    begin
      LTexto.AppendLine(Tr('Citas:'));
      for LEvidencia in LResultado.Evidencia do
        LTexto.Append('- ').Append(RutaRelativa(LEvidencia.Ruta, LTrabajo.RutaRaiz)).Append(':').Append(LEvidencia.Linea)
          .Append(' · ').AppendLine(LEvidencia.Nota);
    end;
    if LResultado.Limites <> '' then
      LTexto.Append(TrF('Límites: %s', [LResultado.Limites]));
    Result := ResultadoTexto(Trim(LTexto.ToString), False);
  finally
    LTexto.Free;
  end;
end;

function HerramientaDondeVaEsto(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LDescripcion, LOtras: string;
  LPropuesta: TPropuestaSitio;
  LUnidad: TUnidadCandidata;
  LTexto: TStringBuilder;
  I: Integer;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  Result := Obligatorio(AArgumentos, 'descripcion', LDescripcion);
  if Result <> nil then
    Exit;
  LPropuesta := TDondeVaEsto.Proponer(LTrabajo.Id, LDescripcion);
  if Length(LPropuesta.Palabras) = 0 then
    Exit(ResultadoTexto(Tr('La descripción no tiene palabras que distingan nada (solo artículos o palabras ' +
        'genéricas). Descríbelo con los nombres de lo que toca: qué datos, qué proceso, qué pantalla.'), False));
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(TrF('Palabras clave: %s', [string.Join(', ', LPropuesta.Palabras)]));
    if Length(LPropuesta.Capas) = 0 then
      LTexto.Append(TrF('Ninguna unidad del índice de «%s» se parece a lo que describes: es código sin vecinos claros. ' +
        'Amplía la descripción con nombres de lo que toca.', [LTrabajo.Nombre]))
    else
    begin
      LTexto.Append(TrF('Capa más probable: %s (%d puntos)', [LPropuesta.Capas[0].Capa, LPropuesta.Capas[0].Puntos]));
      // Si la segunda capa casi empata, la propuesta de capa no es de fiar.
      if (Length(LPropuesta.Capas) >= 2) and (LPropuesta.Capas[1].Puntos * 10 >= LPropuesta.Capas[0].Puntos * 7) then
        LTexto.Append(' · ').Append(TrF('DUDOSA: %s puntúa casi igual', [LPropuesta.Capas[1].Capa]));
      LOtras := '';
      for I := 1 to Integer(Length(LPropuesta.Capas)) - 1 do
      begin
        if I > 3 then
          Break;
        LOtras := LOtras + IfThen(LOtras <> '', ', ', '') + LPropuesta.Capas[I].Capa + ' (' +
          IntToStr(LPropuesta.Capas[I].Puntos) + ')';
      end;
      if LOtras <> '' then
        LTexto.Append('. ').Append(TrF('Otras: %s', [LOtras]));
      LTexto.AppendLine('.');
      LTexto.AppendLine(Tr('Unidades parecidas, donde encaja o junto a las que ponerlo:'));
      for LUnidad in LPropuesta.Unidades do
        LTexto.Append('- ').AppendLine(TrF('%s · %s · %d puntos (%s)', [LUnidad.Unidad, LUnidad.Capa, LUnidad.Puntos,
          LUnidad.Palabras]));
      LTexto.AppendLine(TrF('Si ninguna encaja del todo, crea una unidad nueva en la capa %s y regístrala en el .dpr y ' +
        'el .dproj.', [LPropuesta.Capas[0].Capa]));
      LTexto.Append(Tr('Es una heurística por palabras (nombres, símbolos, resúmenes y contenido): fíate más de ' +
          'la lista de unidades parecidas que de la capa, y tómalo como punto de partida, no como orden.'));
    end;
    Result := ResultadoTexto(Trim(LTexto.ToString), False);
  finally
    LTexto.Free;
  end;
end;

function HerramientaDiffSemantico(AArgumentos: TJSONObject): TJSONObject;
const
  MaxArchivos = 30;
  MaxCambios = 40;
var
  LTrabajo: TTrabajo;
  LBase, LFiltro, LError: string;
  LArchivos, LElegidos: TArray<TDiffArchivo>;
  LArchivo: TDiffArchivo;
  LCambio: TCambioRutina;
  LTexto: TStringBuilder;
  LCuentas: array[TTipoCambioRutina] of Integer;
  LTipo: TTipoCambioRutina;
  LMostrados, LTotalArchivos, LCambiosArchivo: Integer;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  LBase := Trim(ArgumentoTexto(AArgumentos, 'base'));
  if LBase = '' then
    LBase := 'HEAD';
  if not TDiffSemantico.EsBaseValida(LBase) then
    Exit(ResultadoTexto(Tr('base debe ser una revisión de git sencilla (HEAD, un hash, una rama o una etiqueta).'), True));
  LFiltro := LowerCase(Trim(ArgumentoTexto(AArgumentos, 'ruta')));
  LArchivos := TDiffSemantico.DeGit(LTrabajo.RutaRaiz, LBase, LError);
  if LError <> '' then
    Exit(ResultadoTexto(TrF('No se pudo comparar con «%s»: %s', [LBase, LError]), True));

  for LTipo := Low(TTipoCambioRutina) to High(TTipoCambioRutina) do
    LCuentas[LTipo] := 0;
  SetLength(LElegidos, 0);
  for LArchivo in LArchivos do
  begin
    if (LFiltro <> '') and (Pos(LFiltro, LowerCase(LArchivo.Ruta)) = 0) then
      Continue;
    SetLength(LElegidos, Length(LElegidos) + 1);
    LElegidos[High(LElegidos)] := LArchivo;
    for LCambio in LArchivo.Cambios do
      Inc(LCuentas[LCambio.Tipo]);
  end;
  LTotalArchivos := Integer(Length(LElegidos));
  if LTotalArchivos = 0 then
  begin
    if LFiltro <> '' then
      Exit(ResultadoTexto(TrF('Sin cambios en archivos .pas respecto a %s (filtro «%s»).', [LBase, LFiltro]), False));
    Exit(ResultadoTexto(TrF('Sin cambios en archivos .pas respecto a %s.', [LBase]), False));
  end;

  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(TrF('Diff semántico de «%s» frente a %s: %d archivos .pas con cambios.', [LTrabajo.Nombre, LBase,
      LTotalArchivos]));
    LTexto.AppendLine(TrF('Rutinas: %d nuevas, %d quitadas, %d con firma cambiada, %d con cuerpo cambiado, %d movidas, ' +
      '%d renombradas.', [LCuentas[tcrAnadida], LCuentas[tcrQuitada], LCuentas[tcrFirma], LCuentas[tcrCuerpo],
      LCuentas[tcrMovida], LCuentas[tcrRenombrada]]));
    LMostrados := 0;
    for LArchivo in LElegidos do
    begin
      Inc(LMostrados);
      if LMostrados > MaxArchivos then
        Break;
      LTexto.Append('## ').Append(LArchivo.Ruta).Append(' (').Append(LArchivo.Estado).AppendLine(')');
      if Length(LArchivo.Cambios) = 0 then
        LTexto.AppendLine(Tr('- sin cambios en rutinas (puede haber cambios en declaraciones, constantes o uses)'));
      LCambiosArchivo := 0;
      for LCambio in LArchivo.Cambios do
      begin
        Inc(LCambiosArchivo);
        if LCambiosArchivo > MaxCambios then
          Break;
        LTexto.Append('- ').Append(TDiffSemantico.NombreTipo(LCambio.Tipo)).Append(': ').Append(LCambio.Nombre);
        if LCambio.Linea > 0 then
          LTexto.Append(' (l.').Append(LCambio.Linea).Append(')');
        if LCambio.Detalle <> '' then
          LTexto.Append(' · ').Append(LCambio.Detalle);
        LTexto.AppendLine;
      end;
      if Length(LArchivo.Cambios) > MaxCambios then
        LTexto.Append('- ').AppendLine(TrF('... y %d más.', [Length(LArchivo.Cambios) - MaxCambios]));
    end;
    if LTotalArchivos > MaxArchivos then
      LTexto.AppendLine(TrF('... y %d archivos más (usa ruta= para acotar).', [LTotalArchivos - MaxArchivos]));
    LTexto.Append(Tr('Solo rutinas implementadas, en formato estándar de Delphi (empiezan y acaban en la ' +
        'columna 0). Los cambios en declaraciones de tipos, constantes y uses no se resumen.'));
    Result := ResultadoTexto(Trim(LTexto.ToString), False);
  finally
    LTexto.Free;
  end;
end;

function HerramientaCoberturaDeCambio(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LBase, LFiltro, LError, LCarpeta: string;
  LArchivos, LElegidos: TArray<TDiffArchivo>;
  LArchivo: TDiffArchivo;
  LFilas: TArray<TCoberturaRutina>;
  LFila: TCoberturaRutina;
  LTexto: TStringBuilder;
  LNombradas, LSoloUnidad, LNinguna: Integer;

  procedure Lista(const ATitulo: string; ANivel: TNivelCobertura; AConPruebas: Boolean);
  var
    LCuantas: Integer;
    LDato: TCoberturaRutina;
  begin
    LCuantas := 0;
    for LDato in LFilas do
      if LDato.Nivel = ANivel then
      begin
        Inc(LCuantas);
        if LCuantas = 1 then
          LTexto.AppendLine(ATitulo);
        if LCuantas <= 40 then
        begin
          LTexto.Append('- ').Append(LDato.Unidad).Append('.').Append(LDato.Rutina).Append(' (').Append(LDato.Archivo)
            .Append(' l.').Append(LDato.Linea).Append(' · ').Append(LDato.Cambio).Append(')');
          if AConPruebas and (LDato.Pruebas <> '') then
            LTexto.Append(' · ').Append(LDato.Pruebas);
          LTexto.AppendLine;
        end;
      end;
    if LCuantas > 40 then
      LTexto.Append('- ').AppendLine(TrF('... y %d más.', [LCuantas - 40]));
  end;

begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  LBase := Trim(ArgumentoTexto(AArgumentos, 'base'));
  if LBase = '' then
    LBase := 'HEAD';
  if not TDiffSemantico.EsBaseValida(LBase) then
    Exit(ResultadoTexto(Tr('base debe ser una revisión de git sencilla (HEAD, un hash, una rama o una etiqueta).'), True));
  LFiltro := LowerCase(Trim(ArgumentoTexto(AArgumentos, 'ruta')));
  LArchivos := TDiffSemantico.DeGit(LTrabajo.RutaRaiz, LBase, LError);
  if LError <> '' then
    Exit(ResultadoTexto(TrF('No se pudo comparar con «%s»: %s', [LBase, LError]), True));
  SetLength(LElegidos, 0);
  for LArchivo in LArchivos do
    if (LFiltro = '') or (Pos(LFiltro, LowerCase(LArchivo.Ruta)) > 0) then
    begin
      SetLength(LElegidos, Length(LElegidos) + 1);
      LElegidos[High(LElegidos)] := LArchivo;
    end;
  LCarpeta := TPath.Combine(LTrabajo.RutaRaiz, 'tests');
  LFilas := TCoberturaDeCambio.Evaluar(LCarpeta, LElegidos, LError);
  if LError <> '' then
    Exit(ResultadoTexto(LError, True));
  if Length(LFilas) = 0 then
  begin
    if LFiltro <> '' then
      Exit(ResultadoTexto(TrF('No hay rutinas tocadas en .pas respecto a %s (filtro «%s»).', [LBase, LFiltro]), False));
    Exit(ResultadoTexto(TrF('No hay rutinas tocadas en .pas respecto a %s.', [LBase]), False));
  end;

  LNombradas := 0;
  LSoloUnidad := 0;
  LNinguna := 0;
  for LFila in LFilas do
    case LFila.Nivel of
      ncNombrada: Inc(LNombradas);
      ncSoloUnidad: Inc(LSoloUnidad);
    else
      Inc(LNinguna);
    end;

  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(TrF('Cobertura de los cambios de «%s» frente a %s: %d rutinas tocadas.', [LTrabajo.Nombre, LBase,
      Length(LFilas)]));
    LTexto.Append('- ').AppendLine(TrF('%d sin ninguna prueba que nombre su unidad.', [LNinguna]));
    LTexto.Append('- ').AppendLine(TrF('%d en unidades con pruebas, pero ninguna prueba nombra la rutina.', [LSoloUnidad]));
    LTexto.Append('- ').AppendLine(TrF('%d nombradas por alguna prueba.', [LNombradas]));
    Lista(Tr('Sin ninguna prueba:'), ncNinguna, False);
    Lista(Tr('Unidad con pruebas, rutina sin nombrar:'), ncSoloUnidad, True);
    if ArgumentoTexto(AArgumentos, 'detalle') = '1' then
      Lista('Nombradas:', ncNombrada, True);
    LTexto.Append(Tr('Aproximación por nombre: una rutina cuenta como cubierta si una misma prueba nombra su ' +
        'unidad y la rutina. Una prueba que la ejercita sin nombrarla, o un comentario que la nombra, la ' +
        'desvirtúan.'));
    Result := ResultadoTexto(Trim(LTexto.ToString), False);
  finally
    LTexto.Free;
  end;
end;

function HerramientaPlanDeCambio(AArgumentos: TJSONObject): TJSONObject;
const
  /// <summary>Pruebas que se listan al final y en la línea de cada unidad; el resto se cuenta.</summary>
  MaxPruebasDelPlan = 10;
  MaxPruebasPorUnidad = 3;
var
  LTrabajo: TTrabajo;
  LTarea: string;
  LPlan: TPlanDeCambio;
  LUnidad: TUnidadDelPlan;
  LTexto: TStringBuilder;
  LNumero: Integer;
  LRiesgo, LPrueba: string;
  LPruebas: TList<string>;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  Result := Obligatorio(AArgumentos, 'tarea', LTarea);
  if Result <> nil then
    Exit;
  LPlan := TPlanes.Construir(LTrabajo.Id, LTrabajo.RutaRaiz, LTarea, ArgumentoEnteroEntre(AArgumentos, 'max', 8, 1, 20));
  if Length(LPlan.Palabras) = 0 then
    Exit(ResultadoTexto(Tr('La tarea no tiene palabras que distingan nada (solo artículos o palabras ' +
        'genéricas). Descríbela con los nombres de lo que toca: qué datos, qué proceso, qué pantalla.'), False));
  if Length(LPlan.Unidades) = 0 then
    Exit(ResultadoTexto(TrF('Ninguna unidad de «%s» comparte palabras con la tarea (%s): no puedo proponer qué ' +
        'tocar. Amplía la descripción con nombres de lo que existe.', [LTrabajo.Nombre, string.Join(', ',
      LPlan.Palabras)]), False));
  LPruebas := TList<string>.Create;
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(TrF('Plan para: %s', [Trim(LTarea)]));
    LTexto.AppendLine(TrF('Palabras clave: %s', [string.Join(', ', LPlan.Palabras)]));
    LTexto.AppendLine;
    LTexto.AppendLine(Tr('## Unidades afectadas, en el orden en que conviene editarlas'));
    LNumero := 0;
    for LUnidad in LPlan.Unidades do
    begin
      Inc(LNumero);
      LTexto.Append(TrF('%d. %s · %s · %d archivos la usan', [LNumero, LUnidad.Unidad, LUnidad.Capa,
        LUnidad.Dependientes]));
      if LPlan.ConCarpetaDePruebas then
        if Length(LUnidad.Pruebas) = 0 then
          LTexto.Append(' · ').Append(Tr('sin pruebas'))
        else if Length(LUnidad.Pruebas) > MaxPruebasPorUnidad then
          LTexto.Append(' · ').Append(TrF('pruebas: %s y %d más', [string.Join(', ', Copy(LUnidad.Pruebas, 0,
            MaxPruebasPorUnidad)), Integer(Length(LUnidad.Pruebas)) - MaxPruebasPorUnidad]))
        else
          LTexto.Append(' · ').Append(TrF('pruebas: %s', [string.Join(', ', LUnidad.Pruebas)]));
      LTexto.AppendLine;
      for LRiesgo in LUnidad.Riesgos do
        LTexto.Append('   - ').AppendLine(LRiesgo);
      for LPrueba in LUnidad.Pruebas do
        if not LPruebas.Contains(LPrueba) then
          LPruebas.Add(LPrueba);
    end;
    LTexto.AppendLine;
    LTexto.AppendLine(Tr('## Pruebas a ejecutar al acabar'));
    if not LPlan.ConCarpetaDePruebas then
      LTexto.AppendLine(Tr('- El trabajo no tiene carpeta tests\.'))
    else if LPruebas.Count = 0 then
      LTexto.AppendLine(Tr('- Ninguna prueba nombra las unidades afectadas: habrá que escribirlas.'))
    else
    begin
      for LNumero := 0 to Min(Integer(LPruebas.Count), MaxPruebasDelPlan) - 1 do
        LTexto.Append('- ').AppendLine(LPruebas[LNumero]);
      if LPruebas.Count > MaxPruebasDelPlan then
        LTexto.Append('- ').AppendLine(TrF('y %d más: pruebas_de con el nombre de una unidad da todas las suyas.',
          [Integer(LPruebas.Count) - MaxPruebasDelPlan]));
    end;
    if Length(LPlan.Riesgos) > 0 then
    begin
      LTexto.AppendLine;
      LTexto.AppendLine(Tr('## Riesgos del conjunto'));
      for LRiesgo in LPlan.Riesgos do
        LTexto.Append('- ').AppendLine(LRiesgo);
    end;
    LTexto.AppendLine;
    LTexto.Append(Tr('Es una composición de consultas al índice (nombres, símbolos, resúmenes, contenido y ' +
        'dependencias), no un modelo: las unidades salen de las palabras de la tarea, así que una tarea con otro ' +
        'vocabulario que el código puede dejar fuera alguna. Antes de editar cada unidad, mira impact y ' +
        'pruebas_de.'));
    Result := ResultadoTexto(Trim(LTexto.ToString), False);
  finally
    LTexto.Free;
    LPruebas.Free;
  end;
end;

function HerramientaContextoInicial(AArgumentos: TJSONObject): TJSONObject;
var
  LNombreTrabajo: string;
  LTrabajo: TTrabajo;
  LMapa: TMapaCapas;
  LTerminos: TArray<TTerminoGlosario>;
  LTermino: TTerminoGlosario;
  LDecisiones: TArray<TDecision>;
  LDecision: TDecision;
  LPares: TArray<TParCambio>;
  LPar: TParCambio;
  LTexto: TStringBuilder;
  I: Integer;
begin
  Result := Obligatorio(AArgumentos, 'root', LNombreTrabajo);
  if Result <> nil then
    Exit;
  if not TrabajoPorNombre(LNombreTrabajo, LTrabajo) then
    Exit(ResultadoTexto(TrF('No hay ningún trabajo llamado «%s».', [LNombreTrabajo]), True));

  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(TrF('# Contexto inicial: %s', [LTrabajo.Nombre]));
    LTexto.AppendLine;

    LMapa := TMapa.Construir(LTrabajo.Nombre);
    LTexto.AppendLine(Tr('## Arquitectura'));
    // El grafo cuenta también las unidades que el trabajo usa pero no contiene (RTL, librerías): por eso supera a sus archivos.
    LTexto.AppendLine(TrF('%d unidades en el grafo (con las externas que usa), %d dependencias, %d grupos en ciclo.',
      [LMapa.TotalNodos, LMapa.TotalAristas, LMapa.Ciclos]));
    LTexto.AppendLine(Tr('Consulta capas, dependencias y cambios juntos para el detalle.'));
    LTexto.AppendLine;

    LTerminos := TGlosario.Terminos('', LTrabajo.Nombre);
    LTexto.AppendLine(Tr('## Vocabulario (lo más usado en este trabajo)'));
    for I := 0 to Integer(Length(LTerminos)) - 1 do
    begin
      if I >= 15 then
        Break;
      LTermino := LTerminos[I];
      LTexto.Append('- ').Append(LTermino.Nombre).Append(' · ').Append(RutaRelativa(LTermino.Ruta, LTrabajo.RutaRaiz))
        .Append(' · ').AppendLine(TrF('usos: %d', [LTermino.Usos]));
    end;
    LTexto.AppendLine;

    LDecisiones := TDecisiones.DeRaiz(LTrabajo.RutaRaiz, 10);
    LTexto.AppendLine(Tr('## Decisiones recientes'));
    if Length(LDecisiones) = 0 then
      LTexto.AppendLine(Tr('- Ninguna registrada todavía.'))
    else
      for LDecision in LDecisiones do
        LTexto.Append('- ').Append(LDecision.Ruta).Append(': ').AppendLine(LDecision.Texto);
    LTexto.AppendLine;

    LPares := TCoCambios.Pares(LTrabajo.Id, LTrabajo.Nombre);
    LTexto.AppendLine(Tr('## Qué suele cambiar junto'));
    if Length(LPares) = 0 then
      LTexto.AppendLine(Tr('- Nada repetido todavía.'))
    else
      for I := 0 to Integer(Length(LPares)) - 1 do
      begin
        if I >= 5 then
          Break;
        LPar := LPares[I];
        LTexto.Append('- ').Append(RutaRelativa(LPar.Ruta1, LTrabajo.RutaRaiz)).Append(' ↔ ')
          .Append(RutaRelativa(LPar.Ruta2, LTrabajo.RutaRaiz)).Append(' ').AppendLine(TrF('(%d veces)', [LPar.Veces]));
      end;
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;




/// <summary>
/// Impacto de cambiar un archivo Pascal: las unidades que lo usan. El nombre de una unidad lleva puntos
/// (MiGuguel.Busqueda.Aridad) y no es un identificador, así que no sirve buscarlo entre los símbolos.
/// </summary>
function ImpactoDeUnidad(const AUnidad: string): TImpacto;
const
  EjemplosMaximos = 10;
var
  LRelacion: TRelacionUnidad;
  LCodigo: TList<string>;
begin
  Result := Default(TImpacto);
  Result.Nombre := AUnidad;
  if Length(TDependencias.Definiciones(AUnidad, '')) = 0 then
  begin
    Result.Riesgo := 'desconocido';
    Result.Motivo := Tr('La unidad no está en el índice: reindexa su trabajo.');
    Exit;
  end;
  LCodigo := TList<string>.Create;
  try
    for LRelacion in TDependencias.UsadaPor(AUnidad, '') do
      // Por la carpeta, como TAnalisisImpacto, o por el nombre: hay proyectos con las pruebas fuera de tests\.
      if ContainsText(LRelacion.Ruta, '\tests\') or ContainsText(LRelacion.Nombre, 'Tests') then
        Inc(Result.UsosTests)
      else
        LCodigo.Add(LRelacion.Nombre);
    Result.UsosCodigo := Integer(LCodigo.Count);
    if Result.UsosCodigo > EjemplosMaximos then
      LCodigo.DeleteRange(EjemplosMaximos, Result.UsosCodigo - EjemplosMaximos);
    Result.EjemplosCodigo := LCodigo.ToArray;
  finally
    LCodigo.Free;
  end;
  Result.Riesgo := TAnalisisImpacto.RiesgoPorUsos(Result.UsosCodigo, Result.Motivo);
  if (Result.UsosTests = 0) and (Result.Riesgo <> 'bajo') then
    Result.Motivo := Result.Motivo + ' ' + Tr('No hay unidades de tests que la usen.');
end;

function HerramientaAntesDeCambiar(AArgumentos: TJSONObject): TJSONObject;
var
  LRuta, LNombre, LNombreSesion, LSesionReclamo: string;
  LMinutosReclamo: Integer;
  LImpacto: TImpacto;
  LDecisiones: TArray<TDecision>;
  LTrabajos: TArray<TTrabajo>;
  LTrabajo, LCandidato: TTrabajo;
  LHallado: Boolean;
  LPares: TArray<TParCambio>;
  LPar: TParCambio;
  LCompanero: string;
  LParejas: Integer;
  LTexto: TStringBuilder;
  I: Integer;
begin
  Result := Obligatorio(AArgumentos, 'path', LRuta);
  if Result <> nil then
    Exit;
  LNombre := ChangeFileExt(ExtractFileName(LRuta), '');
  if SameText(ExtractFileExt(LRuta), '.pas') then
    LImpacto := ImpactoDeUnidad(LNombre)
  else
    LImpacto := TAnalisisImpacto.Calcular(LNombre);
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(TrF('Antes de cambiar %s', [LRuta]));
    LTexto.AppendLine(TrF('Riesgo: %s. %s', [LImpacto.Riesgo, LImpacto.Motivo]));
    LTexto.AppendLine(TrF('Usos en código: %d archivos; en tests: %d.', [LImpacto.UsosCodigo, LImpacto.UsosTests]));
    for I := 0 to Integer(Length(LImpacto.EjemplosCodigo)) - 1 do
      LTexto.Append('  - ').AppendLine(LImpacto.EjemplosCodigo[I]);

    LDecisiones := TDecisiones.DeArchivo(LRuta);
    if Length(LDecisiones) = 0 then
      LTexto.AppendLine(Tr('Sin decisiones registradas. Si el cambio tiene motivo, regístralo con ' +
          'registrar_decision.'))
    else
      LTexto.AppendLine(TrF('Decisiones previas: %d. La última: %s', [Length(LDecisiones), LDecisiones[0].Texto]));

    // Otra sesión que reclamó el archivo hace poco: avisar antes de editarlo.
    LNombreSesion := ArgumentoTexto(AArgumentos, 'name');
    if TCoordinacion.QuienEdita(LRuta, LSesionReclamo, LMinutosReclamo) then
    begin
      if (LNombreSesion = '') or (TBuzon.Normalizar(LNombreSesion) <> TBuzon.Normalizar(LSesionReclamo)) then
        LTexto.AppendLine(TrF('AVISO: lo está reclamando «%s», hace %d minutos. Coordina antes de editar.',
          [LSesionReclamo, LMinutosReclamo]))
      else
        LTexto.AppendLine(Tr('Lo tienes reclamado tú.'));
    end;

    // El trabajo es el que contiene la ruta: su historial dice con qué archivos suele cambiar.
    LHallado := False;
    LTrabajos := TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion);
    for LCandidato in LTrabajos do
      if not LHallado and StartsText(LowerCase(ExcludeTrailingPathDelimiter(LCandidato.RutaRaiz)), LowerCase(LRuta)) then
      begin
        LTrabajo := LCandidato;
        LHallado := True;
      end;
    if LHallado then
    begin
      LPares := TCoCambios.Pares(LTrabajo.Id, LTrabajo.Nombre);
      LParejas := 0;
      for LPar in LPares do
      begin
        if SameText(LPar.Ruta1, LRuta) then
          LCompanero := LPar.Ruta2
        else if SameText(LPar.Ruta2, LRuta) then
          LCompanero := LPar.Ruta1
        else
          Continue;
        Inc(LParejas);
        LTexto.AppendLine(TrF('Cambia junto con: %s (%d veces)', [LCompanero, LPar.Veces]));
      end;
      if LParejas = 0 then
        LTexto.AppendLine(Tr('Ningún archivo cambia junto con él de forma repetida.'));
    end;
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;


function HerramientaGlosario(AArgumentos: TJSONObject): TJSONObject;
var
  LFiltro: string;
  LTerminos: TArray<TTerminoGlosario>;
  LTermino: TTerminoGlosario;
  LTexto: TStringBuilder;
begin
  LFiltro := ArgumentoTexto(AArgumentos, 'filter');
  LTerminos := TGlosario.Terminos(LFiltro, ArgumentoTexto(AArgumentos, 'root'));
  if Length(LTerminos) = 0 then
  begin
    if LFiltro <> '' then
      Exit(ResultadoTexto(TrF('Sin términos que contengan «%s».', [LFiltro]), False));
    Exit(ResultadoTexto(Tr('Sin términos.'), False));
  end;
  LTexto := TStringBuilder.Create;
  try
    for LTermino in LTerminos do
      LTexto.Append('- ').Append(LTermino.Nombre).Append(' · ').Append(LTermino.Ruta).Append(' · ')
        .AppendLine(TrF('usos: %d', [LTermino.Usos]));
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;


function HerramientaInformeRevision(AArgumentos: TJSONObject): TJSONObject;
var
  LNombre: string;
  LTrabajo: TTrabajo;
begin
  Result := Obligatorio(AArgumentos, 'root', LNombre);
  if Result <> nil then
    Exit;
  if not TrabajoPorNombre(LNombre, LTrabajo) then
    Exit(ResultadoTexto(TrF('No hay ningún trabajo llamado «%s».', [LNombre]), True));
  Result := ResultadoTexto(TInforme.Markdown(LTrabajo.Id, LTrabajo.Nombre, LTrabajo.RutaRaiz), False);
end;


function HerramientaRegistrarDecision(AArgumentos: TJSONObject): TJSONObject;
var
  LRuta, LTexto, LAutor: string;
  LId: Integer;
begin
  Result := Obligatorio(AArgumentos, 'path', LRuta);
  if Result <> nil then
    Exit;
  Result := Obligatorio(AArgumentos, 'text', LTexto);
  if Result <> nil then
    Exit;
  if TNotas.IdArchivo(LRuta) = 0 then
    Exit(ResultadoTexto(TrF('El archivo no está en el índice: %s', [LRuta]), True));
  LAutor := ArgumentoTexto(AArgumentos, 'author');
  if not TDecisiones.AutorPermitido(LAutor, ArgumentoTexto(AArgumentos, 'token')) then
    Exit(ResultadoTexto(TrF('No puedes firmar como «%s»: si es una sesión protegida con token, pasa su «token» ' +
        '(el que te dio registrar_sesion). El nombre «auditor (...)» lo usa solo el auditor.', [LAutor]), True));
  try
    LId := TDecisiones.Agregar(LRuta, LTexto, LAutor);
  except
    on E: EArgumentException do
      Exit(ResultadoTexto(ErrorMcp(E), True));
  end;
  Result := ResultadoTexto(TrF('Decisión %d guardada sobre «%s».', [LId, LRuta]), False);
end;


function HerramientaDecisionesDe(AArgumentos: TJSONObject): TJSONObject;var
  LRuta: string;
  LDecisiones: TArray<TDecision>;
  LDecision: TDecision;
  LTexto: TStringBuilder;
begin
  Result := Obligatorio(AArgumentos, 'path', LRuta);
  if Result <> nil then
    Exit;
  LDecisiones := TDecisiones.DeArchivo(LRuta);
  if Length(LDecisiones) = 0 then
    Exit(ResultadoTexto(TrF('Sin decisiones registradas para %s.', [LRuta]), False));
  LTexto := TStringBuilder.Create;
  try
    for LDecision in LDecisiones do
      LTexto.Append('- ').Append(LDecision.Creada).Append(' · ').Append(LDecision.Autor).Append(': ')
        .AppendLine(LDecision.Texto);
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;


function HerramientaCambiosJuntos(AArgumentos: TJSONObject): TJSONObject;
var
  LNombre: string;
  LTrabajo: TTrabajo;
  LPares: TArray<TParCambio>;
  LPar: TParCambio;
  LTexto: TStringBuilder;
begin
  Result := Obligatorio(AArgumentos, 'root', LNombre);
  if Result <> nil then
    Exit;
  if not TrabajoPorNombre(LNombre, LTrabajo) then
    Exit(ResultadoTexto(TrF('No hay ningún trabajo llamado «%s».', [LNombre]), True));
  LPares := TCoCambios.Pares(LTrabajo.Id, LTrabajo.Nombre);
  if Length(LPares) = 0 then
    Exit(ResultadoTexto(TrF('Ninguna pareja de archivos ha cambiado junta al menos %d veces sin estar enlazada ' +
        'por uses.', [TCoCambios.MinimoVeces]), False));
  LTexto := TStringBuilder.Create;
  try
    for LPar in LPares do
      LTexto.Append('- ').Append(LPar.Ruta1).Append(' ↔ ').Append(LPar.Ruta2).Append(': ')
        .AppendLine(TrF('%d veces (última %s)', [LPar.Veces, LPar.Ultima]));
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;


function HerramientaMapaCapas(AArgumentos: TJSONObject): TJSONObject;
var
  LNombre: string;
  LTrabajo: TTrabajo;
  LMapa: TMapaCapas;
  LNodo: TNodoMapa;
  LTexto: TStringBuilder;
  LCapa, LCuenta, LMaxima: Integer;
begin
  Result := Obligatorio(AArgumentos, 'root', LNombre);
  if Result <> nil then
    Exit;
  if not TrabajoPorNombre(LNombre, LTrabajo) then
    Exit(ResultadoTexto(TrF('No hay ningún trabajo llamado «%s».', [LNombre]), True));
  LMapa := TMapa.Construir(LTrabajo.Nombre);
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(TrF('%d unidades, %d dependencias, %d grupos en ciclo.', [LMapa.TotalNodos, LMapa.TotalAristas,
      LMapa.Ciclos]));
    if Length(LMapa.Nodos) < LMapa.TotalNodos then
      LTexto.AppendLine(TrF('Se muestran las %d más acopladas.', [Length(LMapa.Nodos)]));
    LMaxima := -1;
    for LNodo in LMapa.Nodos do
      if LNodo.Capa > LMaxima then
        LMaxima := LNodo.Capa;
    for LCapa := 0 to LMaxima do
    begin
      LCuenta := 0;
      LTexto.Append(TrF('Capa %d:', [LCapa]));
      for LNodo in LMapa.Nodos do
        if LNodo.Capa = LCapa then
        begin
          // Hasta 30 nombres por capa: el resto se cuenta, no se lista.
          if LCuenta < 30 then
            LTexto.Append(' ').Append(LNodo.Nombre).Append(IfThen(LNodo.EnCiclo, '*', ''));
          Inc(LCuenta);
        end;
      if LCuenta > 30 then
        LTexto.Append(' … (+').Append(LCuenta - 30).Append(')');
      LTexto.AppendLine;
    end;
    LTexto.AppendLine(Tr('* = parte de un ciclo de dependencias.'));
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;


function HerramientaAnotar(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LRuta, LTexto: string;
  LArchivo: TArchivoIndexado;
  LId: Integer;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  Result := Obligatorio(AArgumentos, 'ruta', LRuta);
  if Result <> nil then
    Exit;
  Result := Obligatorio(AArgumentos, 'texto', LTexto);
  if Result <> nil then
    Exit;
  if Length(LTexto) > TNotas.MaxTexto then
    Exit(ResultadoTexto(TrF('El texto de la nota es demasiado largo (máximo %d caracteres).', [TNotas.MaxTexto]), True));
  if not TLectura.ResolverArchivo(LTrabajo.Id, LRuta, LArchivo) then
    Exit(ResultadoTexto(TrF('«%s» no está en el índice de este trabajo.', [LRuta]), True));
  try
    LId := TNotas.Agregar(LArchivo.Ruta, ArgumentoTexto(AArgumentos, 'simbolo'), LTexto,
      ArgumentoTexto(AArgumentos, 'etiquetas'));
  except
    on E: Exception do
      Exit(ResultadoTexto(TrF('No se pudo guardar la nota: %s', [ErrorMcp(E)]), True));
  end;
  Result := ResultadoTexto(TrF('Nota %d guardada en %s.', [LId, LRuta]), False);
end;

procedure RegistrarHerramientasRevision(ALista: TJSONArray);
begin
  ALista.AddElement(Herramienta('reglas',
    Tr('Infracciones de las reglas de CLAUDE.md en todo el índice (R1 unidades sin registrar, R2 SQL armado con +, ' +
    'R3 acentos sin BOM), con el archivo y la línea. Úsalo para saber qué arreglar. ' +
    'Con root, solo ese trabajo.'),
    Esquema(['root|string|' + Tr('Nombre del trabajo al que acotar (opcional; sin él, todos los visibles).')], [])));
  ALista.AddElement(Herramienta('capas',
    Tr('Arquitectura por capas del código indexado: el orden de las capas, cuánto se usa cada una de otra y las ' +
    'infracciones (una capa inferior que usa una superior). Con root, solo ese trabajo.'),
    Esquema(['root|string|' + Tr('Nombre del trabajo al que acotar (opcional; sin él, todos los visibles).')], [])));
  ALista.AddElement(Herramienta('proyecto_resumen',
    Tr('Ficha de una carpeta indexada: tipo de proyecto, comandos de instalación y arranque (sin ejecutarlos), requisitos, ' +
    'licencia, avisos de salud y las unidades más acopladas de su trabajo. Úsalo al empezar a trabajar en un proyecto.'),
    Esquema([
      'path|string|' + Tr('Ruta de la carpeta indexada, tal como aparece en los resultados de búsqueda.')], ['path'])));
  ALista.AddElement(Herramienta('riesgo_cambio',
    Tr('Nivel de riesgo de tocar una unidad o un identificador, con los motivos: usos, dependencias circulares, infracciones ' +
    'de capas y falta de tests. Úsalo antes de un cambio grande.'),
    Esquema([
      'name|string|' + Tr('Unidad o identificador, por ejemplo MiGuguel.Datos.Conexion o CalcularImpuesto.')], ['name'])));
  ALista.AddElement(Herramienta('cambios_pendientes',
    Tr('Archivos de un trabajo cuyo contenido en disco ya no coincide con la última indexación, con su unidad. Úsalo para ' +
    'saber qué hay que reindexar. No ejecuta git.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('puerta_de_commit',
    Tr('Lo que hay que mirar antes de un commit, en una sola llamada: los archivos con cambios sin commit (git status, si ' +
    'la raíz es un repositorio) y los cambiados desde la última indexación, errores y avisos de comprobar_cambio sobre ' +
    'ellos y .pas con acentos mal codificados. Responde PASA o NO PASA con los motivos. No compila ni corre pruebas: ' +
    'compila y prueba tú aparte. Solo lectura.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('registrar_decision',
    Tr('Guarda una decisión sobre un archivo indexado: por qué cambió o por qué se deja como está. Queda en la base de ' +
    'datos, anclada a la ruta, y sobrevive a reindexar.'),
    Esquema([
      'path|string|' + Tr('Ruta absoluta del archivo indexado, tal como aparece en search_code.'),
      'text|string|' + Tr('La decisión y su motivo.'),
      'author|string|' + Tr('Quién la toma. Opcional. Si es una sesión registrada con token, hay que pasar también «token».'),
      'token|string|' + Tr('Token de la sesión indicada en «author».')], ['path', 'text'])));
  ALista.AddElement(Herramienta('decisiones_de',    Tr('Decisiones registradas sobre un archivo, de la más reciente a la más antigua.'),
    Esquema([
      'path|string|' + Tr('Ruta absoluta del archivo.')], ['path'])));
  ALista.AddElement(Herramienta('cambios_juntos',
    Tr('Pares de archivos que cambian en las mismas indexaciones sin que una unidad use a la otra. Señalan límites mal ' +
    'puestos. Necesita varias indexaciones con cambios: cada indexación guardada cuenta.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('mapa_capas',
    Tr('Capas de un trabajo: unidades ordenadas de las que nadie usa a las que dependen de otras, y los ciclos de ' +
    'dependencias. Muestra las 150 unidades más acopladas si hay más.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('enlace_revision',
    Tr('Genera un enlace de solo lectura al informe de un trabajo, firmado y con caducidad (hasta 168 horas). ' +
    'El enlace caduca también si el trabajo se reindexa después. ' +
    'Sirve para que alguien revise sin acceso al panel.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.'),
      'hours|integer|' + Tr('Horas de validez (1 a 168). Por defecto 24.')], ['root'])));
  ALista.AddElement(Herramienta('resumen_semanal',
    Tr('Resumen de los últimos siete días de un trabajo: archivos cambiados, decisiones y preguntas abiertas.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('recorrido',
    Tr('Recorrido guiado por un proyecto en cinco pasos: forma general, puntos de entrada, núcleo, deuda y decisiones. ' +
    'Cada paso termina con una pregunta para responder antes de seguir.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.'),
      'step|integer|' + Tr('Paso a mostrar (1 a 5). Por defecto 1.')], ['root'])));
  ALista.AddElement(Herramienta('cuaderno_sesion',
    Tr('Resumen de una sesión de trabajo: archivos cambiados, decisiones tomadas y preguntas abiertas, desde una fecha.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.'),
      'since|string|' + Tr('Fecha desde la que resumir, yyyy-mm-dd hh:nn:ss. Opcional: por defecto, las últimas 24 horas.')],
      ['root'])));
  ALista.AddElement(Herramienta('carnet_proyecto',
    Tr('Carnet del proyecto en Markdown: tamaño, edad del código, archivos más antiguos, lo más discutido y quién decide más.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('diagrama_llamadas',
    Tr('Árbol de llamadas de una rutina como diagrama Mermaid, hasta la profundidad pedida. Las llamadas se resuelven por ' +
    'nombre: si dos clases tienen un método igual, se mezclan.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.'),
      'name|string|' + Tr('Rutina de partida, con clase si la tiene (TFactura.Calcular).'),
      'depth|integer|' + Tr('Niveles de llamadas (1 a 6). Por defecto 2.')], ['root', 'name'])));
  ALista.AddElement(Herramienta('capsula_ticket',
    Tr('Archivos probables para una tarea descrita en texto, con el motivo de cada uno: búsqueda por intención y cambios ' +
    'juntos. Devuelve la lista lista para pegar en una conversación.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.'),
      'ticket|string|' + Tr('Texto de la tarea o del ticket.')], ['root', 'ticket'])));
  ALista.AddElement(Herramienta('rastro_rutina',
    Tr('Cómo ha cambiado la firma de una rutina en las indexaciones guardadas, y cuándo. Muestra también cuántas llamadas ' +
    'desde tests la usaban en cada momento. Si varias rutinas se llaman igual (en unidades o clases distintas), da el ' +
    'rastro de cada una por separado, con su archivo.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.'),
      'name|string|' + Tr('Nombre de la rutina, sin clase (por ejemplo Calcular).')], ['root', 'name'])));
  ALista.AddElement(Herramienta('preguntas_revision',
    Tr('Preguntas concretas que conviene responder antes de dar por bueno lo cambiado en la última indexación, según la ' +
    'forma de cada rutina (si puede devolver nil, si tiene parámetros out, si es larga...).'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.'),
      'limit|integer|' + Tr('Cuántas preguntas (1 a 100). Por defecto 30.')], ['root'])));
  ALista.AddElement(Herramienta('ejemplos_de_uso',
    Tr('Dónde se llama a una rutina en el código indexado. Primero las llamadas desde tests, que muestran cómo se usa. ' +
    'Sirve de base para escribir un test a partir de un caso real.'),
    Esquema([
      'name|string|' + Tr('Nombre de la rutina, sin clase.'),
      'limit|integer|' + Tr('Cuántas llamadas mostrar (1 a 50). Por defecto 10.')], ['name'])));
  ALista.AddElement(Herramienta('verificar_afirmacion',
    Tr('Comprueba una frase sobre el código contra el índice y devuelve el veredicto con citas (ruta y línea). Solo entiende tres formas: «X llama a Y», «X no se usa» y «X está en la unidad Y». Cualquier otra responde que no sabe comprobarla. Nunca da una afirmación por sostenida sin una cita. El índice guarda nombres, no enlaces resueltos.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.'),
      'afirmacion|string|' + Tr('La frase a comprobar, por ejemplo «CalcularTotal llama a Redondear».')], ['root', 'afirmacion'])));
  ALista.AddElement(Herramienta('donde_va_esto',
    Tr('Propone en qué capa y junto a qué unidades poner código nuevo, a partir de una descripción en una frase. Puntúa las unidades del índice por sus nombres, los nombres de sus símbolos, sus resúmenes y su contenido (más cuanto más rara es la palabra), y puntúa cada capa con sus mejores unidades. Es una heurística por palabras, no un modelo: en las pruebas acierta mejor la unidad parecida que la capa. Un punto de partida para decidir. Solo lee el índice.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.'),
      'descripcion|string|' + Tr('Qué hace el código nuevo, en una frase. Mejor con los nombres de lo que toca (datos, proceso, pantalla).')], ['root', 'descripcion'])));
  ALista.AddElement(Herramienta('diff_semantico',
    Tr('Resume los cambios sin confirmar de los archivos .pas por rutina, no por línea: cuáles son nuevas, quitadas, con la firma o el cuerpo cambiado, movidas de unidad (mismo cuerpo) o renombradas. Compara el disco con una revisión de git (HEAD por defecto) e incluye los archivos nuevos. Solo rutinas implementadas, en el formato estándar de Delphi; no resume cambios en tipos, constantes ni uses. Solo lee.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo (su raíz debe estar en un repositorio git).'),
      'base|string|' + Tr('Revisión con la que comparar: HEAD por defecto, o un hash, rama o etiqueta. Opcional.'),
      'ruta|string|' + Tr('Texto que debe contener la ruta del archivo, para acotar. Opcional.')], ['root'])));
  ALista.AddElement(Herramienta('cobertura_de_cambio',
    Tr('De las rutinas tocadas en los archivos .pas sin confirmar (las de diff_semantico), dice cuáles no nombra ninguna prueba de tests\. Una rutina cuenta como cubierta si una misma prueba nombra su unidad y la propia rutina; así un nombre genérico no la da por cubierta. Aproximación por nombre, no cobertura real. Solo lee.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo: su raíz debe estar en un repositorio git y tener tests\.'),
      'base|string|' + Tr('Revisión con la que comparar: HEAD por defecto. Opcional.'),
      'ruta|string|' + Tr('Texto que debe contener la ruta del archivo, para acotar. Opcional.'),
      'detalle|string|' + Tr('Pon 1 para listar también las rutinas que sí nombra alguna prueba. Opcional.')], ['root'])));
  ALista.AddElement(Herramienta('plan_de_cambio',
    Tr('Dada una tarea escrita en texto, propone las unidades afectadas en el orden en que conviene editarlas (las dependencias antes que quien las usa), las pruebas que las nombran y los riesgos (unidades muy usadas, sin pruebas o con una decisión abierta). Compone consultas al índice a partir de las palabras de la tarea: no es un modelo, y una tarea con otro vocabulario que el código puede dejar fuera alguna unidad. Solo lee.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo: su carpeta tests\ se mira para las pruebas.'),
      'tarea|string|' + Tr('Qué hay que hacer, en una o dos frases, con los nombres de lo que toca.'),
      'max|integer|' + Tr('Cuántas unidades afectadas considerar (1 a 20). Por defecto 8.')], ['root', 'tarea'])));
  ALista.AddElement(Herramienta('contexto_inicial',    Tr('Resumen para empezar una sesión en un proyecto: arquitectura, vocabulario más usado, decisiones recientes y lo que ' +
    'suele cambiar junto. Pensado para pegarlo al inicio de una conversación.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('antes_de_cambiar',
    Tr('Lo que conviene saber antes de tocar un archivo: riesgo del identificador que define, usos en código y en tests, ' +
    'decisiones previas y archivos que suelen cambiar junto con él.'),
    Esquema([
      'path|string|' + Tr('Ruta absoluta del archivo que se va a cambiar.'),
      'name|string|' + Tr('Tu nombre de sesión (opcional): si el reclamo del archivo es tuyo, no se avisa.')], ['path'])));
  ALista.AddElement(Herramienta('glosario',
    Tr('Vocabulario del proyecto: clases, records e interfaces del código indexado, de los más usados a los menos. ' +
    'Sirve para aprender los nombres del equipo antes de buscar.'),
    Esquema([
      'filter|string|' + Tr('Parte del nombre a buscar. Opcional: sin él, los más usados.')], [])));
  ALista.AddElement(Herramienta('informe_revision',
    Tr('Informe de revisión de un trabajo en Markdown: mapa de capas y ciclos, cambios de la última indexación, cambios ' +
    'juntos sin uses, decisiones y rutinas sin usos con su confianza.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('anotar',
    Tr('Guarda una nota del usuario sobre un archivo o una rutina. Escribe en la base de datos del usuario: pide confirmación antes de usarla.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.'),
      'ruta|string|' + Tr('Ruta relativa del archivo.'),
      'texto|string|' + Tr('Texto de la nota.'),
      'simbolo|string|' + Tr('Rutina o clase a la que se refiere (opcional).'),
      'etiquetas|string|' + Tr('Etiquetas separadas por comas (opcional).')], ['root', 'ruta', 'texto'])));
  ALista.AddElement(Herramienta('reutilizable',
    Tr('Carpetas parecidas entre proyectos distintos: candidatas a una librería común. Revisa cada una antes de extraer nada. ' +
    'Compara los vectores de todos los trabajos: con índices grandes tarda minutos y puede pasar del límite de tiempo.'),
    Esquema([], [])));
end;

function DespacharRevision(const ANombre: string; AArgumentos: TJSONObject): TJSONObject;
begin
  Result := nil;
  if ANombre = 'antes_de_cambiar' then
    Result := HerramientaAntesDeCambiar(AArgumentos)
  else if ANombre = 'informe_revision' then
    Result := HerramientaInformeRevision(AArgumentos)
  else if ANombre = 'cambios_juntos' then
    Result := HerramientaCambiosJuntos(AArgumentos)
  else if ANombre = 'decisiones_de' then
    Result := HerramientaDecisionesDe(AArgumentos)
  else if ANombre = 'registrar_decision' then
    Result := HerramientaRegistrarDecision(AArgumentos)
  else if ANombre = 'verificar_afirmacion' then
    Result := HerramientaVerificarAfirmacion(AArgumentos)
  else if ANombre = 'donde_va_esto' then
    Result := HerramientaDondeVaEsto(AArgumentos)
  else if ANombre = 'diff_semantico' then
    Result := HerramientaDiffSemantico(AArgumentos)
  else if ANombre = 'cobertura_de_cambio' then
    Result := HerramientaCoberturaDeCambio(AArgumentos)
  else if ANombre = 'plan_de_cambio' then
    Result := HerramientaPlanDeCambio(AArgumentos)
  else if ANombre = 'contexto_inicial' then
    Result := HerramientaContextoInicial(AArgumentos)
  else if ANombre = 'recorrido' then
    Result := HerramientaRecorrido(AArgumentos)
  else if ANombre = 'cuaderno_sesion' then
    Result := HerramientaCuaderno(AArgumentos)
  else if ANombre = 'carnet_proyecto' then
    Result := HerramientaCarnet(AArgumentos)
  else if ANombre = 'capsula_ticket' then
    Result := HerramientaCapsulaTicket(AArgumentos)
  else if ANombre = 'enlace_revision' then
    Result := HerramientaEnlaceRevision(AArgumentos)
  else if ANombre = 'rastro_rutina' then
    Result := HerramientaRastroRutina(AArgumentos)
  else if ANombre = 'preguntas_revision' then
    Result := HerramientaPreguntasRevision(AArgumentos)
  else if ANombre = 'resumen_semanal' then
    Result := HerramientaResumenSemanal(AArgumentos)
  else if ANombre = 'diagrama_llamadas' then
    Result := HerramientaDiagramaLlamadas(AArgumentos)
  else if ANombre = 'ejemplos_de_uso' then
    Result := HerramientaEjemplosUso(AArgumentos)
  else if ANombre = 'mapa_capas' then
    Result := HerramientaMapaCapas(AArgumentos)
  else if ANombre = 'cambios_pendientes' then
    Result := HerramientaCambiosPendientes(AArgumentos)
  else if ANombre = 'puerta_de_commit' then
    Result := HerramientaPuertaDeCommit(AArgumentos)
  else if ANombre = 'riesgo_cambio' then
    Result := HerramientaRiesgoCambio(AArgumentos)
  else if ANombre = 'proyecto_resumen' then
    Result := HerramientaProyectoResumen(AArgumentos)
  else if ANombre = 'capas' then
    Result := HerramientaCapas(AArgumentos)
  else if ANombre = 'reglas' then
    Result := HerramientaReglas(AArgumentos)
  else if ANombre = 'glosario' then
    Result := HerramientaGlosario(AArgumentos)
  else if ANombre = 'anotar' then
    Result := HerramientaAnotar(AArgumentos)
  else if ANombre = 'reutilizable' then
    Result := ResultadoTexto(TAsistencia.Reutilizable, False)
end;

initialization
  TRegistroMcp.Registrar(RegistrarHerramientasRevision, DespacharRevision);

end.

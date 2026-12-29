// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Semantica.Proveedores;

// Los proveedores de IA que usa la aplicación ahora: embeddings, chat (ya con el saneador) y modelo de decisión. Los fija la
// aplicación al arrancar y cuando cambia el de chat, y los quita al cerrar. Vive aparte, como TRutasPropias, para que la búsqueda
// por intención o el auditor los lean sin depender de la raíz de composición (que está en una capa superior).

interface

uses
  MiGuguel.Semantica.Interfaces;

type
  TProveedoresActuales = class sealed
  public
    class procedure FijarEmbeddings(const AProveedor: IProveedorEmbeddings); static;
    class procedure FijarChat(const AProveedor: IProveedorChat); static;
    class procedure FijarDecision(const AProveedor: IProveedorDecision); static;
    /// <summary>Quita los tres: la aplicación está cerrando.</summary>
    class procedure Limpiar; static;
    /// <summary>Proveedor de embeddings. Con SemanticaActiva=0 existe pero no hace ninguna petición.</summary>
    class function Embeddings: IProveedorEmbeddings; static;
    /// <summary>Modelo de chat (ya envuelto por el saneador). Con SemanticaActiva=0 existe pero no hace ninguna petición.</summary>
    class function Chat: IProveedorChat; static;
    /// <summary>Modelo de decisión. Sin SemanticaActiva=1 y DecisionActiva=1 no hace ninguna petición.</summary>
    class function Decision: IProveedorDecision; static;
  end;

implementation

var
  GEmbeddings: IProveedorEmbeddings;
  GChat: IProveedorChat;
  GDecision: IProveedorDecision;

class procedure TProveedoresActuales.FijarEmbeddings(const AProveedor: IProveedorEmbeddings);
begin
  GEmbeddings := AProveedor;
end;

class procedure TProveedoresActuales.FijarChat(const AProveedor: IProveedorChat);
begin
  GChat := AProveedor;
end;

class procedure TProveedoresActuales.FijarDecision(const AProveedor: IProveedorDecision);
begin
  GDecision := AProveedor;
end;

class procedure TProveedoresActuales.Limpiar;
begin
  GEmbeddings := nil;
  GChat := nil;
  GDecision := nil;
end;

class function TProveedoresActuales.Embeddings: IProveedorEmbeddings;
begin
  Result := GEmbeddings;
end;

class function TProveedoresActuales.Chat: IProveedorChat;
begin
  Result := GChat;
end;

class function TProveedoresActuales.Decision: IProveedorDecision;
begin
  Result := GDecision;
end;

end.
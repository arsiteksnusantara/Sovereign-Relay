unit uDatabaseManager;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, DB, SQLDB, SQLite3Conn, uConstants;

type
  { TDatabaseManager }

  TDatabaseManager = class
  private
    FConnection: TSQLite3Connection;
    FTransaction: TSQLTransaction;
    FDatabasePath: string;
    FSchemaPath: string;
    FLastError: string;
    FInExplicitTransaction: Boolean;

    procedure ConfigureSQLiteLibrary;
    procedure ApplyPragmas;
    procedure SplitSQLStatements(const AScript: string; AStatements: TStrings);
    function GetConnected: Boolean;
  public
    constructor Create;
    destructor Destroy; override;

    function Connect(const ADatabasePath: string;
      const ASchemaPath: string = ''): Boolean;
    procedure Disconnect;

    function InitializeSchema(const ASchemaPath: string = ''): Boolean;
    function ExecuteScriptFile(const AScriptPath: string): Boolean;
    function ExecuteScriptText(const AScriptText: string): Boolean;
    function ExecuteSQL(const ASQL: string): Boolean;

    function CreateQuery(const ASQL: string = ''): TSQLQuery;
    function ExecuteScalarInt(const ASQL: string; ADefault: Integer = 0): Integer;
    function ExecuteScalarStr(const ASQL: string;
      const ADefault: string = ''): string;
    function GetLastInsertRowID: Int64;

    function BeginTransaction: Boolean;
    function CommitTransaction: Boolean;
    procedure RollbackTransaction;
    function InTransaction: Boolean;

    function TableExists(const ATableName: string): Boolean;
    function HasSavedGame: Boolean;
    function ClearAllGameData: Boolean;
    function VacuumDatabase: Boolean;

    property Connection: TSQLite3Connection read FConnection;
    property Transaction: TSQLTransaction read FTransaction;
    property DatabasePath: string read FDatabasePath;
    property SchemaPath: string read FSchemaPath;
    property LastError: string read FLastError;
    property Connected: Boolean read GetConnected;
  end;

implementation

uses
  sqlite3dyn;

{ TDatabaseManager }

constructor TDatabaseManager.Create;
begin
  inherited Create;
  FDatabasePath := '';
  FSchemaPath := '';
  FLastError := '';
  FInExplicitTransaction := False;

  FConnection := TSQLite3Connection.Create(nil);
  FTransaction := TSQLTransaction.Create(nil);

  FTransaction.Database := FConnection;
  FTransaction.Action := caCommit;

  FConnection.Transaction := FTransaction;
  FConnection.CharSet := 'UTF8';
  FConnection.KeepConnection := True;
end;

destructor TDatabaseManager.Destroy;
begin
  Disconnect;
  FreeAndNil(FTransaction);
  FreeAndNil(FConnection);
  inherited Destroy;
end;

procedure TDatabaseManager.ConfigureSQLiteLibrary;
{$IFDEF WINDOWS}
var
  LibPath: string;
begin
  LibPath := ExtractFilePath(ParamStr(0)) + 'sqlite3.dll';
  if FileExists(LibPath) then
    SQLiteLibraryName := LibPath;
end;
{$ELSE}
begin
end;
{$ENDIF}

procedure TDatabaseManager.ApplyPragmas;
begin
  if not GetConnected then
    Exit;

  try
    FConnection.ExecuteDirect('PRAGMA foreign_keys = ON;');
    if FTransaction.Active then
      FTransaction.Commit;
  except
  end;

  try
    FConnection.ExecuteDirect('PRAGMA busy_timeout = 5000;');
    if FTransaction.Active then
      FTransaction.Commit;
  except
  end;

  try
    FConnection.ExecuteDirect('PRAGMA journal_mode = WAL;');
    if FTransaction.Active then
      FTransaction.Commit;
  except
    if FTransaction.Active then
      FTransaction.Rollback;
  end;

  try
    FConnection.ExecuteDirect('PRAGMA synchronous = NORMAL;');
    if FTransaction.Active then
      FTransaction.Commit;
  except
    if FTransaction.Active then
      FTransaction.Rollback;
  end;
end;

procedure TDatabaseManager.SplitSQLStatements(const AScript: string;
  AStatements: TStrings);
var
  I, Len: Integer;
  Ch, NextCh: Char;
  InSingleQuote, InDoubleQuote, InLineComment, InBlockComment: Boolean;
  Buffer, Stmt: string;
begin
  if AStatements = nil then
    Exit;

  AStatements.Clear;
  Len := Length(AScript);
  if Len = 0 then
    Exit;

  InSingleQuote := False;
  InDoubleQuote := False;
  InLineComment := False;
  InBlockComment := False;
  Buffer := '';
  I := 1;

  while I <= Len do
  begin
    Ch := AScript[I];
    if I < Len then
      NextCh := AScript[I + 1]
    else
      NextCh := #0;

    if InLineComment then
    begin
      if Ch = #10 then
        InLineComment := False;
      Inc(I);
      Continue;
    end;

    if InBlockComment then
    begin
      if (Ch = '*') and (NextCh = '/') then
      begin
        InBlockComment := False;
        Inc(I, 2);
      end
      else
        Inc(I);
      Continue;
    end;

    if InSingleQuote then
    begin
      Buffer := Buffer + Ch;
      if (Ch = '''') and (NextCh = '''') then
      begin
        Buffer := Buffer + NextCh;
        Inc(I, 2);
        Continue;
      end
      else if Ch = '''' then
        InSingleQuote := False;
      Inc(I);
      Continue;
    end;

    if InDoubleQuote then
    begin
      Buffer := Buffer + Ch;
      if (Ch = '"') and (NextCh = '"') then
      begin
        Buffer := Buffer + NextCh;
        Inc(I, 2);
        Continue;
      end
      else if Ch = '"' then
        InDoubleQuote := False;
      Inc(I);
      Continue;
    end;

    if (Ch = '-') and (NextCh = '-') then
    begin
      InLineComment := True;
      Inc(I, 2);
      Continue;
    end;

    if (Ch = '/') and (NextCh = '*') then
    begin
      InBlockComment := True;
      Inc(I, 2);
      Continue;
    end;

    if Ch = '''' then
    begin
      InSingleQuote := True;
      Buffer := Buffer + Ch;
      Inc(I);
      Continue;
    end;

    if Ch = '"' then
    begin
      InDoubleQuote := True;
      Buffer := Buffer + Ch;
      Inc(I);
      Continue;
    end;

    if Ch = ';' then
    begin
      Stmt := Trim(Buffer);
      if Stmt <> '' then
        AStatements.Add(Stmt);
      Buffer := '';
      Inc(I);
      Continue;
    end;

    Buffer := Buffer + Ch;
    Inc(I);
  end;

  Stmt := Trim(Buffer);
  if Stmt <> '' then
    AStatements.Add(Stmt);
end;

function TDatabaseManager.GetConnected: Boolean;
begin
  Result := (FConnection <> nil) and FConnection.Connected;
end;

function TDatabaseManager.Connect(const ADatabasePath: string;
  const ASchemaPath: string): Boolean;
var
  DirPath: string;
begin
  Result := False;
  FLastError := '';
  Disconnect;

  if Trim(ADatabasePath) = '' then
  begin
    FLastError := 'Database path cannot be empty.';
    Exit;
  end;

  try
    ConfigureSQLiteLibrary;

    DirPath := ExtractFileDir(ADatabasePath);
    if (DirPath <> '') and (not DirectoryExists(DirPath)) then
    begin
      if not ForceDirectories(DirPath) then
      begin
        FLastError := 'Failed to create database directory: ' + DirPath;
        Exit;
      end;
    end;

    FDatabasePath := ADatabasePath;
    FSchemaPath := ASchemaPath;

    FConnection.DatabaseName := FDatabasePath;
    FConnection.Open;

    ApplyPragmas;

    if FSchemaPath <> '' then
    begin
      if not InitializeSchema(FSchemaPath) then
      begin
        Disconnect;
        Exit;
      end;
    end;

    Result := True;
  except
    on E: Exception do
    begin
      FLastError := Format('Database connection failed ("%s"): %s',
        [ADatabasePath, E.Message]);
      Disconnect;
      Result := False;
    end;
  end;
end;

procedure TDatabaseManager.Disconnect;
begin
  try
    if FTransaction <> nil then
    begin
      if FTransaction.Active then
      begin
        if FInExplicitTransaction then
          FTransaction.Rollback
        else
          FTransaction.Commit;
      end;
    end;
  except
  end;

  FInExplicitTransaction := False;

  try
    if (FConnection <> nil) and FConnection.Connected then
      FConnection.Close;
  except
  end;
end;

function TDatabaseManager.InitializeSchema(const ASchemaPath: string): Boolean;
var
  PathToUse: string;
begin
  Result := False;
  FLastError := '';

  if not GetConnected then
  begin
    FLastError := 'Database is not connected.';
    Exit;
  end;

  if ASchemaPath <> '' then
    PathToUse := ASchemaPath
  else
    PathToUse := FSchemaPath;

  if PathToUse = '' then
  begin
    FLastError := 'Schema file path is empty.';
    Exit;
  end;

  FSchemaPath := PathToUse;
  Result := ExecuteScriptFile(PathToUse);
end;

function TDatabaseManager.ExecuteScriptFile(const AScriptPath: string): Boolean;
var
  SL: TStringList;
begin
  Result := False;
  FLastError := '';

  if not FileExists(AScriptPath) then
  begin
    FLastError := 'SQL script file not found: ' + AScriptPath;
    Exit;
  end;

  SL := TStringList.Create;
  try
    try
      SL.LoadFromFile(AScriptPath);
      Result := ExecuteScriptText(SL.Text);
    except
      on E: Exception do
      begin
        FLastError := Format('Failed to read SQL script "%s": %s',
          [AScriptPath, E.Message]);
        Result := False;
      end;
    end;
  finally
    SL.Free;
  end;
end;

function TDatabaseManager.ExecuteScriptText(const AScriptText: string): Boolean;
var
  Statements: TStringList;
  I: Integer;
  Stmt: string;
  StartedLocalTx: Boolean;
begin
  Result := False;
  FLastError := '';

  if not GetConnected then
  begin
    FLastError := 'Database is not connected.';
    Exit;
  end;

  Statements := TStringList.Create;
  StartedLocalTx := False;
  try
    SplitSQLStatements(AScriptText, Statements);
    if Statements.Count = 0 then
      Exit(True);

    try
      if not FInExplicitTransaction then
      begin
        if not BeginTransaction then
          Exit(False);
        StartedLocalTx := True;
      end;

      for I := 0 to Statements.Count - 1 do
      begin
        Stmt := Trim(Statements[I]);
        if Stmt = '' then
          Continue;
        FConnection.ExecuteDirect(Stmt);
      end;

      if StartedLocalTx then
      begin
        if not CommitTransaction then
          Exit(False);
      end;

      Result := True;
    except
      on E: Exception do
      begin
        FLastError := 'SQL script execution error: ' + E.Message;
        if StartedLocalTx then
          RollbackTransaction;
        Result := False;
      end;
    end;
  finally
    Statements.Free;
  end;
end;

function TDatabaseManager.ExecuteSQL(const ASQL: string): Boolean;
var
  StartedLocalTx: Boolean;
begin
  Result := False;
  FLastError := '';

  if not GetConnected then
  begin
    FLastError := 'Database is not connected.';
    Exit;
  end;

  if Trim(ASQL) = '' then
    Exit(True);

  StartedLocalTx := False;
  try
    if not FInExplicitTransaction then
    begin
      if not BeginTransaction then
        Exit(False);
      StartedLocalTx := True;
    end;

    FConnection.ExecuteDirect(ASQL);

    if StartedLocalTx then
    begin
      if not CommitTransaction then
        Exit(False);
    end;

    Result := True;
  except
    on E: Exception do
    begin
      FLastError := 'SQL execution error: ' + E.Message;
      if StartedLocalTx then
        RollbackTransaction;
      Result := False;
    end;
  end;
end;

function TDatabaseManager.CreateQuery(const ASQL: string): TSQLQuery;
begin
  Result := TSQLQuery.Create(nil);
  Result.Database := FConnection;
  Result.Transaction := FTransaction;
  if ASQL <> '' then
    Result.SQL.Text := ASQL;
end;

function TDatabaseManager.ExecuteScalarInt(const ASQL: string;
  ADefault: Integer): Integer;
var
  Query: TSQLQuery;
begin
  Result := ADefault;
  FLastError := '';

  if not GetConnected then
  begin
    FLastError := 'Database is not connected.';
    Exit;
  end;

  Query := CreateQuery(ASQL);
  try
    try
      Query.Open;
      if (not Query.EOF) and (Query.FieldCount > 0) and (not Query.Fields[0].IsNull) then
        Result := Query.Fields[0].AsInteger;
      Query.Close;
    except
      on E: Exception do
      begin
        FLastError := 'Scalar int query error: ' + E.Message;
        Result := ADefault;
      end;
    end;
  finally
    Query.Free;
  end;
end;

function TDatabaseManager.ExecuteScalarStr(const ASQL: string;
  const ADefault: string): string;
var
  Query: TSQLQuery;
begin
  Result := ADefault;
  FLastError := '';

  if not GetConnected then
  begin
    FLastError := 'Database is not connected.';
    Exit;
  end;

  Query := CreateQuery(ASQL);
  try
    try
      Query.Open;
      if (not Query.EOF) and (Query.FieldCount > 0) and (not Query.Fields[0].IsNull) then
        Result := Query.Fields[0].AsString;
      Query.Close;
    except
      on E: Exception do
      begin
        FLastError := 'Scalar string query error: ' + E.Message;
        Result := ADefault;
      end;
    end;
  finally
    Query.Free;
  end;
end;

function TDatabaseManager.GetLastInsertRowID: Int64;
var
  Query: TSQLQuery;
begin
  Result := 0;
  if not GetConnected then
    Exit;

  Query := CreateQuery('SELECT last_insert_rowid();');
  try
    try
      Query.Open;
      if (not Query.EOF) and (Query.FieldCount > 0) and (not Query.Fields[0].IsNull) then
        Result := Query.Fields[0].AsLargeInt;
      Query.Close;
    except
      on E: Exception do
      begin
        FLastError := 'Failed retrieving last_insert_rowid: ' + E.Message;
        Result := 0;
      end;
    end;
  finally
    Query.Free;
  end;
end;

function TDatabaseManager.BeginTransaction: Boolean;
begin
  Result := False;
  FLastError := '';

  if not GetConnected then
  begin
    FLastError := 'Database is not connected.';
    Exit;
  end;

  if FInExplicitTransaction then
    Exit(True);

  try
    if not FTransaction.Active then
      FTransaction.StartTransaction;
    FInExplicitTransaction := True;
    Result := True;
  except
    on E: Exception do
    begin
      FLastError := 'Failed to start transaction: ' + E.Message;
      FInExplicitTransaction := False;
      Result := False;
    end;
  end;
end;

function TDatabaseManager.CommitTransaction: Boolean;
begin
  Result := False;
  FLastError := '';

  if not GetConnected then
  begin
    FLastError := 'Database is not connected.';
    Exit;
  end;

  try
    if FTransaction.Active then
      FTransaction.Commit;
    FInExplicitTransaction := False;
    Result := True;
  except
    on E: Exception do
    begin
      FLastError := 'Failed to commit transaction: ' + E.Message;
      try
        if FTransaction.Active then
          FTransaction.Rollback;
      except
      end;
      FInExplicitTransaction := False;
      Result := False;
    end;
  end;
end;

procedure TDatabaseManager.RollbackTransaction;
begin
  if not GetConnected then
  begin
    FInExplicitTransaction := False;
    Exit;
  end;

  try
    if FTransaction.Active then
      FTransaction.Rollback;
  except
  end;
  FInExplicitTransaction := False;
end;

function TDatabaseManager.InTransaction: Boolean;
begin
  Result := FInExplicitTransaction and (FTransaction <> nil) and FTransaction.Active;
end;

function TDatabaseManager.TableExists(const ATableName: string): Boolean;
var
  Query: TSQLQuery;
begin
  Result := False;
  FLastError := '';

  if (not GetConnected) or (Trim(ATableName) = '') then
    Exit;

  Query := CreateQuery(
    'SELECT COUNT(1) FROM sqlite_master WHERE type = ''table'' AND name = :name;'
  );
  try
    try
      Query.ParamByName('name').AsString := ATableName;
      Query.Open;
      if (not Query.EOF) and (Query.FieldCount > 0) then
        Result := Query.Fields[0].AsInteger > 0;
      Query.Close;
    except
      on E: Exception do
      begin
        FLastError := 'TableExists check failed: ' + E.Message;
        Result := False;
      end;
    end;
  finally
    Query.Free;
  end;
end;

function TDatabaseManager.HasSavedGame: Boolean;
begin
  Result := False;
  if not GetConnected then
    Exit;
  if not TableExists('game_state') then
    Exit;
  Result := ExecuteScalarInt('SELECT COUNT(1) FROM game_state WHERE id = 1;', 0) > 0;
end;

function TDatabaseManager.ClearAllGameData: Boolean;
const
  TABLES_TO_CLEAR: array[0..14] of string = (
    'turn_history',
    'senate_votes',
    'senate_resolutions',
    'telemetry_reports',
    'shipyard_queue',
    'fleet_ships',
    'fleets',
    'ship_blueprints',
    'governors',
    'relay_nodes',
    'subspace_lanes',
    'star_systems',
    'faction_techs',
    'factions',
    'game_state'
  );
var
  I: Integer;
  StartedLocalTx: Boolean;
begin
  Result := False;
  FLastError := '';

  if not GetConnected then
  begin
    FLastError := 'Database is not connected.';
    Exit;
  end;

  StartedLocalTx := False;
  try
    if not FInExplicitTransaction then
    begin
      if not BeginTransaction then
        Exit(False);
      StartedLocalTx := True;
    end;

    for I := Low(TABLES_TO_CLEAR) to High(TABLES_TO_CLEAR) do
    begin
      if TableExists(TABLES_TO_CLEAR[I]) then
        FConnection.ExecuteDirect('DELETE FROM ' + TABLES_TO_CLEAR[I] + ';');
    end;

    if TableExists('sqlite_sequence') then
      FConnection.ExecuteDirect('DELETE FROM sqlite_sequence;');

    if StartedLocalTx then
    begin
      if not CommitTransaction then
        Exit(False);
    end;

    Result := True;
  except
    on E: Exception do
    begin
      FLastError := 'Failed clearing game data: ' + E.Message;
      if StartedLocalTx then
        RollbackTransaction;
      Result := False;
    end;
  end;
end;

function TDatabaseManager.VacuumDatabase: Boolean;
begin
  Result := False;
  FLastError := '';

  if not GetConnected then
  begin
    FLastError := 'Database is not connected.';
    Exit;
  end;

  if FInExplicitTransaction then
  begin
    FLastError := 'Cannot run VACUUM inside an active transaction.';
    Exit;
  end;

  try
    if FTransaction.Active then
      FTransaction.Commit;
    FConnection.ExecuteDirect('VACUUM;');
    if FTransaction.Active then
      FTransaction.Commit;
    Result := True;
  except
    on E: Exception do
    begin
      FLastError := 'VACUUM failed: ' + E.Message;
      if FTransaction.Active then
        FTransaction.Rollback;
      Result := False;
    end;
  end;
end;

end.


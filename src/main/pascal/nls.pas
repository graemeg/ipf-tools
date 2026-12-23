unit nls;

interface

uses
  SysUtils, Generics.Collections, Streams, util;

type
  // Port of nls.hpp/cpp. Holds the entity table (&name. -> character)
  // and the NLS text values (Note/Caution/Warning headings etc.).
  // Built-in defaults mirror helper/en_US.nls so a document can be
  // compiled without resource files; LoadEntityFile/LoadNlsFile
  // override them when files are present.
  TNls = class
  private
    FEntities: TDictionary<string, string>;
    FNote: string;
    FCaution: string;
    FWarning: string;
    FReference: string;
    FolChars: string;
    function LoadTextFile(const APath: string): string;
  public
    constructor Create;
    // Raises Exception when the key is not in the entity table.
    function EntityChar(const AKey: string): string;
    function TryEntityChar(const AKey: string; var AChar: string): Boolean;
    procedure LoadEntityFile(const APath: string);
    procedure LoadNlsFile(const APath: string);
    function NoteText: string;
    function CautionText: string;
    function WarningText: string;
    function ReferenceText: string;
    function OLChars: string;
  end;

implementation

constructor TNls.Create;
begin
  inherited Create();
  FEntities := TDictionary<string, string>.Create();
  FNote := 'Note&colon.';
  FCaution := 'CAUTION&colon.';
  FWarning := 'Warning&colon.';
  FReference := 'Reference';
  FolChars := 'abcdefghijklmnopqrstuvwxyz';
end;

function TNls.LoadTextFile(const APath: string): string;
var
  Reader: TStreamReader;
begin
  Reader := TStreamReader.Create(TFileInputStream.Create(APath));
  try
    Result := Reader.ReadAll();
  finally
    Reader.Free();
  end;
end;

function TNls.EntityChar(const AKey: string): string;
begin
  if not TryEntityChar(AKey, Result) then
    raise Exception.Create('Unknown entity: ' + AKey);
end;

function TNls.TryEntityChar(const AKey: string; var AChar: string): Boolean;
begin
  Result := FEntities.TryGetValue(AKey, AChar);
end;

procedure TNls.LoadEntityFile(const APath: string);
var
  Content: string;
  Start: Int;
  LineEnd: Int;
  Line: string;
begin
  Content := LoadTextFile(APath);
  Start := 0;
  while Start < Length(Content) do
  begin
    LineEnd := Pos(#10, Copy(Content, Start, Length(Content) - Start));
    if LineEnd < 0 then
      LineEnd := Length(Content) - Start
    else
      LineEnd := Start + LineEnd;
    Line := Trim(Copy(Content, Start, LineEnd - Start));
    if (Line <> '') and (Length(Line) > 1) then
      FEntities.Items[Copy(Line, 1, Length(Line) - 1)] := Copy(Line, 0, 1);
    Start := LineEnd + 1;
  end;
end;

procedure TNls.LoadNlsFile(const APath: string);
var
  Content: string;
  Start: Int;
  LineEnd: Int;
  Line: string;
  Eq: Int;
  Key: string;
  Value: string;
begin
  Content := LoadTextFile(APath);
  Start := 0;
  while Start < Length(Content) do
  begin
    LineEnd := Pos(#10, Copy(Content, Start, Length(Content) - Start));
    if LineEnd < 0 then
      LineEnd := Length(Content) - Start
    else
      LineEnd := Start + LineEnd;
    Line := Trim(Copy(Content, Start, LineEnd - Start));
    if (Line <> '') and (OrdAt(Line, 0) <> Ord('#')) then
    begin
      Eq := Pos('=', Line);
      if Eq >= 0 then
      begin
        Key := Trim(Copy(Line, 0, Eq));
        Value := KillQuotes(Trim(Copy(Line, Eq + 1, Length(Line) - Eq - 1)));
        if Key = 'Note' then
          FNote := Value
        else if Key = 'Caution' then
          FCaution := Value
        else if Key = 'Warning' then
          FWarning := Value
        else if Key = 'Reference' then
          FReference := Value
        else if Key = 'olChars' then
          FolChars := Value;
      end;
    end;
    Start := LineEnd + 1;
  end;
end;

function TNls.NoteText: string;
begin
  Result := FNote;
end;

function TNls.CautionText: string;
begin
  Result := FCaution;
end;

function TNls.WarningText: string;
begin
  Result := FWarning;
end;

function TNls.ReferenceText: string;
begin
  Result := FReference;
end;

function TNls.OLChars: string;
begin
  Result := FolChars;
end;

end.

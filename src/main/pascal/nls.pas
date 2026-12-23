unit nls;

interface

uses
  SysUtils, Generics.Collections, Streams, util, outbuffer;

type
  TBits32 = array[0..31] of Byte;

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
    FBytes: UInt32;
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
    // Writes the SBCS NLS table (CountryDef + TEXT/GRAPHIC grammar
    // defs, 84 bytes) at the current position; returns its offset.
    // DBCS grammar defs are out of scope for this SBCS-only port.
    function Write(AOut: TOutBuffer): UInt32;
    // Number of bytes written by the last Write call.
    function ByteLength: UInt32;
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

procedure WriteSbcsGrammarDef(AOut: TOutBuffer; AType: Byte;
  const ABits: TBits32);
var
  I: Int;
begin
  AOut.PutWord(36);
  AOut.PutByte(AType);
  AOut.PutByte(0);
  for I := 0 to 31 do
    AOut.PutByte(ABits[I]);
end;

function TNls.Write(AOut: TOutBuffer): UInt32;
var
  TextBits: TBits32;
  GraphicBits: TBits32;
begin
  // Default grammar bit tables, from Nls::SbcsGrammarDef::
  // setDefaultBits: TEXT (defbits[0]) then GRAPHIC (defbits[1]).
  TextBits[0] := $00; TextBits[1] := $00; TextBits[2] := $00;
  TextBits[3] := $00; TextBits[4] := $00; TextBits[5] := $00;
  TextBits[6] := $FF; TextBits[7] := $C0; TextBits[8] := $7F;
  TextBits[9] := $FF; TextBits[10] := $FF; TextBits[11] := $E0;
  TextBits[12] := $7F; TextBits[13] := $FF; TextBits[14] := $FF;
  TextBits[15] := $E0;
  GraphicBits[0] := $7F; GraphicBits[1] := $FF; GraphicBits[2] := $FF;
  GraphicBits[3] := $FF; GraphicBits[16] := $FF; GraphicBits[17] := $FF;
  GraphicBits[18] := $FF; GraphicBits[19] := $FF; GraphicBits[20] := $FF;
  GraphicBits[21] := $FF; GraphicBits[22] := $FF; GraphicBits[23] := $FF;
  GraphicBits[24] := $FF; GraphicBits[25] := $FF; GraphicBits[26] := $FF;
  GraphicBits[27] := $FF; GraphicBits[28] := $FF; GraphicBits[29] := $FF;
  GraphicBits[30] := $FF; GraphicBits[31] := $FF;
  Result := UInt32(AOut.Position());
  // CountryDef (defaults, as in CountryDef's constructor: no
  // nlsconf.txt is consulted in this port).
  AOut.PutWord(12);
  AOut.PutByte(0);   // type CONTROL
  AOut.PutByte(0);   // format
  AOut.PutWord(256); // value
  AOut.PutWord(1);   // country
  AOut.PutWord(850); // code page
  AOut.PutWord(0);   // reserved
  WriteSbcsGrammarDef(AOut, 1, TextBits);    // type TEXT
  WriteSbcsGrammarDef(AOut, 2, GraphicBits); // type GRAPHIC
  FBytes := UInt32(AOut.Position()) - Result;
end;

function TNls.ByteLength: UInt32;
begin
  Result := FBytes;
end;

end.

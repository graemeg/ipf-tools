{
  wipfc — IPF compiler (Object Pascal port of Open Watcom wipfc)
  SPDX-License-Identifier: BSD-3-Clause

  Port of gdict.hpp / gdict.cpp and gdword.hpp / gdword.cpp: the global
  dictionary of words interned from the document. Words are kept sorted
  case-insensitively (case-sensitive tie-break, as in
  GlobalDictionaryWord::operator<), indexed by Convert after parsing,
  and written as length-prefixed strings (length byte includes itself,
  truncated to at most 254 text bytes). FTS page tracking is deferred.
}

unit gdict;

interface

uses
  SysUtils, Generics.Collections, outbuffer;

type
  TGDictWord = class
  public
    Text: string;
    Index: UInt16;
    constructor Create(const AText: string);
    // Negative when Self sorts before Other: case-insensitive first,
    // then case-sensitive, mirroring wstricmp + wcscmp.
    function CompareTo(const Other: TGDictWord): Int;
    function CompareTextTo(const AText: string): Int;
    // Writes length byte (text bytes + 1, truncated to 255 total) then
    // the text. Returns the length byte written.
    function WriteWord(AOut: TOutBuffer): UInt32;
  end;

  TGlobalDictionary = class
  private
    FWords: TList<TGDictWord>;
    FBytes: UInt32;
    function FindPosition(const AText: string): Int;
  public
    constructor Create;
    // Inserts AText in sorted order; returns the existing word when an
    // exact duplicate is already present.
    function Insert(const AText: string): TGDictWord;
    // Assigns indexes 0..Count-1 in sorted order. Call after parsing,
    // before local dictionary construction.
    procedure Convert(APageCount: Int);
    function FindIndex(const AText: string): UInt16;
    function FindWord(const AText: string): TGDictWord;
    function WordAt(I: Int): TGDictWord;
    function Size: Int;
    function Length: UInt32;
    // Writes all words in sorted order; returns the start position.
    function Write(AOut: TOutBuffer): UInt32;
  end;

implementation

constructor TGDictWord.Create(const AText: string);
begin
  inherited Create();
  Text := AText;
  Index := 0;
end;

function TGDictWord.CompareTextTo(const AText: string): Int;
begin
  Result := CompareText(Text, AText);
  if Result = 0 then
    Result := CompareStr(Text, AText);
end;

function TGDictWord.CompareTo(const Other: TGDictWord): Int;
begin
  Result := CompareTextTo(Other.Text);
end;

function TGDictWord.WriteWord(AOut: TOutBuffer): UInt32;
var
  TextLen: Int;
begin
  TextLen := Length(Text);
  if TextLen > 254 then
    TextLen := 254;
  Result := UInt32(TextLen + 1);
  AOut.PutByte(Byte(Result));
  if TextLen > 0 then
    AOut.PutString(Copy(Text, 0, TextLen));
end;

constructor TGlobalDictionary.Create;
begin
  inherited Create();
  FWords := TList<TGDictWord>.Create;
  FBytes := 0;
end;

function TGlobalDictionary.FindPosition(const AText: string): Int;
var
  Lo: Int;
  Hi: Int;
  Mid: Int;
  Cmp: Int;
begin
  Lo := 0;
  Hi := FWords.Count - 1;
  Result := FWords.Count;
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) div 2;
    Cmp := FWords.Items[Mid].CompareTextTo(AText);
    if Cmp = 0 then
      Exit(Mid)
    else if Cmp < 0 then
      Lo := Mid + 1
    else
    begin
      Hi := Mid - 1;
      Result := Mid;
    end;
  end;
end;

function TGlobalDictionary.Insert(const AText: string): TGDictWord;
var
  Pos: Int;
  Probe: TGDictWord;
begin
  Pos := FindPosition(AText);
  if (Pos < FWords.Count) and (FWords.Items[Pos].Text = AText) then
    Exit(FWords.Items[Pos]);
  Probe := TGDictWord.Create(AText);
  FWords.Insert(Pos, Probe);
  Result := Probe;
end;

procedure TGlobalDictionary.Convert(APageCount: Int);
var
  I: Int;
begin
  for I := 0 to FWords.Count - 1 do
    FWords.Items[I].Index := UInt16(I);
end;

function TGlobalDictionary.FindWord(const AText: string): TGDictWord;
var
  Pos: Int;
begin
  Pos := FindPosition(AText);
  if (Pos < FWords.Count) and (FWords.Items[Pos].Text = AText) then
    Result := FWords.Items[Pos]
  else
    Result := nil;
end;

function TGlobalDictionary.FindIndex(const AText: string): UInt16;
var
  W: TGDictWord;
begin
  W := FindWord(AText);
  if W = nil then
    raise Exception.Create('TGlobalDictionary: word not found: ' + AText);
  Result := W.Index;
end;

function TGlobalDictionary.WordAt(I: Int): TGDictWord;
begin
  Result := FWords.Items[I];
end;

function TGlobalDictionary.Size: Int;
begin
  Result := FWords.Count;
end;

function TGlobalDictionary.Length: UInt32;
begin
  Result := FBytes;
end;

function TGlobalDictionary.Write(AOut: TOutBuffer): UInt32;
var
  I: Int;
begin
  Result := UInt32(AOut.Position());
  for I := 0 to FWords.Count - 1 do
    FBytes := FBytes + FWords.Items[I].WriteWord(AOut);
end;

end.

{
  wipfc — IPF compiler (Object Pascal port of Open Watcom wipfc)
  SPDX-License-Identifier: BSD-3-Clause

  Port of fnt.hpp / fnt.cpp / fntcol.hpp / fntcol.cpp: the font
  collection (at most 14 entries, deduplicated on add).

  Storage uses parallel primitive lists: a TList<T> over a class or
  managed-string record type misbehaves in this Blaise build (heap
  corruption on Create when other allocations precede it).
}

unit fonts;

interface

uses
  SysUtils, Generics.Collections, outbuffer, codepage;

type
  TFontCollection = class
  private
    FNames: TList<string>;
    FHeights: TList<UInt16>;
    FWidths: TList<UInt16>;
    FCodePages: TList<UInt16>;
    FConverter: TCodePage;
    function ConvertText(const S: string): string;
  public
    constructor Create;
    procedure SetConverter(AConverter: TCodePage);
    // Returns the index of the font in the list (existing or new);
    // False when the 14-font limit is reached.
    function Add(const AFaceName: string; AHeight, AWidth,
      ACodePage: UInt16; var AIndex: Byte): Boolean;
    function Count: Int;
    // Writes all entries; returns the starting offset.
    function Write(AOut: TOutBuffer): UInt32;
  end;

implementation

constructor TFontCollection.Create;
begin
  inherited Create();
  FNames := TList<string>.Create();
  FHeights := TList<UInt16>.Create();
  FWidths := TList<UInt16>.Create();
  FCodePages := TList<UInt16>.Create();
end;

function TFontCollection.Add(const AFaceName: string; AHeight, AWidth,
  ACodePage: UInt16; var AIndex: Byte): Boolean;
var
  I: Int;
begin
  for I := 0 to FNames.Count - 1 do
  begin
    if (FNames.Items[I] = AFaceName) and (FHeights.Items[I] = AHeight) and
       (FWidths.Items[I] = AWidth) and (FCodePages.Items[I] = ACodePage) then
    begin
      AIndex := Byte(I);
      Exit(True);
    end;
  end;
  if FNames.Count >= 14 then
    Exit(False);
  FNames.Add(AFaceName);
  FHeights.Add(AHeight);
  FWidths.Add(AWidth);
  FCodePages.Add(ACodePage);
  AIndex := Byte(FNames.Count - 1);
  Result := True;
end;

function TFontCollection.Count: Int;
begin
  Result := FNames.Count;
end;

// FontEntry::write: 33-byte NUL-padded face name, height, width,
// codepage (height before width, as in the C++).
procedure TFontCollection.SetConverter(AConverter: TCodePage);
begin
  FConverter := AConverter;
end;

function TFontCollection.ConvertText(const S: string): string;
begin
  if FConverter <> nil then
    Result := FConverter.Convert(S)
  else
    Result := S;
end;

function TFontCollection.Write(AOut: TOutBuffer): UInt32;
var
  I: Int;
  Name: string;
begin
  Result := UInt32(AOut.Position());
  for I := 0 to FNames.Count - 1 do
  begin
    Name := ConvertText(FNames.Items[I]);
    if FConverter <> nil then
      Name := FConverter.TruncateEncoded(Name, 32)
    else if Length(Name) > 32 then
      Name := Copy(Name, 0, 32);
    AOut.PutString(Name);
    AOut.PutZeros(33 - Length(Name));
    AOut.PutWord(FHeights.Items[I]);
    AOut.PutWord(FWidths.Items[I]);
    AOut.PutWord(FCodePages.Items[I]);
  end;
end;

end.

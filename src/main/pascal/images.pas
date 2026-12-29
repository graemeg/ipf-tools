{
  infwright — INF/HLP help compiler (Object Pascal port of Open Watcom wipfc)
  SPDX-License-Identifier: BSD-3-Clause

  PNG / WebP image support for v3 (Unicode) output: header-only
  size detection and the 'iM' image record. Pixel data is never
  decoded; the original file bytes are embedded verbatim.
}

unit images;

interface

uses
  SysUtils, outbuffer;

type
  TImageFormat = (ifUnknown, ifBmp, ifPng, ifWebP);

// Detects the format from the file's magic bytes, not its extension.
function DetectImageFormat(const AData: string): TImageFormat;
// Reads pixel dimensions from the header chunks; False if the header
// is missing, short or malformed. No pixel data is decoded.
function ReadPngSize(const AData: string; var AWidth, AHeight: UInt32): Boolean;
function ReadWebPSize(const AData: string; var AWidth, AHeight: UInt32): Boolean;
// Writes the v3 'iM' record; returns its offset within AOut.
function WriteImageRecord(AOut: TOutBuffer; AFormat: TImageFormat;
  AWidth, AHeight: UInt16; const AData: string): UInt32;

implementation

function PngBe32(const AData: string; APos: Int): UInt32;
begin
  Result := (UInt32(OrdAt(AData, APos)) shl 24) or
            (UInt32(OrdAt(AData, APos + 1)) shl 16) or
            (UInt32(OrdAt(AData, APos + 2)) shl 8) or
            UInt32(OrdAt(AData, APos + 3));
end;

function WebPLe16(const AData: string; APos: Int): UInt32;
begin
  Result := UInt32(OrdAt(AData, APos)) or
            (UInt32(OrdAt(AData, APos + 1)) shl 8);
end;

function WebPLe24(const AData: string; APos: Int): UInt32;
begin
  Result := UInt32(OrdAt(AData, APos)) or
            (UInt32(OrdAt(AData, APos + 1)) shl 8) or
            (UInt32(OrdAt(AData, APos + 2)) shl 16);
end;

function DetectImageFormat(const AData: string): TImageFormat;
begin
  if (Length(AData) >= 2) and (OrdAt(AData, 0) = Ord('B')) and
     (OrdAt(AData, 1) = Ord('M')) then
    Result := ifBmp
  else if (Length(AData) >= 8) and (OrdAt(AData, 0) = $89) and
     (OrdAt(AData, 1) = Ord('P')) and (OrdAt(AData, 2) = Ord('N')) and
     (OrdAt(AData, 3) = Ord('G')) and (OrdAt(AData, 4) = 13) and
     (OrdAt(AData, 5) = 10) and (OrdAt(AData, 6) = 26) and
     (OrdAt(AData, 7) = 10) then
    Result := ifPng
  else if (Length(AData) >= 12) and (Copy(AData, 0, 4) = 'RIFF') and
     (Copy(AData, 8, 4) = 'WEBP') then
    Result := ifWebP
  else
    Result := ifUnknown;
end;

function ReadPngSize(const AData: string; var AWidth, AHeight: UInt32): Boolean;
begin
  Result := (Length(AData) >= 24) and (Copy(AData, 12, 4) = 'IHDR');
  if Result then
  begin
    AWidth := PngBe32(AData, 16);
    AHeight := PngBe32(AData, 20);
    Result := (AWidth > 0) and (AHeight > 0);
  end;
end;

function ReadWebPSize(const AData: string; var AWidth, AHeight: UInt32): Boolean;
begin
  Result := False;
  if Length(AData) < 20 then
    Exit;
  if not ((Copy(AData, 0, 4) = 'RIFF') and (Copy(AData, 8, 4) = 'WEBP')) then
    Exit;
  if Copy(AData, 12, 4) = 'VP8 ' then
  begin
    if Length(AData) < 30 then
      Exit;
    if not ((OrdAt(AData, 23) = $9D) and (OrdAt(AData, 24) = $01) and
            (OrdAt(AData, 25) = $2A)) then
      Exit;
    AWidth := WebPLe16(AData, 26) and $3FFF;
    AHeight := WebPLe16(AData, 28) and $3FFF;
    Result := (AWidth > 0) and (AHeight > 0);
  end
  else if Copy(AData, 12, 4) = 'VP8L' then
  begin
    if Length(AData) < 25 then
      Exit;
    if OrdAt(AData, 20) <> $2F then
      Exit;
    AWidth := 1 + (OrdAt(AData, 21) or ((OrdAt(AData, 22) and $3F) shl 8));
    AHeight := 1 + ((OrdAt(AData, 22) shr 6) or (OrdAt(AData, 23) shl 2) or
                    ((OrdAt(AData, 24) and $0F) shl 10));
    Result := True;
  end
  else if Copy(AData, 12, 4) = 'VP8X' then
  begin
    if Length(AData) < 30 then
      Exit;
    AWidth := WebPLe24(AData, 24) + 1;
    AHeight := WebPLe24(AData, 27) + 1;
    Result := True;
  end;
end;

function WriteImageRecord(AOut: TOutBuffer; AFormat: TImageFormat;
  AWidth, AHeight: UInt16; const AData: string): UInt32;
begin
  Result := UInt32(AOut.Position());
  AOut.PutByte(Ord('i'));
  AOut.PutByte(Ord('M'));
  if AFormat = ifPng then
    AOut.PutByte(1)
  else
    AOut.PutByte(2);
  AOut.PutByte(0);                         // reserved
  AOut.PutDWord(UInt32(Length(AData)));
  AOut.PutWord(AWidth);
  AOut.PutWord(AHeight);
  AOut.PutString(AData);
end;

end.

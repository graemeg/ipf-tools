{
  infwright — INF/HLP help compiler (Object Pascal port of Open Watcom wipfc)
  SPDX-License-Identifier: Watcom-1.0

  Portions Copyright (c) 2009-2026 The Open Watcom Contributors.  All Rights Reserved.
  Copyright (c) 2026 The infwright contributors.

  This file contains Original Code and/or Modifications of Original Code as
  defined in and that are subject to the Sybase Open Watcom Public License
  version 1.0 (the 'License').  You may not use this file except in compliance
  with the License.  BY USING THIS FILE YOU AGREE TO ALL TERMS AND CONDITIONS OF
  THE LICENSE.  A copy of the License is provided with the Original Code and
  Modifications (see LICENSE-OWPL.txt), and is also available at
  www.sybase.com/developer/opensource.

  The Original Code and all software distributed under the License are
  distributed on an 'AS IS' basis, WITHOUT WARRANTY OF ANY KIND, EITHER EXPRESS
  OR IMPLIED, AND SYBASE AND ALL CONTRIBUTORS HEREBY DISCLAIM ALL SUCH
  WARRANTIES, INCLUDING WITHOUT LIMITATION, ANY WARRANTIES OF MERCHANTABILITY,
  FITNESS FOR A PARTICULAR PURPOSE, QUIET ENJOYMENT OR NON-INFRINGEMENT.  Please
  see the License for the specific language governing rights and limitations
  under the License.

  This file is a translation to Object Pascal (Blaise) of, and was changed
  from, the Open Watcom wipfc C++ sources (bld/wipfc/cpp). Changed 2026.

  Port of bitmap.hpp / bitmap.cpp: converts a BMP file (Win16
  BITMAPCOREHEADER, Win32 BITMAPINFOHEADER, or OS/2 2.x header)
  into the IPF image record — the file header normalized to a
  16-bit info header, RGB palette triples, dataSize/blockSize,
  then LZW-compressed blocks of the dword-padded pixel rows.
  The 'BM' signature is written as 'bM', as in the original.
}

unit bitmap;

interface

uses
  SysUtils, Generics.Collections, outbuffer, btmpblk;

type
  TBitmap = class
  private
    FType: array[0..1] of Byte;
    FSize: UInt32;
    FXHotspot: UInt32;
    FYHotspot: UInt32;
    FBitsOffset: UInt32;
    FBmihSize: UInt32;
    FWidth: UInt16;
    FHeight: UInt16;
    FPlanes: UInt16;
    FBitsPerPixel: UInt16;
    FRgb: TList<Byte>; // palette triples (blue, green, red)
    FBytesPerRow: UInt32;
    FDataSize: UInt32;
    FBlockSize: UInt16;
    FBlocks: TList<TBitmapBlock>;
    procedure ReadHeader16(const AData: string; var APos: Int);
    procedure ReadHeaderW32(const AData: string; var APos: Int);
    procedure ReadHeaderOS2(const AData: string; var APos: Int);
    procedure FindBlockSize(AWidth, AHeight, ABitsPerPixel: Int);
    function ReadWord(const AData: string; var APos: Int): UInt16;
    function ReadDWord(const AData: string; var APos: Int): UInt32;
    function ReadByte(const AData: string; var APos: Int): Byte;
  public
    constructor CreateFromData(const AData: string);
    function Width: UInt16;
    function Height: UInt16;
    function BitsPerPixel: UInt16;
    function Write(AOut: TOutBuffer): UInt32;
  end;

implementation

const
  Header16Size = 12;   // file bmihSize value (8-byte header + size field)
  HeaderW32Size = 40;  // file bmihSize value (36-byte header + size field)
  HeaderOS2Size = 64;  // file bmihSize value (60-byte header + size field)
  Info16Bytes = 8;     // BitmapInfoHeader16::SIZE
  W32InfoBytes = 40;   // BitmapInfoHeaderWin32::SIZE
  OS2InfoBytes = 64;   // BitmapInfoHeaderOS22x::SIZE
  FileHeaderBytes = 18;

function TBitmap.ReadByte(const AData: string; var APos: Int): Byte;
begin
  if APos >= Length(AData) then
    raise Exception.Create('TBitmap: truncated file');
  Result := Byte(OrdAt(AData, APos));
  Inc(APos);
end;

function TBitmap.ReadWord(const AData: string; var APos: Int): UInt16;
begin
  Result := UInt16(ReadByte(AData, APos)) or
            UInt16(ReadByte(AData, APos) shl 8);
end;

function TBitmap.ReadDWord(const AData: string; var APos: Int): UInt32;
begin
  Result := UInt32(ReadWord(AData, APos)) or
            (UInt32(ReadWord(AData, APos)) shl 16);
end;

constructor TBitmap.CreateFromData(const AData: string);
var
  Pos: Int;
  PixelStart: Int;
  PixelCount: Int;
  Consumed: Int;
  Remaining: string;
begin
  inherited Create();
  FRgb := TList<Byte>.Create();
  FBlocks := TList<TBitmapBlock>.Create();
  FDataSize := 2; // sizeof(word), as in the C++ constructor
  Pos := 0;
  FType[0] := ReadByte(AData, Pos);
  FType[1] := ReadByte(AData, Pos);
  if (FType[0] <> Ord('B')) or (FType[1] <> Ord('M')) then
    raise Exception.Create('TBitmap: bad file format (signature)');
  FType[0] := Ord('b');
  FSize := ReadDWord(AData, Pos);
  FXHotspot := ReadWord(AData, Pos); // sword in the C++ header
  FYHotspot := ReadWord(AData, Pos);
  FBitsOffset := ReadDWord(AData, Pos);
  FBmihSize := ReadDWord(AData, Pos);
  if FBmihSize = Header16Size then
    ReadHeader16(AData, Pos)
  else if FBmihSize = HeaderW32Size then
    ReadHeaderW32(AData, Pos)
  else if FBmihSize = HeaderOS2Size then
    ReadHeaderOS2(AData, Pos)
  else
    raise Exception.Create('TBitmap: bad file format (header size)');
  FindBlockSize(FWidth, FHeight, FBitsPerPixel);
  // Pixel data follows the palette in the file, wherever the
  // (possibly rewritten) bitsOffset points in the output record.
  PixelStart := Pos;
  PixelCount := Int(FBytesPerRow) * Int(FHeight);
  if PixelStart + PixelCount > Length(AData) then
    raise Exception.Create('TBitmap: truncated pixel data');
  Remaining := Copy(AData, PixelStart, PixelCount);
  while Length(Remaining) > 0 do
  begin
    FBlocks.Add(TBitmapBlock.Create(FBlockSize, 2));
    Consumed := FBlocks.Items[FBlocks.Count - 1].Compress(Remaining);
    Remaining := Copy(Remaining, Consumed, Length(Remaining) - Consumed);
    FDataSize := FDataSize + FBlocks.Items[FBlocks.Count - 1].TotalSize();
  end;
end;

procedure TBitmap.ReadHeader16(const AData: string; var APos: Int);
var
  I: Int;
  Count: Int;
begin
  FWidth := ReadWord(AData, APos);
  FHeight := ReadWord(AData, APos);
  FPlanes := ReadWord(AData, APos);
  FBitsPerPixel := ReadWord(AData, APos);
  if FBitsPerPixel <= 8 then
  begin
    Count := 1 shl FBitsPerPixel;
    for I := 0 to Count - 1 do
    begin
      FRgb.Add(ReadByte(AData, APos)); // blue
      FRgb.Add(ReadByte(AData, APos)); // green
      FRgb.Add(ReadByte(AData, APos)); // red
    end;
  end;
end;

procedure TBitmap.ReadHeaderW32(const AData: string; var APos: Int);
var
  Width: UInt32;
  Height: UInt32;
  Compression: UInt32;
  ImageSize: UInt32;
  UsedColors: UInt32;
  I: Int;
  Count: Int;
begin
  Width := ReadDWord(AData, APos);
  Height := ReadDWord(AData, APos);
  FPlanes := ReadWord(AData, APos);
  FBitsPerPixel := ReadWord(AData, APos);
  Compression := ReadDWord(AData, APos);
  ImageSize := ReadDWord(AData, APos);
  ReadDWord(AData, APos); // xResolution
  ReadDWord(AData, APos); // yResolution
  UsedColors := ReadDWord(AData, APos);
  ReadDWord(AData, APos); // importantColors
  FWidth := UInt16(Width);
  FHeight := UInt16(Height);
  FBmihSize := Header16Size;
  Dec(FSize, W32InfoBytes - Info16Bytes);
  Dec(FBitsOffset, W32InfoBytes - Info16Bytes);
  if FBitsPerPixel <= 8 then
  begin
    Count := 1 shl FBitsPerPixel;
    for I := 0 to Count - 1 do
    begin
      FRgb.Add(ReadByte(AData, APos)); // blue
      FRgb.Add(ReadByte(AData, APos)); // green
      FRgb.Add(ReadByte(AData, APos)); // red
      ReadByte(AData, APos); // reserved
    end;
    Dec(FSize, UInt32(Count * (4 - 3)));
    Dec(FBitsOffset, UInt32(Count * (4 - 3)));
  end
  else if Compression = 3 then
  begin
    for I := 0 to 2 do
    begin
      ReadByte(AData, APos);
      ReadByte(AData, APos);
      ReadByte(AData, APos);
      ReadByte(AData, APos);
    end;
    Dec(FSize, 3 * 4);
    Dec(FBitsOffset, 3 * 4);
  end;
end;

procedure TBitmap.ReadHeaderOS2(const AData: string; var APos: Int);
var
  Width: UInt32;
  Height: UInt32;
  Compression: UInt32;
  ImageSize: UInt32;
  UsedColors: UInt32;
  I: Int;
  Count: Int;
begin
  Width := ReadDWord(AData, APos);
  Height := ReadDWord(AData, APos);
  FPlanes := ReadWord(AData, APos);
  FBitsPerPixel := ReadWord(AData, APos);
  Compression := ReadDWord(AData, APos);
  ImageSize := ReadDWord(AData, APos);
  ReadDWord(AData, APos); // xResolution
  ReadDWord(AData, APos); // yResolution
  UsedColors := ReadDWord(AData, APos);
  ReadDWord(AData, APos); // importantColors
  ReadWord(AData, APos); // units
  ReadWord(AData, APos); // reserved
  ReadWord(AData, APos); // recording
  ReadWord(AData, APos); // rendering
  ReadDWord(AData, APos); // size1
  ReadDWord(AData, APos); // size2
  ReadDWord(AData, APos); // colorEncoding
  ReadDWord(AData, APos); // identifier
  FWidth := UInt16(Width);
  FHeight := UInt16(Height);
  FBmihSize := Header16Size;
  Dec(FSize, OS2InfoBytes - Info16Bytes);
  Dec(FBitsOffset, OS2InfoBytes - Info16Bytes);
  if FBitsPerPixel <= 8 then
  begin
    Count := 1 shl FBitsPerPixel;
    if UsedColors <> 0 then
    begin
      for I := 0 to UsedColors - 1 do
      begin
        FRgb.Add(ReadByte(AData, APos)); // blue
        FRgb.Add(ReadByte(AData, APos)); // green
        FRgb.Add(ReadByte(AData, APos)); // red
        ReadByte(AData, APos); // reserved
      end;
      for I := Int(UsedColors) to Count - 1 do
      begin
        FRgb.Add(0);
        FRgb.Add(0);
        FRgb.Add(0);
      end;
    end
    else
    begin
      for I := 0 to Count - 1 do
      begin
        FRgb.Add(ReadByte(AData, APos)); // blue
        FRgb.Add(ReadByte(AData, APos)); // green
        FRgb.Add(ReadByte(AData, APos)); // red
        ReadByte(AData, APos); // reserved
      end;
    end;
    FBitsOffset := UInt32(FileHeaderBytes + Info16Bytes + FRgb.Count);
    FSize := FBitsOffset + ImageSize;
  end
  else if Compression = 3 then
  begin
    for I := 0 to 2 do
    begin
      ReadByte(AData, APos);
      ReadByte(AData, APos);
      ReadByte(AData, APos);
      ReadByte(AData, APos);
    end;
    Dec(FSize, 3 * 4);
    Dec(FBitsOffset, 3 * 4);
  end;
end;

procedure TBitmap.FindBlockSize(AWidth, AHeight, ABitsPerPixel: Int);
var
  TotalSize: UInt32;
  Rows: Int;
begin
  case ABitsPerPixel of
    1:
      begin
        Rows := AWidth div 8;
        if (Rows and 3) <> 0 then
          Rows := (Rows and not 3) + 4;
      end;
    4:
      begin
        Rows := (AWidth + 1) div 2;
        if (Rows and 3) <> 0 then
          Rows := (Rows and not 3) + 4;
      end;
    8:
      begin
        if (AWidth and 3) <> 0 then
          Rows := (AWidth and not 3) + 4
        else
          Rows := AWidth;
      end;
    15, 16:
      begin
        Rows := AWidth * 2;
        if (Rows and 3) <> 0 then
          Rows := (Rows and not 3) + 4;
      end;
    24:
      begin
        Rows := AWidth * 3;
        if (Rows and 3) <> 0 then
          Rows := (Rows and not 3) + 4;
      end;
    32:
      Rows := AWidth * 4;
    else
      raise Exception.Create('TBitmap: bad file format (bits per pixel)');
  end;
  FBytesPerRow := UInt32(Rows);
  TotalSize := FBytesPerRow * UInt32(AHeight);
  if (UInt32($FFFF - 256) div FBytesPerRow) < 1 then
    FBlockSize := UInt16(TotalSize)
  else
    FBlockSize := UInt16(((UInt32($FFFF - 256) div FBytesPerRow) - 1) *
      FBytesPerRow);
  if UInt32(FBlockSize) > TotalSize then
    FBlockSize := UInt16(TotalSize);
end;

function TBitmap.Width: UInt16;
begin
  Result := FWidth;
end;

function TBitmap.Height: UInt16;
begin
  Result := FHeight;
end;

function TBitmap.BitsPerPixel: UInt16;
begin
  Result := FBitsPerPixel;
end;

function TBitmap.Write(AOut: TOutBuffer): UInt32;
var
  I: Int;
begin
  Result := UInt32(AOut.Position());
  AOut.PutByte(FType[0]);
  AOut.PutByte(FType[1]);
  AOut.PutDWord(FSize);
  AOut.PutWord(UInt16(FXHotspot));
  AOut.PutWord(UInt16(FYHotspot));
  AOut.PutDWord(FBitsOffset);
  AOut.PutDWord(FBmihSize);
  AOut.PutWord(FWidth);
  AOut.PutWord(FHeight);
  AOut.PutWord(FPlanes);
  AOut.PutWord(FBitsPerPixel);
  for I := 0 to FRgb.Count - 1 do
    AOut.PutByte(FRgb.Items[I]);
  AOut.PutDWord(FDataSize);
  AOut.PutWord(FBlockSize);
  for I := 0 to FBlocks.Count - 1 do
    FBlocks.Items[I].Write(AOut);
end;

end.

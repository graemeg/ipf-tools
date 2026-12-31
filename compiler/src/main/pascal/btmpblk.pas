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

  Port of btmpblk.hpp / btmpblk.cpp: a (possibly compressed) block
  of bitmap graphics data. Type 2 is the LZW/LZC compressor
  (Nelson/Regan, Dr. Dobb's): 5021-entry hash table, 9..12-bit
  codes, MSB-first bit packing. Type 0 stores the bytes raw.
}

unit btmpblk;

interface

uses
  SysUtils, Generics.Collections, outbuffer;

type
  TBitmapBlock = class
  private
    FBitBuffer: UInt32;
    FBitCount: Int;
    FBitsPerCode: Int;
    FHashingShift: Int;
    FMaxCode: Int;
    FBlockSize: UInt16;
    FSize: UInt16;
    FType: Byte;
    FData: TList<Byte>;
    function MaxVal(AN: Int): Int;
    function FindMatch(const ACode: TList<UInt16>;
      const APrefix: TList<UInt16>; const AAppend: TList<Byte>;
      AHashPrefix: Int; ACharacter: UInt16): Int;
    function OutputCode(ACode: UInt16): UInt16;
    function FlushCode: UInt16;
  public
    constructor Create(ABlockSize: UInt16; AType: Byte);
    // Compresses up to FBlockSize bytes from the start of AData;
    // returns the number of bytes consumed.
    function Compress(const AData: string): Int;
    // 2-byte size field + type byte + data, as written on disk.
    function TotalSize: UInt32;
    procedure Write(AOut: TOutBuffer);
  end;

implementation

const
  InitBits = 9;
  MaxBits = 12;
  TableSize = 5021;
  ClearCode = 256;
  TerminateCode = 257;
  FirstCode = 258;
  Undefined = $FFFF;

constructor TBitmapBlock.Create(ABlockSize: UInt16; AType: Byte);
begin
  inherited Create();
  FBitBuffer := 0;
  FBitCount := 0;
  FBitsPerCode := InitBits;
  FHashingShift := MaxBits - 8;
  FMaxCode := MaxVal(InitBits);
  FBlockSize := ABlockSize;
  FSize := 0;
  FType := AType;
  FData := TList<Byte>.Create();
end;

function TBitmapBlock.MaxVal(AN: Int): Int;
begin
  Result := (1 shl AN) - 1;
end;

function TBitmapBlock.FindMatch(const ACode: TList<UInt16>;
  const APrefix: TList<UInt16>; const AAppend: TList<Byte>;
  AHashPrefix: Int; ACharacter: UInt16): Int;
var
  Index: Int;
  Offset: Int;
begin
  Index := (ACharacter shl FHashingShift) xor AHashPrefix;
  if Index = 0 then
    Offset := 1
  else
    Offset := TableSize - Index;
  repeat
    if ACode.Items[Index] = Undefined then
      Exit(Index);
    if (APrefix.Items[Index] = AHashPrefix) and
       (AAppend.Items[Index] = Byte(ACharacter)) then
      Exit(Index);
    Index := Index - Offset;
    if Index < 0 then
      Index := Index + TableSize;
  until False;
end;

function TBitmapBlock.OutputCode(ACode: UInt16): UInt16;
begin
  Result := 0;
  FBitBuffer := FBitBuffer or (UInt32(ACode) shl
    (32 - FBitsPerCode - FBitCount));
  Inc(FBitCount, FBitsPerCode);
  while FBitCount >= 8 do
  begin
    FData.Add(Byte(FBitBuffer shr 24));
    FBitBuffer := FBitBuffer shl 8;
    Dec(FBitCount, 8);
    Inc(Result);
  end;
end;

function TBitmapBlock.FlushCode: UInt16;
begin
  Result := 0;
  Inc(FBitCount, FBitsPerCode);
  while (FBitCount >= 8) and (FBitBuffer <> 0) do
  begin
    FData.Add(Byte(FBitBuffer shr 24));
    FBitBuffer := FBitBuffer shl 8;
    Dec(FBitCount, 8);
    Inc(Result);
  end;
end;

function TBitmapBlock.Compress(const AData: string): Int;
var
  Code: TList<UInt16>;
  Prefix: TList<UInt16>;
  Append: TList<Byte>;
  I: Int;
  Block: Int;
  BytesIn: Int;
  BytesOut: Int;
  NextCode: UInt16;
  CodeIndex: Int;
  J: Int;
  StringCode: UInt16;
  Character: UInt16;
  NewCompRatio: Int;
begin
  if FType <> 0 then
  begin
    Block := Length(AData);
    if Block > FBlockSize then
      Block := FBlockSize;
    if Block = 0 then
      raise Exception.Create('TBitmapBlock: truncated bitmap data');
    if Block < FBlockSize then
      FBlockSize := UInt16(Block);
    Code := TList<UInt16>.Create();
    Prefix := TList<UInt16>.Create();
    Append := TList<Byte>.Create();
    for I := 0 to TableSize - 1 do
    begin
      Code.Add(Undefined);
      Prefix.Add(0);
      Append.Add(0);
    end;
    BytesIn := 1;
    BytesOut := 0;
    NextCode := FirstCode;
    StringCode := UInt16(OrdAt(AData, 0));
    for I := 1 to Block - 1 do
    begin
      Character := UInt16(OrdAt(AData, I));
      Inc(BytesIn);
      CodeIndex := FindMatch(Code, Prefix, Append, StringCode, Character);
      if Code.Items[CodeIndex] <> Undefined then
        StringCode := Code.Items[CodeIndex]
      else
      begin
        if NextCode <= FMaxCode then
        begin
          Code.Items[CodeIndex] := NextCode;
          Inc(NextCode);
          Prefix.Items[CodeIndex] := StringCode;
          Append.Items[CodeIndex] := Byte(Character);
        end;
        Inc(BytesOut, OutputCode(StringCode));
        StringCode := Character;
        if NextCode > FMaxCode then
        begin
          if FBitsPerCode < MaxBits then
          begin
            Inc(FBitsPerCode);
            FMaxCode := MaxVal(FBitsPerCode);
          end
          else if BytesIn > 0 then
          begin
            NewCompRatio := BytesOut * 100 div BytesIn;
            if NewCompRatio > 0 then
            begin
              Inc(BytesOut, OutputCode(ClearCode));
              FBitsPerCode := InitBits;
              NextCode := FirstCode;
              FMaxCode := MaxVal(InitBits);
              BytesIn := 0;
              BytesOut := 0;
              for J := 0 to TableSize - 1 do
                Code.Items[J] := Undefined;
            end;
          end;
        end;
      end;
    end;
    Inc(BytesOut, OutputCode(StringCode));
    if NextCode = FMaxCode then
      Inc(FBitsPerCode);
    Inc(BytesOut, OutputCode(TerminateCode));
    Inc(BytesOut, FlushCode());
    FSize := UInt16(FData.Count + 1);
  end
  else
  begin
    Block := Length(AData);
    if Block > FBlockSize then
      Block := FBlockSize;
    if Block = 0 then
      raise Exception.Create('TBitmapBlock: truncated bitmap data');
    FData.Clear();
    for I := 0 to Block - 1 do
      FData.Add(Byte(OrdAt(AData, I)));
    FSize := UInt16(Block + 1);
  end;
  Result := Block;
end;

function TBitmapBlock.TotalSize: UInt32;
begin
  Result := UInt32(2 + FData.Count + 1);
end;

procedure TBitmapBlock.Write(AOut: TOutBuffer);
var
  I: Int;
begin
  AOut.PutWord(FSize);
  AOut.PutByte(FType);
  for I := 0 to FData.Count - 1 do
    AOut.PutByte(FData.Items[I]);
end;

end.

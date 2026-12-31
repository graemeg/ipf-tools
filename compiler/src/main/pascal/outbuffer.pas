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

  Little-endian byte writer over an in-memory buffer, mirroring the
  C++ OutFile/DataEncode pair. Writes append at the current position;
  Seek/Patch helpers support the header-rewrite-at-the-end pattern
  used by Document::write.
}

unit outbuffer;

interface

uses
  SysUtils, Streams;

type
  TOutBuffer = class
  private
    FData: string;
    FPos: Int;
    procedure PutRawByte(B: Int);
  public
    constructor Create;
    procedure PutByte(B: Byte);
    procedure PutWord(W: UInt16);
    procedure PutDWord(D: UInt32);
    procedure PutString(const S: string);
    procedure PutZeros(Count: Int);
    function Position: Int;
    function Size: Int;
    procedure Seek(APos: Int);
    procedure PatchByte(APos: Int; B: Byte);
    procedure PatchWord(APos: Int; W: UInt16);
    procedure PatchDWord(APos: Int; D: UInt32);
    function ToString: string; override;
    procedure SaveToFile(const APath: string);
  end;

implementation

constructor TOutBuffer.Create;
begin
  inherited Create();
  FData := '';
  FPos := 0;
end;

procedure TOutBuffer.PutRawByte(B: Int);
begin
  if FPos = Length(FData) then
    FData := FData + Chr(B)
  else
    FData := Copy(FData, 0, FPos) + Chr(B) +
             Copy(FData, FPos + 1, Length(FData) - FPos - 1);
  Inc(FPos);
end;

procedure TOutBuffer.PutByte(B: Byte);
begin
  PutRawByte(Ord(B));
end;

procedure TOutBuffer.PutWord(W: UInt16);
begin
  PutRawByte(Ord(W) and $FF);
  PutRawByte((Ord(W) shr 8) and $FF);
end;

procedure TOutBuffer.PutDWord(D: UInt32);
begin
  PutRawByte(Ord(D) and $FF);
  PutRawByte((Ord(D) shr 8) and $FF);
  PutRawByte((Ord(D) shr 16) and $FF);
  PutRawByte((Ord(D) shr 24) and $FF);
end;

procedure TOutBuffer.PutString(const S: string);
var
  B: Byte;
begin
  for B in S do
    PutRawByte(B);
end;

procedure TOutBuffer.PutZeros(Count: Int);
var
  I: Int;
begin
  for I := 0 to Count - 1 do
    PutRawByte(0);
end;

function TOutBuffer.Position: Int;
begin
  Result := FPos;
end;

function TOutBuffer.Size: Int;
begin
  Result := Length(FData);
end;

procedure TOutBuffer.Seek(APos: Int);
begin
  if (APos < 0) or (APos > Length(FData)) then
    raise Exception.Create('TOutBuffer.Seek out of range: ' + IntToStr(APos));
  FPos := APos;
end;

procedure TOutBuffer.PatchByte(APos: Int; B: Byte);
var
  SavePos: Int;
begin
  SavePos := FPos;
  Seek(APos);
  PutByte(B);
  FPos := SavePos;
end;

procedure TOutBuffer.PatchWord(APos: Int; W: UInt16);
var
  SavePos: Int;
begin
  SavePos := FPos;
  Seek(APos);
  PutWord(W);
  FPos := SavePos;
end;

procedure TOutBuffer.PatchDWord(APos: Int; D: UInt32);
var
  SavePos: Int;
begin
  SavePos := FPos;
  Seek(APos);
  PutDWord(D);
  FPos := SavePos;
end;

function TOutBuffer.ToString: string;
begin
  Result := FData;
end;

procedure TOutBuffer.SaveToFile(const APath: string);
var
  FileOut: TFileOutputStream;
begin
  FileOut := TFileOutputStream.Create(APath, fmCreate);
  try
    if Length(FData) > 0 then
      FileOut.Write(Pointer(FData), Length(FData));
    FileOut.Flush();
  finally
    FileOut.Close();
  end;
end;

end.

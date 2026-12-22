{
  wipfc — IPF compiler (Object Pascal port of Open Watcom wipfc)
  SPDX-License-Identifier: BSD-3-Clause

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

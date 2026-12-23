{
  wipfc — IPF compiler (Object Pascal port of Open Watcom wipfc)
  SPDX-License-Identifier: BSD-3-Clause

  Input abstraction for the lexer, mirroring the C++ IpfData interface
  (get / unget / currentLine / currentCol). Bytes are returned as Int32
  values 0..255, or -1 at end of input. Line and column are 1-based and
  describe the next byte to be read.
}

unit ipfinput;

interface

uses
  SysUtils, Streams;

type
  TIpfInput = class
  public
    { Next byte, or -1 at end of input. }
    function Get: Int32; virtual; abstract;
    { Push back the byte most recently returned by Get. Only one byte
      of pushback is supported, matching the C++ lexer. }
    procedure Unget(AByte: Int32); virtual; abstract;
    function CurrentLine: Int; virtual; abstract;
    function CurrentCol: Int; virtual; abstract;
  end;

  { TIpfInput over an in-memory string. }
  TStringInput = class(TIpfInput)
  private
    FData: string;
    FPos: Int;
    FLine: Int;
    FCol: Int;
    FLastLine: Int;
    FLastCol: Int;
  public
    constructor Create(const AData: string);
    function Get: Int32; override;
    procedure Unget(AByte: Int32); override;
    function CurrentLine: Int; override;
    function CurrentCol: Int; override;
  end;

  { TIpfInput over a file, read fully into memory at creation.
    Raises when the file cannot be opened. }
  TFileInput = class(TStringInput)
  public
    constructor Create(const APath: string);
  end;

implementation

constructor TFileInput.Create(const APath: string);
var
  Reader: TStreamReader;
begin
  Reader := TStreamReader.Create(TFileInputStream.Create(APath));
  try
    inherited Create(Reader.ReadAll());
  finally
    Reader.Free();
  end;
end;

constructor TStringInput.Create(const AData: string);
begin
  inherited Create();
  FData := AData;
  FPos := 0;
  FLine := 1;
  FCol := 1;
  FLastLine := 1;
  FLastCol := 1;
end;

function TStringInput.Get: Int32;
var
  B: Int;
begin
  if FPos >= Length(FData) then
  begin
    Result := -1;
    Exit;
  end;
  FLastLine := FLine;
  FLastCol := FCol;
  B := OrdAt(FData, FPos);
  Inc(FPos);
  if B = 10 then
  begin
    Inc(FLine);
    FCol := 1;
  end
  else
    Inc(FCol);
  Result := B;
end;

procedure TStringInput.Unget(AByte: Int32);
begin
  Dec(FPos);
  FLine := FLastLine;
  FCol := FLastCol;
end;

function TStringInput.CurrentLine: Int;
begin
  Result := FLine;
end;

function TStringInput.CurrentCol: Int;
begin
  Result := FCol;
end;

end.

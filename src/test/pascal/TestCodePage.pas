unit TestCodePage;

interface

uses
  SysUtils, blaise.testing, codepage;

type
  TTestCodePage = class(TTestCase)
  published
    procedure TestIbm850AsciiAndAccents;
    procedure TestIbm850BulletAndUnmappable;
    procedure TestIbm850Decode;
    procedure TestIbm437DecodePrefersPrimary;
    procedure TestIbm943DoubleByte;
    procedure TestIbm943Decode;
    procedure TestIbm943UnmappableSubchar;
    procedure TestUtf8Identity;
    procedure TestUnknownConverterRaises;
    procedure TestRoundTrip850;
  end;

implementation

function ByteStr(const Bytes: array of Byte): string;
var
  I: Int;
begin
  Result := '';
  for I := 0 to Length(Bytes) - 1 do
    Result := Result + Chr(Bytes[I]);
end;

procedure TTestCodePage.TestIbm850AsciiAndAccents;
var
  Cp: TCodePage;
begin
  Cp := CodePageForName('ibm850');
  try
    AssertTrue('ibm850 is SBCS', not Cp.IsDBCS());
    AssertEquals(ByteStr([$41, $42, $43]), Cp.Convert('ABC'));
    AssertEquals(ByteStr([$82]), Cp.Convert('é'));
    AssertEquals(ByteStr([$B8]), Cp.Convert('©'));
  finally
    Cp.Free();
  end;
end;

procedure TTestCodePage.TestIbm850BulletAndUnmappable;
var
  Cp: TCodePage;
begin
  Cp := CodePageForName('ibm850');
  try
    // U+2022 has only an alternate (|1) mapping in ibm850.ucm: 0x07.
    AssertEquals(ByteStr([$07]), Cp.Convert('•'));
    // U+20AC (euro) has no mapping: substitute with subchar 0x7F.
    AssertEquals(ByteStr([$7F]), Cp.Convert('€'));
    AssertEquals(ByteStr([$41, $7F, $42]), Cp.Convert('A€B'));
  finally
    Cp.Free();
  end;
end;

procedure TTestCodePage.TestIbm850Decode;
var
  Cp: TCodePage;
begin
  Cp := CodePageForName('ibm850');
  try
    AssertEquals('ABC', Cp.Decode(ByteStr([$41, $42, $43])));
    AssertEquals('é', Cp.Decode(ByteStr([$82])));
    // Byte 0x09 decodes as TAB (primary |0), not the alternate U+25CB.
    AssertEquals(Chr(9), Cp.Decode(ByteStr([$09])));
  finally
    Cp.Free();
  end;
end;

procedure TTestCodePage.TestIbm437DecodePrefersPrimary;
var
  Cp: TCodePage;
begin
  Cp := CodePageForName('ibm437');
  try
    AssertEquals('é', Cp.Decode(ByteStr([$82])));
    AssertEquals(ByteStr([$82]), Cp.Convert('é'));
  finally
    Cp.Free();
  end;
end;

procedure TTestCodePage.TestIbm943DoubleByte;
var
  Cp: TCodePage;
begin
  Cp := CodePageForName('ibm943');
  try
    AssertTrue('ibm943 is DBCS', Cp.IsDBCS());
    AssertEquals(ByteStr([$41]), Cp.Convert('A'));
    AssertEquals(ByteStr([$81, $40]), Cp.Convert('　'));
    AssertEquals(ByteStr([$82, $A0]), Cp.Convert('あ'));
    AssertEquals(ByteStr([$92, $86]), Cp.Convert('中'));
  finally
    Cp.Free();
  end;
end;

procedure TTestCodePage.TestIbm943Decode;
var
  Cp: TCodePage;
begin
  Cp := CodePageForName('ibm943');
  try
    AssertEquals('Aあ', Cp.Decode(ByteStr([$41, $82, $A0])));
    AssertEquals('　', Cp.Decode(ByteStr([$81, $40])));
    AssertEquals('中', Cp.Decode(ByteStr([$92, $86])));
  finally
    Cp.Free();
  end;
end;

procedure TTestCodePage.TestIbm943UnmappableSubchar;
var
  Cp: TCodePage;
begin
  Cp := CodePageForName('ibm943');
  try
    // Subchar for ibm943 is the pair FC FC.
    AssertEquals(ByteStr([$FC, $FC]), Cp.Convert('€'));
  finally
    Cp.Free();
  end;
end;

procedure TTestCodePage.TestUtf8Identity;
var
  Cp: TCodePage;
begin
  Cp := CodePageForName('utf-8');
  try
    AssertTrue('utf-8 is SBCS', not Cp.IsDBCS());
    AssertEquals('héllo あ', Cp.Convert('héllo あ'));
    AssertEquals('héllo あ', Cp.Decode('héllo あ'));
  finally
    Cp.Free();
  end;
end;

procedure TTestCodePage.TestUnknownConverterRaises;
var
  Raised: Boolean;
begin
  Raised := False;
  try
    CodePageForName('ibm999').Free();
  except
    on Exception do
      Raised := True;
  end;
  AssertTrue('unknown converter raises', Raised);
end;

procedure TTestCodePage.TestRoundTrip850;
var
  Cp: TCodePage;
  Text: string;
begin
  Cp := CodePageForName('ibm850');
  try
    Text := 'Café © 2026';
    AssertEquals(Text, Cp.Decode(Cp.Convert(Text)));
  finally
    Cp.Free();
  end;
end;

end.

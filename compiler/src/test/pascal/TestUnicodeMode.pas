unit TestUnicodeMode;

interface

uses
  SysUtils, blaise.testing, Streams, compiler, document, nls, outbuffer;

type
  TTestUnicodeMode = class(TTestCase)
  private
    function WrittenBytes(const ASource: string;
      AUnicode: Boolean): string;
    function WordAt(const Data: string; APos: Int): Int32;
  published
    procedure TestDefaultIsVersion22;
    procedure TestUnicodeModeStampsVersion30;
    procedure TestUnicodeInfKeepsInfFlag;
    procedure TestUnicodeCountryDefCodePage;
    procedure TestUnicodeConverterIsIdentity;
    procedure TestUnicodeLocaleName;
    procedure TestUnicodeLocalizationResolvesUtf8Row;
    procedure TestUnicodeLocalizationNoDefaultFallback;
    procedure TestUnicodeLocalizationRejectsCodePageRow;
  end;

implementation

procedure WriteFile(const APath, AContent: string);
var
  FileOut: TFileOutputStream;
begin
  FileOut := TFileOutputStream.Create(APath, fmCreate);
  try
    FileOut.Write(Pointer(AContent), Length(AContent));
    FileOut.Flush();
  finally
    FileOut.Free();
  end;
end;

function TTestUnicodeMode.WordAt(const Data: string; APos: Int): Int32;
begin
  Result := OrdAt(Data, APos) + OrdAt(Data, APos + 1) * 256;
end;

function TTestUnicodeMode.WrittenBytes(const ASource: string;
  AUnicode: Boolean): string;
var
  D: TDocument;
  Buf: TOutBuffer;
begin
  D := TDocument.Create();
  try
    if AUnicode then
      D.SetUnicodeMode(True);
    D.ParseString(ASource);
    D.Build();
    Buf := TOutBuffer.Create();
    try
      D.Write(Buf);
      Result := Buf.ToString();
    finally
      Buf.Free();
    end;
  finally
    D.Free();
  end;
end;

procedure TTestUnicodeMode.TestDefaultIsVersion22;
var
  Data: string;
begin
  Data := WrittenBytes(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':euserdoc.' + #10, False);
  AssertEquals(2, OrdAt(Data, 6));
  AssertEquals(2, OrdAt(Data, 7));
  AssertEquals($10, OrdAt(Data, 3));
end;

procedure TTestUnicodeMode.TestUnicodeModeStampsVersion30;
var
  Data: string;
begin
  Data := WrittenBytes(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':euserdoc.' + #10, True);
  AssertEquals(3, OrdAt(Data, 6));
  AssertEquals(0, OrdAt(Data, 7));
  AssertEquals($10, OrdAt(Data, 3));
end;

procedure TTestUnicodeMode.TestUnicodeInfKeepsInfFlag;
var
  D: TDocument;
  Buf: TOutBuffer;
  Data: string;
begin
  D := TDocument.Create();
  try
    D.SetInfMode(True);
    D.SetUnicodeMode(True);
    D.ParseString(':userdoc.' + #10 +
      ':h1 res=1. Heading' + #10 +
      ':euserdoc.' + #10);
    D.Build();
    Buf := TOutBuffer.Create();
    try
      D.Write(Buf);
      Data := Buf.ToString();
    finally
      Buf.Free();
    end;
  finally
    D.Free();
  end;
  AssertEquals($01, OrdAt(Data, 3));
  AssertEquals(3, OrdAt(Data, 6));
  AssertEquals(0, OrdAt(Data, 7));
end;

procedure TTestUnicodeMode.TestUnicodeCountryDefCodePage;
var
  D: TDocument;
  Buf: TOutBuffer;
  Data: string;
  NlsOff: Int;
begin
  D := TDocument.Create();
  try
    D.SetUnicodeMode(True);
    D.ParseString(':userdoc.' + #10 +
      ':h1 res=1. Heading' + #10 +
      ':euserdoc.' + #10);
    D.Build();
    Buf := TOutBuffer.Create();
    try
      D.Write(Buf);
      Data := Buf.ToString();
    finally
      Buf.Free();
    end;
    NlsOff := Int(D.Header().NlsOffset);
  finally
    D.Free();
  end;
  // CountryDef: size(2) type(1) format(1) value(2) country(2)
  // code page(2): the code page word sits at NLS offset + 8.
  AssertEquals($E9, OrdAt(Data, NlsOff + 8));
  AssertEquals($FD, OrdAt(Data, NlsOff + 9));
  AssertEquals(65001, WordAt(Data, NlsOff + 8));
end;

procedure TTestUnicodeMode.TestUnicodeConverterIsIdentity;
var
  N: TNls;
begin
  N := TNls.Create();
  try
    N.SetUnicodeMode(True);
    AssertEquals('é', N.Converter().Convert('é'));
    AssertEquals(65001, Int32(N.CodePage()));
  finally
    N.Free();
  end;
end;

procedure TTestUnicodeMode.TestUnicodeLocaleName;
begin
  AssertEquals('en_US.UTF-8', TCompiler.UnicodeLocale('en_US'));
  AssertEquals('ja_JA.UTF-8', TCompiler.UnicodeLocale('ja_JA.UTF-8'));
end;

procedure TTestUnicodeMode.TestUnicodeLocalizationResolvesUtf8Row;
var
  N: TNls;
begin
  N := TNls.Create();
  try
    N.SetUnicodeMode(True);
    N.SetLocalization('en_US.UTF-8', '../../helper');
    AssertEquals('•', N.UlBullet(0));
    AssertEquals(1, Int32(N.Country()));
    AssertEquals(65001, Int32(N.CodePage()));
    AssertTrue(N.Converter().IsUtf8());
  finally
    N.Free();
  end;
end;

procedure TTestUnicodeMode.TestUnicodeLocalizationNoDefaultFallback;
var
  N: TNls;
  Raised: Boolean;
begin
  ForceDirectories('infwright-test-uniloc');
  WriteFile('infwright-test-uniloc/nlsconf.txt',
    'default     en_US.nls       entity.txt      ibm437              1        437' + #10);
  WriteFile('infwright-test-uniloc/en_US.nls', '');
  WriteFile('infwright-test-uniloc/entity.txt', '');
  Raised := False;
  N := TNls.Create();
  try
    N.SetUnicodeMode(True);
    try
      N.SetLocalization('en_US.UTF-8', 'infwright-test-uniloc');
    except
      on E: Exception do
        if Pos('UTF-8 locale', E.Message) >= 0 then
          Raised := True;
    end;
  finally
    N.Free();
  end;
  AssertTrue('default row must not satisfy a UTF-8 locale', Raised);
end;

procedure TTestUnicodeMode.TestUnicodeLocalizationRejectsCodePageRow;
var
  N: TNls;
  Raised: Boolean;
begin
  ForceDirectories('infwright-test-uniloc2');
  WriteFile('infwright-test-uniloc2/nlsconf.txt',
    'xx_YY.UTF-8  xx_YY.nls  entity.txt  ibm850  1  850' + #10);
  WriteFile('infwright-test-uniloc2/xx_YY.nls', '');
  WriteFile('infwright-test-uniloc2/entity.txt', '');
  Raised := False;
  N := TNls.Create();
  try
    N.SetUnicodeMode(True);
    try
      N.SetLocalization('xx_YY.UTF-8', 'infwright-test-uniloc2');
    except
      on E: Exception do
        if Pos('not a UTF-8 locale', E.Message) >= 0 then
          Raised := True;
    end;
  finally
    N.Free();
  end;
  AssertTrue('code-page row must be rejected in unicode mode', Raised);
end;

end.

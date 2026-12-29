unit TestCompiler;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, compiler, document, util,
  streams;

type
  TTestCompiler = class(TTestCase)
  private
    function Args(const AArgs: array of string): TList<string>;
    procedure WriteTextFile(const APath: string; const AContent: string);
    function ReadTextFile(const APath: string): string;
  published
    procedure TestDefaults;
    procedure TestParseInputOnly;
    procedure TestParseOutputFlag;
    procedure TestParseSwitches;
    procedure TestParseWarningLevel;
    procedure TestParseLocalization;
    procedure TestParseUnknownFlagIsUsageError;
    procedure TestParseNoArgsIsUsageError;
    procedure TestParseMissingOptionArgIsUsageError;
    procedure TestParseInfoRequest;
    procedure TestParseUnicodeSwitch;
    procedure TestParseUnicodeInfoRequest;
    procedure TestDefaultOutputFileNames;
    procedure TestCompileWritesHspFile;
  procedure TestCompileDecodesCp850Input;
    procedure TestCompileMissingInputFails;
    procedure TestCompileInvalidSourceFails;
    procedure TestInfwrightEnvironmentCheck;
    procedure TestEnvLegacyFallback;
    procedure TestLoadLocalizationUsesNlsconf;
  end;

implementation

function TTestCompiler.Args(const AArgs: array of string): TList<string>;
var
  I: Int;
begin
  Result := TList<string>.Create();
  for I := Low(AArgs) to High(AArgs) do
    Result.Add(AArgs[I]);
end;

procedure TTestCompiler.WriteTextFile(const APath: string;
  const AContent: string);
var
  FileOut: TFileOutputStream;
begin
  FileOut := TFileOutputStream.Create(APath, fmCreate);
  try
    FileOut.Write(Pointer(AContent), Length(AContent));
    FileOut.Flush();
  finally
    FileOut.Close();
  end;
end;

function TTestCompiler.ReadTextFile(const APath: string): string;
var
  Reader: TStreamReader;
begin
  Reader := TStreamReader.Create(TFileInputStream.Create(APath));
  try
    Result := Reader.ReadAll();
  finally
    Reader.Free();
  end;
end;

procedure TTestCompiler.TestDefaults;
var
  C: TCompiler;
begin
  C := TCompiler.Create();
  AssertEquals(3, C.WarningLevel());
  AssertEquals('en_US', C.Localization());
  AssertEquals(Ord(TOutputType.HLP), Ord(C.OutputType()));
  AssertTrue(C.Banner());
  AssertTrue(C.Searchable());
  AssertTrue(not C.XRef());
  AssertEquals('', C.InputFile());
  AssertEquals('', C.OutputFile());
end;

procedure TTestCompiler.TestParseInputOnly;
var
  C: TCompiler;
begin
  C := TCompiler.Create();
  AssertEquals(0, C.ParseCommandLine(Args(['sample.ipf'])));
  AssertEquals('sample.ipf', C.InputFile());
  AssertEquals('sample.hlp', C.OutputFile());
end;

procedure TTestCompiler.TestParseOutputFlag;
var
  C: TCompiler;
begin
  C := TCompiler.Create();
  AssertEquals(0, C.ParseCommandLine(Args(['-o', 'out/custom.hlp',
    'sample.ipf'])));
  AssertEquals('sample.ipf', C.InputFile());
  AssertEquals('out/custom.hlp', C.OutputFile());
end;

procedure TTestCompiler.TestParseSwitches;
var
  C: TCompiler;
begin
  C := TCompiler.Create();
  AssertEquals(0, C.ParseCommandLine(Args(['-q', '-s', '-x', '-i',
    'sample.ipf'])));
  AssertTrue(not C.Banner());
  AssertTrue(not C.Searchable());
  AssertTrue(C.XRef());
  AssertEquals(Ord(TOutputType.INF), Ord(C.OutputType()));
  AssertEquals('sample.inf', C.OutputFile());
end;

procedure TTestCompiler.TestParseWarningLevel;
var
  C: TCompiler;
begin
  C := TCompiler.Create();
  AssertEquals(0, C.ParseCommandLine(Args(['-w1', 'sample.ipf'])));
  AssertEquals(1, C.WarningLevel());
  C := TCompiler.Create();
  AssertEquals(0, C.ParseCommandLine(Args(['-W2', 'sample.ipf'])));
  AssertEquals(2, C.WarningLevel());
end;

procedure TTestCompiler.TestParseLocalization;
var
  C: TCompiler;
begin
  C := TCompiler.Create();
  AssertEquals(0, C.ParseCommandLine(Args(['-l', 'de_DE', 'sample.ipf'])));
  AssertEquals('de_DE', C.Localization());
end;

procedure TTestCompiler.TestParseUnknownFlagIsUsageError;
var
  C: TCompiler;
begin
  C := TCompiler.Create();
  AssertEquals(1, C.ParseCommandLine(Args(['-z', 'sample.ipf'])));
end;

procedure TTestCompiler.TestParseNoArgsIsUsageError;
var
  C: TCompiler;
begin
  C := TCompiler.Create();
  AssertEquals(1, C.ParseCommandLine(Args([])));
end;

procedure TTestCompiler.TestParseMissingOptionArgIsUsageError;
var
  C: TCompiler;
begin
  C := TCompiler.Create();
  AssertEquals(1, C.ParseCommandLine(Args(['-o'])));
  C := TCompiler.Create();
  AssertEquals(1, C.ParseCommandLine(Args(['-l'])));
end;

procedure TTestCompiler.TestParseInfoRequest;
var
  C: TCompiler;
begin
  C := TCompiler.Create();
  AssertEquals(2, C.ParseCommandLine(Args(['-w?', 'sample.ipf'])));
  AssertTrue(C.InfoMessage() <> '');
  C := TCompiler.Create();
  AssertEquals(2, C.ParseCommandLine(Args(['-l?', 'sample.ipf'])));
end;

procedure TTestCompiler.TestParseUnicodeSwitch;
var
  C: TCompiler;
begin
  AssertTrue(not TCompiler.Create().Unicode());
  C := TCompiler.Create();
  AssertEquals(0, C.ParseCommandLine(Args(['-u', 'sample.ipf'])));
  AssertTrue(C.Unicode());
  C := TCompiler.Create();
  AssertEquals(0, C.ParseCommandLine(Args(['-U', 'sample.ipf'])));
  AssertTrue(C.Unicode());
end;

procedure TTestCompiler.TestParseUnicodeInfoRequest;
var
  C: TCompiler;
begin
  C := TCompiler.Create();
  AssertEquals(2, C.ParseCommandLine(Args(['-u?', 'sample.ipf'])));
  AssertTrue(Pos('v3', C.InfoMessage()) >= 0);
  AssertTrue(not C.Unicode());
end;

procedure TTestCompiler.TestDefaultOutputFileNames;
begin
  AssertEquals('sample.hlp', TCompiler.DefaultOutputFile('sample.ipf',
    TOutputType.HLP));
  AssertEquals('sample.inf', TCompiler.DefaultOutputFile('sample.ipf',
    TOutputType.INF));
  AssertEquals('dir/sample.hlp', TCompiler.DefaultOutputFile(
    'dir/sample.ipf', TOutputType.HLP));
  AssertEquals('sample.hlp', TCompiler.DefaultOutputFile('sample',
    TOutputType.HLP));
end;

procedure TTestCompiler.TestCompileWritesHspFile;
var
  C: TCompiler;
  Data: string;
begin
  WriteTextFile('infwright-test-sample.ipf',
    ':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. Hello world.' + #10 +
    ':euserdoc.' + #10);
  C := TCompiler.Create();
  AssertEquals(0, C.ParseCommandLine(Args(['infwright-test-sample.ipf'])));
  AssertEquals(0, C.Compile());
  AssertEquals('infwright-test-sample.hlp', C.OutputFile());
  Data := ReadTextFile('infwright-test-sample.hlp');
  AssertEquals(Ord('H'), OrdAt(Data, 0));
  AssertEquals(Ord('S'), OrdAt(Data, 1));
  AssertEquals(Ord('P'), OrdAt(Data, 2));
  AssertTrue(Length(Data) > 155);
end;

procedure TTestCompiler.TestCompileDecodesCp850Input;
var
  C: TCompiler;
  Data: string;
  I: Int;
  Found82: Int;
begin
  // 0x82 is 'é' in the default (ibm850) converter: the input is
  // decoded on read and re-encoded to $82 in the output.
  WriteTextFile('infwright-test-cp850.ipf',
    ':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. Caf' + Chr($82) + #10 +
    ':euserdoc.' + #10);
  C := TCompiler.Create();
  AssertEquals(0, C.ParseCommandLine(Args(['infwright-test-cp850.ipf'])));
  AssertEquals(0, C.Compile());
  Data := ReadTextFile('infwright-test-cp850.hlp');
  Found82 := 0;
  for I := 0 to Length(Data) - 1 do
    if OrdAt(Data, I) = $82 then
      Inc(Found82);
  AssertTrue('CP850 byte $82 present in output', Found82 >= 1);
end;

procedure TTestCompiler.TestCompileMissingInputFails;
var
  C: TCompiler;
begin
  C := TCompiler.Create();
  AssertEquals(0, C.ParseCommandLine(Args(['infwright-test-missing.ipf'])));
  AssertEquals(1, C.Compile());
end;

procedure TTestCompiler.TestCompileInvalidSourceFails;
var
  C: TCompiler;
begin
  WriteTextFile('infwright-test-bad.ipf', 'not an ipf document' + #10);
  C := TCompiler.Create();
  AssertEquals(0, C.ParseCommandLine(Args(['infwright-test-bad.ipf'])));
  AssertEquals(1, C.Compile());
end;

procedure TTestCompiler.TestEnvLegacyFallback;
begin
  // New name wins when set; legacy name is the fallback; both unset
  // gives ''. PATH is always set in a test environment.
  AssertEquals(GetEnvironmentVariable('PATH'),
    GetEnvWithLegacy('PATH', 'INFWRIGHT_NO_SUCH_VAR'));
  AssertEquals(GetEnvironmentVariable('PATH'),
    GetEnvWithLegacy('INFWRIGHT_NO_SUCH_VAR', 'PATH'));
  AssertEquals('',
    GetEnvWithLegacy('INFWRIGHT_NO_SUCH_VAR', 'INFWRIGHT_NO_SUCH_TOO'));
end;

procedure TTestCompiler.TestInfwrightEnvironmentCheck;
begin
  // The check reports whether INFWRIGHT is set; Main exits when it is
  // not. The value depends on the test environment, so assert only
  // that it matches GetEnvironmentVariable.
  AssertEquals(GetEnvWithLegacy('INFWRIGHT', 'WIPFC') <> '',
    TCompiler.InfwrightEnvironmentSet());
end;

procedure TTestCompiler.TestLoadLocalizationUsesNlsconf;
var
  C: TCompiler;
  Doc: TDocument;
begin
  // nlsconf.txt selects the ibm852 converter / code page 852 for
  // en_US, not the <loc>.nls + default ibm850 fallback.
  ForceDirectories('infwright-test-loc');
  WriteTextFile('infwright-test-loc/nlsconf.txt',
    'en_US  en_US.nls  entity.txt  ibm852  1  852' + #10);
  WriteTextFile('infwright-test-loc/en_US.nls',
    'ulItemId1=Z' + #10 +
    'ulItemId2=-' + #10 +
    'ulItemId3=--' + #10);
  WriteTextFile('infwright-test-loc/entity.txt', '');
  C := TCompiler.Create();
  AssertEquals(0, C.ParseCommandLine(Args(['-l', 'en_US',
    'infwright-test-loc.ipf'])));
  Doc := TDocument.Create();
  try
    C.LoadLocalizationAt(Doc, 'infwright-test-loc');
    AssertEquals(852, Doc.NlsTable().CodePage());
    AssertEquals('Z', Doc.NlsTable().UlBullet(0));
  finally
    Doc.Free();
  end;
end;

end.

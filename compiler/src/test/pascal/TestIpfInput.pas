unit TestIpfInput;

interface

uses
  SysUtils, blaise.testing, Streams, ipfinput, lexer, codepage;

type
  TTestIpfInput = class(TTestCase)
  published
    procedure TestCreateDecodedConvertsCp850;
    procedure TestCreateDecodedNilLeavesRaw;
    procedure TestFileInputCreateDecodedConvertsCp850;
    procedure TestLexerYieldsDecodedWord;
  end;

implementation

function ReadAllBytes(Input: TIpfInput): string;
var
  B: Int32;
begin
  Result := '';
  B := Input.Get();
  while B >= 0 do
  begin
    Result := Result + Chr(B);
    B := Input.Get();
  end;
end;

procedure TTestIpfInput.TestCreateDecodedConvertsCp850;
var
  Input: TStringInput;
  Cp: TCodePage;
begin
  Cp := CodePageForName('ibm850');
  try
    Input := TStringInput.CreateDecoded('caf' + Chr($82) + #10, Cp);
    try
      // 0x82 is 'é' in CP850, decoded to UTF-8 before lexing.
      AssertEquals('café' + #10, ReadAllBytes(Input));
    finally
      Input.Free();
    end;
  finally
    Cp.Free();
  end;
end;

procedure TTestIpfInput.TestCreateDecodedNilLeavesRaw;
var
  Input: TStringInput;
begin
  Input := TStringInput.CreateDecoded('caf' + Chr($82), nil);
  try
    AssertEquals('caf' + Chr($82), ReadAllBytes(Input));
  finally
    Input.Free();
  end;
end;

procedure TTestIpfInput.TestFileInputCreateDecodedConvertsCp850;
var
  FileOut: TFileOutputStream;
  Content: string;
  Input: TFileInput;
  Cp: TCodePage;
begin
  Content := ':h1 res=1. Caf' + Chr($82) + #10;
  FileOut := TFileOutputStream.Create('infwright-test-cp850.ipf', fmCreate);
  try
    FileOut.Write(Pointer(Content), Length(Content));
    FileOut.Flush();
  finally
    FileOut.Close();
  end;
  Cp := CodePageForName('ibm850');
  try
    Input := TFileInput.CreateDecoded('infwright-test-cp850.ipf', Cp);
    try
      AssertEquals(':h1 res=1. Café' + #10, ReadAllBytes(Input));
    finally
      Input.Free();
    end;
  finally
    Cp.Free();
  end;
end;

procedure TTestIpfInput.TestLexerYieldsDecodedWord;
var
  Lexer: TLexer;
  Tok: TToken;
  Cp: TCodePage;
begin
  Cp := CodePageForName('ibm850');
  try
    Lexer := TLexer.Create(
      TStringInput.CreateDecoded('caf' + Chr($82) + #10, Cp));
    try
      Tok := Lexer.NextToken();
      AssertTrue(Tok.Kind = ttWord);
      AssertEquals('café', Tok.Text);
    finally
      Lexer.Free();
    end;
  finally
    Cp.Free();
  end;
end;

end.

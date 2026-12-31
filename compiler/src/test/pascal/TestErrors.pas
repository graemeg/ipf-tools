unit TestErrors;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, document, compiler,
  errors, streams;

type
  TTestErrors = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    function Args(const AArgs: array of string): TList<string>;
    procedure WriteTextFile(const APath: string; const AContent: string);
  published
    procedure TestErrTextAndLevelCodes;
    procedure TestErrorVisibilityByWarningLevel;
    procedure TestFormatError;
    procedure TestDuplicateResIsCodedError;
    procedure TestUnknownTagIsCodedError;
    procedure TestI1TooLongIsCodedError;
    procedure TestWarningLevelGatesCodedErrors;
    procedure TestCompilerWarningLevelPropagates;
  end;

implementation

function TTestErrors.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

function TTestErrors.Args(const AArgs: array of string): TList<string>;
var
  I: Int;
begin
  Result := TList<string>.Create();
  for I := Low(AArgs) to High(AArgs) do
    Result.Add(AArgs[I]);
end;

procedure TTestErrors.WriteTextFile(const APath: string;
  const AContent: string);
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

procedure TTestErrors.TestErrTextAndLevelCodes;
begin
  AssertEquals('This tag is not defined', ErrText(ERR1_TAGNOTDEF));
  AssertEquals('Cannot open file', ErrText(ERR_OPEN));
  AssertEquals('Last error code', ErrText(ERR_LAST_ERR));
  AssertEquals(101, LevelCode(ERR1_CMDNOTDEF));
  AssertEquals(201, LevelCode(ERR2_VALUE));
  AssertEquals(301, LevelCode(ERR3_DUPID));
  AssertEquals(302, LevelCode(ERR3_DUPRES));
  AssertEquals(19, LevelCode(ERR_LAST));
  AssertEquals(2, LevelCode(ERR_OPEN));
end;

procedure TTestErrors.TestErrorVisibilityByWarningLevel;
begin
  // Fatal errors always show.
  AssertTrue(ErrorVisible(ERR_OPEN, 0));
  // Class 1 needs level > 0; class 2 needs > 1; class 3 needs > 2.
  AssertTrue(not ErrorVisible(ERR1_TAGNOTDEF, 0));
  AssertTrue(ErrorVisible(ERR1_TAGNOTDEF, 1));
  AssertTrue(not ErrorVisible(ERR2_VALUE, 1));
  AssertTrue(ErrorVisible(ERR2_VALUE, 2));
  AssertTrue(not ErrorVisible(ERR3_DUPID, 2));
  AssertTrue(ErrorVisible(ERR3_DUPID, 3));
end;

procedure TTestErrors.TestFormatError;
var
  S: string;
begin
  S := FormatError(ERR1_TAGNOTDEF, 'doc.ipf', 12, 3, 3, 'badtag');
  AssertTrue(Pos('<doc.ipf:12:3> Warning 102: ', S) >= 0);
  AssertTrue(Pos('This tag is not defined badtag', S) >= 0);
  AssertTrue(Pos('Fatal Error', FormatError(ERR_OPEN, 'f', 1, 1, 0,
    '')) >= 0);
  AssertEquals('', FormatError(ERR3_DUPID, 'f', 1, 1, 2, ''));
end;

procedure TTestErrors.TestDuplicateResIsCodedError;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=5. One' + #10 +
    ':h1 res=5. Two' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(1, D.ErrorCount());
  AssertTrue(Pos('Warning 302: ', D.ErrorAt(0)) >= 0);
  AssertTrue(Pos('This res number is already in use', D.ErrorAt(0)) >= 0);
  AssertTrue(not D.HasFatalError());
end;

procedure TTestErrors.TestUnknownTagIsCodedError;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':badtag.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(1, D.ErrorCount());
  AssertTrue(Pos('Warning 102: ', D.ErrorAt(0)) >= 0);
  AssertTrue(Pos(':2:', D.ErrorAt(0)) >= 0);
end;

procedure TTestErrors.TestI1TooLongIsCodedError;
var
  D: TDocument;
  Text: string;
  I: Int;
begin
  Text := '';
  for I := 1 to 300 do
    Text := Text + 'a';
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':i1. ' + Text + #10 +
    ':euserdoc.' + #10);
  AssertEquals(1, D.ErrorCount());
  AssertTrue(Pos('Warning 206: ', D.ErrorAt(0)) >= 0);
end;

procedure TTestErrors.TestWarningLevelGatesCodedErrors;
var
  D: TDocument;
begin
  D := TDocument.Create();
  D.SetWarningLevel(0);
  D.ParseString(':userdoc.' + #10 +
    ':h1 res=5. One' + #10 +
    ':h1 res=5. Two' + #10 +
    ':euserdoc.' + #10);
  D.Build();
  // ERR3_DUPRES is hidden at -w0.
  AssertEquals(0, D.ErrorCount());
end;

procedure TTestErrors.TestCompilerWarningLevelPropagates;
var
  C: TCompiler;
begin
  WriteTextFile('infwright-test-err.ipf',
    ':userdoc.' + #10 +
    ':h1 res=5. One' + #10 +
    ':h1 res=5. Two' + #10 +
    ':euserdoc.' + #10);
  C := TCompiler.Create();
  AssertEquals(0, C.ParseCommandLine(Args(['-w0', 'infwright-test-err.ipf'])));
  // Duplicate res is a warning only; compile still succeeds.
  AssertEquals(0, C.Compile());
end;

end.

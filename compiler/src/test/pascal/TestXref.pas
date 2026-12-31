unit TestXref;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, document, compiler, streams;

type
  TTestXref = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    function Args(const AArgs: array of string): TList<string>;
    procedure WriteTextFile(const APath: string; const AContent: string);
  published
    procedure TestSummaryCountsAndDefinition;
    procedure TestSummaryListsIndexXRefs;
    procedure TestSummaryListsLinkXRefs;
    procedure TestXrefFlagWritesLogFile;
  end;

implementation

function TTestXref.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

function TTestXref.Args(const AArgs: array of string): TList<string>;
var
  I: Int;
begin
  Result := TList<string>.Create();
  for I := Low(AArgs) to High(AArgs) do
    Result.Add(AArgs[I]);
end;

procedure TTestXref.WriteTextFile(const APath: string;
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

procedure TTestXref.TestSummaryCountsAndDefinition;
var
  D: TDocument;
  Summary: string;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=5 id=MAIN. Heading' + #10 +
    ':p. Hello' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Summary := D.Summary();
  AssertTrue(Pos('Number of pages:          1', Summary) >= 0);
  AssertTrue(Pos('Pages defined by name:    1', Summary) >= 0);
  AssertTrue(Pos('Pages defined by number:  1', Summary) >= 0);
  AssertTrue(Pos('Identifier Cross-reference', Summary) >= 0);
  AssertTrue(Pos('    5: defined at ', Summary) >= 0);
  AssertTrue(Pos(', line 2', Summary) >= 0);
  AssertTrue(Pos('MAIN:', Summary) >= 0);
end;

procedure TTestXref.TestSummaryListsIndexXRefs;
var
  D: TDocument;
  Summary: string;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=5. Heading' + #10 +
    ':i1. Apple' + #10 +
    ':icmd. DOIT' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Summary := D.Summary();
  // Both :i1 and :icmd reference res 5 from their own lines.
  AssertTrue(Pos('    ^--Referenced by ', Summary) >= 0);
  AssertTrue(Pos(', line 3', Summary) >= 0);
  AssertTrue(Pos(', line 4', Summary) >= 0);
end;

procedure TTestXref.TestSummaryListsLinkXRefs;
var
  D: TDocument;
  Summary: string;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=5. Heading' + #10 +
    ':p. See :link res=5. target :elink. here.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Summary := D.Summary();
  AssertTrue(Pos('    ^--Referenced by ', Summary) >= 0);
  AssertTrue(Pos(', line 3', Summary) >= 0);
end;

procedure TTestXref.TestXrefFlagWritesLogFile;
var
  C: TCompiler;
  Reader: TStreamReader;
  Log: string;
begin
  WriteTextFile('infwright-test-xref.ipf',
    ':userdoc.' + #10 +
    ':h1 res=5. Heading' + #10 +
    ':p. Hello' + #10 +
    ':euserdoc.' + #10);
  C := TCompiler.Create();
  AssertEquals(0, C.ParseCommandLine(Args(['-x', 'infwright-test-xref.ipf'])));
  AssertEquals(0, C.Compile());
  AssertTrue(FileExists('infwright-test-xref.log'));
  Reader := TStreamReader.Create(TFileInputStream.Create(
    'infwright-test-xref.log'));
  try
    Log := Reader.ReadAll();
  finally
    Reader.Free();
  end;
  AssertTrue(Pos('Summary for infwright-test-xref.hlp', Log) >= 0);
  AssertTrue(Pos('Number of pages:          1', Log) >= 0);
end;

end.

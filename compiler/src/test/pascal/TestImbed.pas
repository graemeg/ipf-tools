unit TestImbed;

interface

uses
  SysUtils, blaise.testing, Streams, document, elements, gdict;

type
  TTestImbed = class(TTestCase)
  private
    procedure WriteTextFile(const APath: string; const AContent: string);
  published
    procedure TestImbedIncludesFile;
    procedure TestImbedResumesMainFile;
    procedure TestImbedMissingFileErrors;
    procedure TestImbedNested;
    procedure TestImbedInsideParagraph;
    procedure TestImbedSearchesImbedPaths;
    procedure TestImbedSearchPathsFallThrough;
    procedure TestImbedDecodesCp850File;
  end;

implementation

procedure TTestImbed.WriteTextFile(const APath: string;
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

procedure TTestImbed.TestImbedIncludesFile;
var
  D: TDocument;
begin
  WriteTextFile('infwright-test-imbed.ipf',
    ':h1 res=1. Imbedded' + #10 + ':p. From file.' + #10);
  D := TDocument.Create();
  D.ParseString(':userdoc.' + #10 +
    '.im infwright-test-imbed.ipf' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(1, D.PageCount());
  AssertEquals('Imbedded', (D.PageAt(0).Head as THn).TitleText());
end;

procedure TTestImbed.TestImbedResumesMainFile;
var
  D: TDocument;
begin
  WriteTextFile('infwright-test-imbed.ipf', ':h1 res=1. Middle' + #10);
  D := TDocument.Create();
  D.ParseString(':userdoc.' + #10 +
    ':h1 res=1. Before' + #10 +
    '.im infwright-test-imbed.ipf' + #10 +
    ':h1 res=2. After' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(3, D.PageCount());
  AssertEquals('After', (D.PageAt(2).Head as THn).TitleText());
end;

procedure TTestImbed.TestImbedNested;
var
  D: TDocument;
begin
  WriteTextFile('infwright-test-imbed-inner.ipf', ':h1 res=3. Inner' + #10);
  WriteTextFile('infwright-test-imbed-outer.ipf',
    ':h1 res=4. Outer' + #10 + '.im infwright-test-imbed-inner.ipf' + #10);
  D := TDocument.Create();
  D.ParseString(':userdoc.' + #10 +
    '.im infwright-test-imbed-outer.ipf' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(2, D.PageCount());
  AssertEquals('Outer', (D.PageAt(0).Head as THn).TitleText());
  AssertEquals('Inner', (D.PageAt(1).Head as THn).TitleText());
end;

procedure TTestImbed.TestImbedInsideParagraph;
var
  D: TDocument;
begin
  WriteTextFile('infwright-test-imbed-words.ipf', 'imbedded' + #10);
  D := TDocument.Create();
  D.ParseString(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. Before' + #10 +
    '.im infwright-test-imbed-words.ipf' + #10 +
    'After' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(1, D.PageCount());
  AssertTrue(D.Dict().FindWord('Before') <> nil);
  AssertTrue(D.Dict().FindWord('imbedded') <> nil);
  AssertTrue(D.Dict().FindWord('After') <> nil);
end;

procedure TTestImbed.TestImbedSearchesImbedPaths;
var
  D: TDocument;
begin
  ForceDirectories('infwright-test-imbed-dir');
  WriteTextFile('infwright-test-imbed-dir' + DirectorySeparator +
    'infwright-test-searchpath.ipf', ':h1 res=2. From Search Path' + #10);
  D := TDocument.Create();
  D.SetImbedSearchPaths('infwright-test-imbed-dir');
  D.ParseString(':userdoc.' + #10 +
    '.im infwright-test-searchpath.ipf' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(1, D.PageCount());
  AssertEquals('From Search Path', (D.PageAt(0).Head as THn).TitleText());
end;

procedure TTestImbed.TestImbedSearchPathsFallThrough;
var
  D: TDocument;
begin
  ForceDirectories('infwright-test-imbed-empty');
  ForceDirectories('infwright-test-imbed-dir');
  WriteTextFile('infwright-test-imbed-dir' + DirectorySeparator +
    'infwright-test-searchpath.ipf', ':h1 res=1. Second Path' + #10);
  D := TDocument.Create();
  // ':' separator, first entry has no such file, second does.
  D.SetImbedSearchPaths('infwright-test-imbed-empty:infwright-test-imbed-dir');
  D.ParseString(':userdoc.' + #10 +
    '.im infwright-test-searchpath.ipf' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(1, D.PageCount());
  AssertEquals('Second Path', (D.PageAt(0).Head as THn).TitleText());
end;

procedure TTestImbed.TestImbedMissingFileErrors;
var
  D: TDocument;
begin
  D := TDocument.Create();
  D.ParseString(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    '.im infwright-test-no-such-file.ipf' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
  AssertEquals(1, D.PageCount());
end;

procedure TTestImbed.TestImbedDecodesCp850File;
var
  D: TDocument;
begin
  // 0x82 is 'é' in the default (ibm850) converter; the imbedded
  // file is decoded MBCS->Unicode before lexing.
  WriteTextFile('infwright-test-imbed.ipf',
    ':h1 res=2. Caf' + Chr($82) + #10);
  D := TDocument.Create();
  D.ParseString(':userdoc.' + #10 +
    '.im infwright-test-imbed.ipf' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals('Café', (D.PageAt(0).Head as THn).TitleText());
end;

end.

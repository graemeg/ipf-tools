unit TestInf;

interface

uses
  SysUtils, blaise.testing, document, elements, cell, outbuffer,
  ipfheader;

type
  TTestInf = class(TTestCase)
  private
    function ParseBuilt(const ASource: string; AInf: Boolean): TDocument;
    function WriteBuilt(const ASource: string; AInf: Boolean): TDocument;
  published
    procedure TestInfHeaderFlagAndNoNameMap;
    procedure TestHlpHeaderFlagAndNameMap;
    procedure TestInfHeadingIdNotInterned;
    procedure TestHlpHeadingIdInterned;
    procedure TestInfGlobalHeadingNoGName;
    procedure TestHlpGlobalHeadingHasGName;
    procedure TestInfGlobalIndexFlagIgnored;
    procedure TestHlpGlobalIndexFlagSetsGlobal;
    procedure TestInfFnIdNotInterned;
    procedure TestInfLinkByRefidStillResolves;
  end;

implementation

function TTestInf.ParseBuilt(const ASource: string; AInf: Boolean): TDocument;
begin
  Result := TDocument.Create();
  Result.SetInfMode(AInf);
  Result.ParseString(ASource);
  Result.Build();
end;

function TTestInf.WriteBuilt(const ASource: string; AInf: Boolean): TDocument;
var
  Buf: TOutBuffer;
begin
  Result := ParseBuilt(ASource, AInf);
  Buf := TOutBuffer.Create();
  try
    Result.Write(Buf);
  finally
    Buf.Free();
  end;
end;

procedure TTestInf.TestInfHeaderFlagAndNoNameMap;
var
  D: TDocument;
begin
  // Document::write for INF: flags = 0x01, the name map is not
  // written (nameCount/nameOffset stay 0), while the res map is.
  D := WriteBuilt(':userdoc.' + #10 +
    ':h1 id=TARGET res=1. Target' + #10 +
    ':p. See :link refid=TARGET. here' + #10 +
    ':euserdoc.' + #10, True);
  AssertEquals(0, D.ErrorCount());
  AssertEquals($01, Ord(D.Header().Flags));
  AssertEquals(0, Int(D.Header().NameCount));
  AssertEquals(0, Int(D.Header().NameOffset));
  AssertEquals(1, Int(D.Header().PanelCount));
  // Header (155 bytes) + res map (1 key word + 1 value word).
  AssertEquals(159, Int(D.Header().TocOffset));
end;

procedure TTestInf.TestHlpHeaderFlagAndNameMap;
var
  D: TDocument;
begin
  D := WriteBuilt(':userdoc.' + #10 +
    ':h1 id=TARGET res=1. Target' + #10 +
    ':euserdoc.' + #10, False);
  AssertEquals(0, D.ErrorCount());
  AssertEquals($10, Ord(D.Header().Flags));
  AssertEquals(1, Int(D.Header().NameCount));
  AssertTrue(D.Header().NameOffset <> 0);
end;

procedure TTestInf.TestInfHeadingIdNotInterned;
var
  D: TDocument;
begin
  // Hn::parseAttributes skips addTextToGD for id=/name= in INF
  // mode, so the id never enters the global dictionary.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 id=UNIQUEID. Heading' + #10 +
    ':euserdoc.' + #10, True);
  AssertEquals(0, D.ErrorCount());
  AssertTrue(D.Dict().FindWord('UNIQUEID') = nil);
end;

procedure TTestInf.TestHlpHeadingIdInterned;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 id=UNIQUEID. Heading' + #10 +
    ':euserdoc.' + #10, False);
  AssertEquals(0, D.ErrorCount());
  AssertTrue(D.Dict().FindWord('UNIQUEID') <> nil);
end;

procedure TTestInf.TestInfGlobalHeadingNoGName;
var
  D: TDocument;
begin
  // Hn::buildTOC registers global ids/names only for HLP files.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 global id=GLOBID. Heading' + #10 +
    ':euserdoc.' + #10, True);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(0, D.GNameCount());
end;

procedure TTestInf.TestHlpGlobalHeadingHasGName;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 global id=GLOBID. Heading' + #10 +
    ':euserdoc.' + #10, False);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(1, D.GNameCount());
end;

procedure TTestInf.TestInfGlobalIndexFlagIgnored;
var
  D: TDocument;
begin
  // I1::parseAttributes only sets global for HLP files.
  D := WriteBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':i1 global. Foo' + #10 +
    ':euserdoc.' + #10, True);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(0, Int(D.ExtHeader().GIndexCount));
end;

procedure TTestInf.TestHlpGlobalIndexFlagSetsGlobal;
var
  D: TDocument;
begin
  D := WriteBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':i1 global. Foo' + #10 +
    ':euserdoc.' + #10, False);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(1, Int(D.ExtHeader().GIndexCount));
end;

procedure TTestInf.TestInfFnIdNotInterned;
var
  D: TDocument;
begin
  // Fn::parseAttributes skips addTextToGD for id= in INF mode.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':fn id=FOOTNOTE. Note text' + #10 +
    ':efn.' + #10 +
    ':euserdoc.' + #10, True);
  AssertEquals(0, D.ErrorCount());
  AssertTrue(D.Dict().FindWord('FOOTNOTE') = nil);
end;

procedure TTestInf.TestInfLinkByRefidStillResolves;
var
  D: TDocument;
begin
  // The name map is still built in memory for INF (only its
  // serialization is skipped), so :link refid= keeps resolving.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 id=TARGET. Target' + #10 +
    ':h1 res=2. Source' + #10 +
    ':p. See :link refid=TARGET. here' + #10 +
    ':euserdoc.' + #10, True);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(2, D.PageCount());
end;

end.

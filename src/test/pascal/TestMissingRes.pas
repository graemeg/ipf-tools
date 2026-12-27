unit TestMissingRes;

interface

uses
  SysUtils, blaise.testing, document, cell, elements;

type
  TTestMissingRes = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
  published
    // Hn::buildTOC calls Document::addRes unconditionally for HLP
    // files; addRes throws ERR3_MISSINGRES for key 0. INF files
    // only register when res is set.
    procedure TestHlpHeadingWithoutResErrors;
    procedure TestHlpHeadingWithResNoError;
    procedure TestInfHeadingWithoutResNoError;
    procedure TestDuplicateResErrors;
    procedure TestSecondHeadingWithoutResErrors;
    procedure TestHeadingWithIdButNoResErrors;
    procedure TestExplicitZeroResErrors;
  end;

implementation

function TTestMissingRes.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

procedure TTestMissingRes.TestHlpHeadingWithoutResErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
    ':p. Body' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(1, D.ErrorCount());
end;

procedure TTestMissingRes.TestHlpHeadingWithResNoError;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. Body' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
end;

procedure TTestMissingRes.TestInfHeadingWithoutResNoError;
var
  D: TDocument;
begin
  D := TDocument.Create();
  D.SetInfMode(True);
  D.ParseString(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
    ':p. Body' + #10 +
    ':euserdoc.' + #10);
  D.Build();
  AssertEquals(0, D.ErrorCount());
end;

procedure TTestMissingRes.TestDuplicateResErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. One' + #10 +
    ':h1 res=1. Two' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(1, D.ErrorCount());
end;

procedure TTestMissingRes.TestSecondHeadingWithoutResErrors;
var
  D: TDocument;
begin
  // Every heading starts a new page, so a following :h2 is a
  // page root too and needs its own res=.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Top' + #10 +
    ':h2. Nested' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(1, D.ErrorCount());
end;

procedure TTestMissingRes.TestHeadingWithIdButNoResErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 id=MYID. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(1, D.ErrorCount());
end;

procedure TTestMissingRes.TestExplicitZeroResErrors;
var
  D: TDocument;
begin
  // res=0 fails the 1..64000 parse check and leaves FRes at 0,
  // so buildTOC reports ERR3_MISSINGRES as well: two errors.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=0. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(2, D.ErrorCount());
end;

end.

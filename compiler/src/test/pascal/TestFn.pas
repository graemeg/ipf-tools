unit TestFn;

interface

uses
  SysUtils, blaise.testing, document, elements, cell, outbuffer;

type
  TTestFn = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
  published
    procedure TestFnParsesAndInternsId;
    procedure TestFnUnknownAttributeErrors;
    procedure TestFnMissingIdErrors;
    procedure TestFnFlagErrors;
    procedure TestEfNWithAttributeErrors;
    procedure TestEfNPlainParses;
    procedure TestFnBodyEncodesParagraph;
  end;

implementation

function TTestFn.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

procedure TTestFn.TestFnParsesAndInternsId;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. Body.' + #10 +
    ':fn id=NOTE. Footnote text' + #10 +
    ':efn.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(2, D.PageCount());
  AssertTrue(D.Dict().FindWord('NOTE') <> nil);
end;

procedure TTestFn.TestFnUnknownAttributeErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':fn id=NOTE foo=bar. Footnote' + #10 +
    ':efn.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestFn.TestFnMissingIdErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':fn. Footnote' + #10 +
    ':efn.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestFn.TestFnFlagErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':fn id=NOTE global. Footnote' + #10 +
    ':efn.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestFn.TestEfNWithAttributeErrors;
var
  D: TDocument;
begin
  // Fn::parse uses Tag::parseAttributes for :efn, which reports
  // attributes instead of silently skipping them.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':fn id=NOTE. Footnote' + #10 +
    ':efn foo=bar.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestFn.TestEfNPlainParses;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':fn id=NOTE. Footnote' + #10 +
    ':efn.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
end;

procedure TTestFn.TestFnBodyEncodesParagraph;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':fn id=NOTE.' + #10 +
    ':p. Footnote body' + #10 +
    ':efn.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  // Footnote page cell starts with the paragraph marker.
  AssertEquals($FA, OrdAt(D.CellAt(1).EncodedText, 0));
end;

end.

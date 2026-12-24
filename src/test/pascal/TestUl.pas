unit TestUl;

interface

uses
  SysUtils, blaise.testing, document;

type
  TTestUl = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
  published
    procedure TestCompactFlagParses;
    procedure TestVeryCompactFlagParses;
    procedure TestUnknownFlagErrors;
    procedure TestAttributeErrors;
  end;

implementation

function TTestUl.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

procedure TTestUl.TestCompactFlagParses;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
    ':ul compact.' + #10 +
    ':li. one' + #10 +
    ':li. two' + #10 +
    ':eul.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
end;

procedure TTestUl.TestVeryCompactFlagParses;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
    ':ul verycompact.' + #10 +
    ':li. one' + #10 +
    ':eul.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
end;

procedure TTestUl.TestUnknownFlagErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
    ':ul tight.' + #10 +
    ':li. one' + #10 +
    ':eul.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestUl.TestAttributeErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
    ':ul bullet=dash.' + #10 +
    ':li. one' + #10 +
    ':eul.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

end.

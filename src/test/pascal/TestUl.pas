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
    procedure TestNestedUlParses;
    procedure TestNestedSlParmlInUlLiParse;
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

procedure TTestUl.TestNestedUlParses;
var
  D: TDocument;
begin
  // :ul nested in :li is legal (Ul::parse handles it), like :ol.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
    ':ul.' + #10 +
    ':li. outer' + #10 +
    ':ul.' + #10 +
    ':li. inner' + #10 +
    ':eul.' + #10 +
    ':eul.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
end;

procedure TTestUl.TestNestedSlParmlInUlLiParse;
var
  D: TDocument;
begin
  // UlLi::parse uses parseBlock, so :sl and :parml nest in :li.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
    ':ul.' + #10 +
    ':li. outer' + #10 +
    ':sl.' + #10 +
    ':li. step' + #10 +
    ':esl.' + #10 +
    ':parml.' + #10 +
    ':pt. item' + #10 +
    ':eparml.' + #10 +
    ':eul.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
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

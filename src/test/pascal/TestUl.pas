unit TestUl;

interface

uses
  SysUtils, blaise.testing, document, elements, cell;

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
    procedure TestLiEmitsLevelZeroBullet;
    procedure TestNestedLiEmitsLevelOneBullet;
    procedure TestCompactLiEmitsLineBreak;
    procedure TestPlainLiEmitsEndParagraph;
    procedure TestNestedUlEndsWithoutLineBreak;
    procedure TestUlUnknownTagReturnsToParent;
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
    ':h1 res=1. Heading' + #10 +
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
    ':h1 res=1. Heading' + #10 +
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
    ':h1 res=1. Heading' + #10 +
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
    ':h1 res=1. Heading' + #10 +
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
    ':h1 res=1. Heading' + #10 +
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
    ':h1 res=1. Heading' + #10 +
    ':ul bullet=dash.' + #10 +
    ':li. one' + #10 +
    ':eul.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

function CountByte(const Data: string; AByte: Byte): Int;
var
  I: Int;
begin
  Result := 0;
  for I := 0 to Length(Data) - 1 do
    if OrdAt(Data, I) = AByte then
      Inc(Result);
end;

function FindByte(const Data: string; AByte: Byte): Int;
var
  I: Int;
begin
  Result := -1;
  for I := 0 to Length(Data) - 1 do
    if OrdAt(Data, I) = AByte then
    begin
      Result := I;
      Exit;
    end;
end;

procedure TTestUl.TestLiEmitsLevelZeroBullet;
var
  D: TDocument;
  C: TCell;
  Ld: Int;
  Data: string;
  I: Int;
begin
  // Default NLS ulItemId1 is '•' (single codepoint): the cell gets
  // TOGGLE_SPACING, SPACE, TOGGLE_SPACING, then the bullet word.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ul.' + #10 +
    ':li. one' + #10 +
    ':eul.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertTrue(D.Dict().FindIndex('•') >= 0);
  C := D.CellAt(0);
  Ld := Int(C.LDIndex(D.Dict().FindIndex('•')));
  Data := C.EncodedText;
  for I := 0 to Length(Data) - 5 do
    if (OrdAt(Data, I) = CellToggleSpacing) and
       (OrdAt(Data, I + 1) = CellSpace) and
       (OrdAt(Data, I + 2) = CellToggleSpacing) and
       (OrdAt(Data, I + 3) = Ld) and
       (OrdAt(Data, I + 4) = 0) then
      Exit;
  AssertTrue('single-char bullet encoding not found in cell', False);
end;

procedure TTestUl.TestNestedLiEmitsLevelOneBullet;
var
  D: TDocument;
begin
  // Nested :ul cycles to ulItemId2 ('-' by default).
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ul.' + #10 +
    ':li. outer' + #10 +
    ':ul.' + #10 +
    ':li. inner' + #10 +
    ':eul.' + #10 +
    ':eul.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertTrue(D.Dict().FindIndex('•') >= 0);
  AssertTrue(D.Dict().FindIndex('-') >= 0);
end;

procedure TTestUl.TestCompactLiEmitsLineBreak;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ul compact.' + #10 +
    ':li. one' + #10 +
    ':li. two' + #10 +
    ':eul.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertTrue('compact list emits a line break',
    FindByte(D.CellAt(0).EncodedText, CellLineBreak) >= 0);
end;

procedure TTestUl.TestPlainLiEmitsEndParagraph;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ul.' + #10 +
    ':li. one' + #10 +
    ':li. two' + #10 +
    ':eul.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  // Plain items use END_PARAGRAPH; the only line break is the
  // trailing BrCmd after the top-level :eul.
  AssertEquals(1, CountByte(D.CellAt(0).EncodedText, CellLineBreak));
end;

procedure TTestUl.TestNestedUlEndsWithoutLineBreak;
var
  D: TDocument;
begin
  // The nested :ul's :eul is not top level, so no trailing break
  // for it; the outer :eul contributes the single line break.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ul.' + #10 +
    ':li. outer' + #10 +
    ':ul.' + #10 +
    ':li. inner' + #10 +
    ':eul.' + #10 +
    ':eul.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(1, CountByte(D.CellAt(0).EncodedText, CellLineBreak));
end;

procedure TTestUl.TestUlUnknownTagReturnsToParent;
var
  D: TDocument;
  I: Int;
  HasNoEndList: Boolean;
begin
  // :p inside :ul: Ul::parse reports ERR1_NOENDLIST and returns
  // the token unconsumed, so the heading parses :p as its child.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ul.' + #10 +
    ':li. one' + #10 +
    ':p. After the list.' + #10 +
    ':euserdoc.' + #10);
  HasNoEndList := False;
  for I := 0 to D.ErrorCount() - 1 do
    if Pos('end the list is missing', D.ErrorAt(I)) >= 0 then
      HasNoEndList := True;
  AssertTrue(HasNoEndList);
  AssertTrue(D.PageAt(0).Head.ChildAt(1) is TP);
end;

end.

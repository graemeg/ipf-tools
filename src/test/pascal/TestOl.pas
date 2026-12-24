unit TestOl;

interface

uses
  SysUtils, blaise.testing, document, elements, cell;

type
  TTestOl = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    function CellByte(const ACell: TCell; AIndex: Int): Int;
  published
    procedure TestOrderedListParsesItems;
    procedure TestOrderedListEncodesNumbers;
    procedure TestOrderedListCompactFlag;
    procedure TestNestedListsInOlLiParse;
    procedure TestParmlInOlLiParses;
    procedure TestNestedOrderedListUsesLetters;
    procedure TestOrderedListUnknownTagInListErrors;
    procedure TestTopLevelOlEndsWithLineBreak;
  end;

implementation

function TTestOl.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

function TTestOl.CellByte(const ACell: TCell; AIndex: Int): Int;
begin
  Result := OrdAt(ACell.EncodedText, AIndex);
end;

procedure TTestOl.TestOrderedListParsesItems;
var
  D: TDocument;
  Ol: TElement;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
    ':ol.' + #10 +
    ':li. one' + #10 +
    ':li. two' + #10 +
    ':eol.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(1, D.PageCount());
  Ol := D.PageAt(0).Head.ChildAt(0);
  AssertTrue(Ol is TOl);
  AssertEquals(2, Ol.ChildCount());
  AssertTrue(Ol.ChildAt(0) is TOlLi);
  AssertTrue(Ol.ChildAt(1) is TOlLi);
end;

procedure TTestOl.TestOrderedListEncodesNumbers;
var
  D: TDocument;
  C: TCell;
  I: Int;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
    ':ol.' + #10 +
    ':li. one' + #10 +
    ':li. two' + #10 +
    ':eol.' + #10 +
    ':euserdoc.' + #10);
  if D.ErrorCount() > 0 then WriteLn('ERR: ' + D.ErrorAt(0));
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // Local dictionary is sorted by global index: '.' LD0, '1' LD1,
  // '2' LD2, 'one' LD3, 'two' LD4. Item 1: ESC 03 02 01,
  // END_PARAGRAPH, '1', '.', ESC 03 02 04, 'one'. Item 2 likewise.
  // :eol restores the margin.
  // Trailing BrCmd after :eol (top level).
  AssertEquals(35, C.TextCount());
  AssertEquals($FF, CellByte(C, 0));
  AssertEquals(3, CellByte(C, 1));
  AssertEquals(2, CellByte(C, 2));
  AssertEquals(1, CellByte(C, 3));
  AssertEquals($FA, CellByte(C, 4));
  AssertEquals(1, CellByte(C, 5));
  AssertEquals(0, CellByte(C, 7));
  AssertEquals($FF, CellByte(C, 9));
  AssertEquals(3, CellByte(C, 10));
  AssertEquals(2, CellByte(C, 11));
  AssertEquals(4, CellByte(C, 12));
  AssertEquals(3, CellByte(C, 13));
  AssertEquals(2, CellByte(C, 20));
  AssertEquals(0, CellByte(C, 22));
  AssertEquals(4, CellByte(C, 28));
  AssertEquals($FF, CellByte(C, 30));
  AssertEquals(3, CellByte(C, 31));
  AssertEquals(2, CellByte(C, 32));
  AssertEquals(1, CellByte(C, 33));
end;

procedure TTestOl.TestOrderedListCompactFlag;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
    ':ol compact.' + #10 +
    ':li. one' + #10 +
    ':eol.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
end;

procedure TTestOl.TestNestedListsInOlLiParse;
var
  D: TDocument;
begin
  // OlLi::parse uses parseBlock, so block lists may nest in :li.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
    ':ol.' + #10 +
    ':li. outer' + #10 +
    ':ul.' + #10 +
    ':li. bullet' + #10 +
    ':eul.' + #10 +
    ':ol.' + #10 +
    ':li. nested' + #10 +
    ':eol.' + #10 +
    ':eol.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
end;

procedure TTestOl.TestParmlInOlLiParses;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
    ':ol.' + #10 +
    ':li. outer' + #10 +
    ':parml.' + #10 +
    ':pt. item' + #10 +
    ':eparml.' + #10 +
    ':eol.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
end;

procedure TTestOl.TestNestedOrderedListUsesLetters;
var
  D: TDocument;
  Ul: TElement;
  Ol: TElement;
  Li: TOlLi;
begin
  // :ol nested in :ul is at nest level 1, so items are lettered
  // (a, b, ...) and closed with ')' instead of '.'.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
    ':ul.' + #10 +
    ':li. outer' + #10 +
    ':ol.' + #10 +
    ':li. inner' + #10 +
    ':eol.' + #10 +
    ':eul.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Ul := D.PageAt(0).Head.ChildAt(0);
  AssertTrue(Ul is TUl);
  // The :li's children are the inline word 'outer' then the nested :ol.
  Ol := Ul.ChildAt(0).ChildAt(1);
  AssertTrue(Ol is TOl);
  Li := Ol.ChildAt(0) as TOlLi;
  AssertEquals('a', Li.NumberText());
  AssertEquals(')', Li.CloserText());
end;

procedure TTestOl.TestOrderedListUnknownTagInListErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
    ':ol.' + #10 +
    ':li. one' + #10 +
    ':bogus.' + #10 +
    ':eol.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestOl.TestTopLevelOlEndsWithLineBreak;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
    ':ol.' + #10 +
    ':li. one' + #10 +
    ':eol.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals(CellLineBreak, CellByte(C, C.TextCount() - 1));
end;

end.

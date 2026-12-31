unit TestOl;

interface

uses
  SysUtils, blaise.testing, document, elements, cell;

type
  TTestOl = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    function CellByte(const ACell: TCell; AIndex: Int): Int;
    function LmStart(const ACell: TCell; ANth: Int): Int;
  published
    procedure TestOrderedListParsesItems;
    procedure TestOrderedListEncodesNumbers;
    procedure TestOrderedListCompactFlag;
    procedure TestNestedListsInOlLiParse;
    procedure TestParmlInOlLiParses;
    procedure TestNestedOrderedListInUlUsesNumbers;
    procedure TestNestedOrderedListInOlUsesLetters;
    procedure TestOrderedListUnknownTagInListErrors;
    procedure TestTopLevelOlEndsWithLineBreak;
    procedure TestOlCompactFirstItemParagraphRestBreaks;
    procedure TestOlVeryCompactAllItemsBreak;
    procedure TestOlUnknownAttributeErrors;
    procedure TestOlUnknownFlagErrors;
    procedure TestOlNestedDirectChildParses;
    procedure TestOlDirectDlChildParses;
    procedure TestOlLpDirectChildParses;
    procedure TestOlEndOlAttributesError;
    procedure TestOlDoubleDigitItemUsesToggle;
    procedure TestOlUnknownTagInOlErrorsNoEndList;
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

// Index of the Nth (1-based) Lm(1) escape: ESC, 3, 2, 1. Each
// :li header starts with one, so this locates an item's bytes.
function TTestOl.LmStart(const ACell: TCell; ANth: Int): Int;
var
  I: Int;
  Seen: Int;
begin
  Seen := 0;
  Result := -1;
  for I := 0 to Length(ACell.EncodedText) - 4 do
    if (OrdAt(ACell.EncodedText, I) = $FF) and
       (OrdAt(ACell.EncodedText, I + 1) = 3) and
       (OrdAt(ACell.EncodedText, I + 2) = 2) and
       (OrdAt(ACell.EncodedText, I + 3) = 1) then
    begin
      Inc(Seen);
      if Seen = ANth then
      begin
        Result := I;
        Exit;
      end;
    end;
end;

procedure TTestOl.TestOrderedListParsesItems;
var
  D: TDocument;
  Ol: TElement;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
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
    ':h1 res=1. Heading' + #10 +
    ':ol.' + #10 +
    ':li. one' + #10 +
    ':li. two' + #10 +
    ':eol.' + #10 +
    ':euserdoc.' + #10);
  if D.ErrorCount() > 0 then WriteLn('ERR: ' + D.ErrorAt(0));
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // Local dictionary is sorted by global index: '.' LD0, '1' LD1,
  // '2' LD2, 'one' LD3, 'two' LD4. Each item: ESC 03 02 01 (Lm 1),
  // END_PARAGRAPH, TOGGLE, SPACE, number word, TOGGLE, closer
  // word, ESC 03 02 04 (Lm 4), then the item text. :eol restores
  // the margin; a trailing BrCmd follows (top level).
  AssertEquals(41, C.TextCount());
  AssertEquals($FF, CellByte(C, 0));
  AssertEquals(3, CellByte(C, 1));
  AssertEquals(2, CellByte(C, 2));
  AssertEquals(1, CellByte(C, 3));
  AssertEquals($FA, CellByte(C, 4));
  AssertEquals(CellToggleSpacing, CellByte(C, 5));
  AssertEquals(CellSpace, CellByte(C, 6));
  AssertEquals(1, CellByte(C, 7));
  AssertEquals(0, CellByte(C, 8));
  AssertEquals(CellToggleSpacing, CellByte(C, 9));
  AssertEquals(0, CellByte(C, 10));
  AssertEquals(0, CellByte(C, 11));
  AssertEquals($FF, CellByte(C, 12));
  AssertEquals(3, CellByte(C, 13));
  AssertEquals(2, CellByte(C, 14));
  AssertEquals(4, CellByte(C, 15));
  AssertEquals(3, CellByte(C, 16));
  AssertEquals($FF, CellByte(C, 18));
  AssertEquals($FA, CellByte(C, 22));
  AssertEquals(CellToggleSpacing, CellByte(C, 23));
  AssertEquals(CellSpace, CellByte(C, 24));
  AssertEquals(2, CellByte(C, 25));
  AssertEquals($FF, CellByte(C, 36));
  AssertEquals(1, CellByte(C, 39));
  AssertEquals(CellLineBreak, CellByte(C, 40));
end;

procedure TTestOl.TestOrderedListCompactFlag;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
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
    ':h1 res=1. Heading' + #10 +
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
    ':h1 res=1. Heading' + #10 +
    ':ol.' + #10 +
    ':li. outer' + #10 +
    ':parml.' + #10 +
    ':pt. item' + #10 +
    ':eparml.' + #10 +
    ':eol.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
end;

procedure TTestOl.TestNestedOrderedListInUlUsesNumbers;
var
  D: TDocument;
  Ul: TElement;
  Ol: TElement;
  Li: TOlLi;
begin
  // Ul::parse passes nest level 0 for an :ol child, so items are
  // numbered and closed with '.', not lettered (milestone 79).
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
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
  AssertEquals('1', Li.NumberText());
  AssertEquals('.', Li.CloserText());
end;

procedure TTestOl.TestNestedOrderedListInOlUsesLetters;
var
  D: TDocument;
  Ol: TElement;
  Inner: TElement;
  Li: TOlLi;
begin
  // Ol::parse passes _nestLevel + 1 for an :ol child, so the inner
  // list is at nest level 1: lettered items closed with ')'.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ol.' + #10 +
    ':li. outer' + #10 +
    ':ol.' + #10 +
    ':li. inner' + #10 +
    ':eol.' + #10 +
    ':eol.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Ol := D.PageAt(0).Head.ChildAt(0);
  AssertTrue(Ol is TOl);
  Inner := Ol.ChildAt(0).ChildAt(1);
  AssertTrue(Inner is TOl);
  Li := Inner.ChildAt(0) as TOlLi;
  AssertEquals('a', Li.NumberText());
  AssertEquals(')', Li.CloserText());
end;

procedure TTestOl.TestOrderedListUnknownTagInListErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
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
    ':h1 res=1. Heading' + #10 +
    ':ol.' + #10 +
    ':li. one' + #10 +
    ':eol.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals(CellLineBreak, CellByte(C, C.TextCount() - 1));
end;

procedure TTestOl.TestOlCompactFirstItemParagraphRestBreaks;
var
  D: TDocument;
  C: TCell;
  First: Int;
  Second: Int;
begin
  // Ol::parse passes _compact && !needLine: the first item still
  // gets a P (END_PARAGRAPH); later items get a BrCmd.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ol compact.' + #10 +
    ':li. one' + #10 +
    ':li. two' + #10 +
    ':eol.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  First := LmStart(C, 1);
  Second := LmStart(C, 2);
  AssertTrue(First >= 0);
  AssertTrue(Second >= 0);
  AssertEquals(CellEndParagraph, CellByte(C, First + 4));
  AssertEquals(CellLineBreak, CellByte(C, Second + 4));
end;

procedure TTestOl.TestOlVeryCompactAllItemsBreak;
var
  D: TDocument;
  C: TCell;
begin
  // verycompact sets the compact flag for every item, first
  // included.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ol verycompact.' + #10 +
    ':li. one' + #10 +
    ':li. two' + #10 +
    ':eol.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals(CellLineBreak, CellByte(C, LmStart(C, 1) + 4));
  AssertEquals(CellLineBreak, CellByte(C, LmStart(C, 2) + 4));
end;

procedure TTestOl.TestOlUnknownAttributeErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ol foo=bar.' + #10 +
    ':li. one' + #10 +
    ':eol.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(1, D.ErrorCount());
  AssertTrue(Pos('Warning 103: ', D.ErrorAt(0)) >= 0);
end;

procedure TTestOl.TestOlUnknownFlagErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ol bogus.' + #10 +
    ':li. one' + #10 +
    ':eol.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(1, D.ErrorCount());
  AssertTrue(Pos('Warning 103: ', D.ErrorAt(0)) >= 0);
end;

procedure TTestOl.TestOlNestedDirectChildParses;
var
  D: TDocument;
begin
  // Ol::parse handles a nested :ol directly, not only inside :li.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ol.' + #10 +
    ':li. outer' + #10 +
    ':ol.' + #10 +
    ':li. inner' + #10 +
    ':eol.' + #10 +
    ':eol.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
end;

procedure TTestOl.TestOlDirectDlChildParses;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ol.' + #10 +
    ':li. outer' + #10 +
    ':dl.' + #10 +
    ':dt. term' + #10 +
    ':dd. def' + #10 +
    ':edl.' + #10 +
    ':eol.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
end;

procedure TTestOl.TestOlLpDirectChildParses;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ol.' + #10 +
    ':li. one' + #10 +
    ':lp. more' + #10 +
    ':eol.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
end;

procedure TTestOl.TestOlEndOlAttributesError;
var
  D: TDocument;
begin
  // EOl has no parse() in the C++: base parseAttributes reports
  // attributes/flags instead of silently skipping them.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ol.' + #10 +
    ':li. one' + #10 +
    ':eol foo.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(1, D.ErrorCount());
  AssertTrue(Pos('Warning 104: ', D.ErrorAt(0)) >= 0);
end;

procedure TTestOl.TestOlDoubleDigitItemUsesToggle;
var
  D: TDocument;
  C: TCell;
  I: Int;
  First: Int;
  Tenth: Int;
begin
  // Items 1..9 get LiteralWhiteSpace (TOGGLE, SPACE) before the
  // number; item 10+ gets a toggle-spaced number word instead.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ol.' + #10 +
    ':li. a' + #10 +
    ':li. b' + #10 +
    ':li. c' + #10 +
    ':li. d' + #10 +
    ':li. e' + #10 +
    ':li. f' + #10 +
    ':li. g' + #10 +
    ':li. h' + #10 +
    ':li. i' + #10 +
    ':li. j' + #10 +
    ':eol.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  First := LmStart(C, 1);
  Tenth := LmStart(C, 10);
  AssertTrue(First >= 0);
  AssertTrue(Tenth >= 0);
  // After Lm(1) + END_PARAGRAPH: TOGGLE, SPACE, number word.
  AssertEquals(CellToggleSpacing, CellByte(C, First + 5));
  AssertEquals(CellSpace, CellByte(C, First + 6));
  // Item 10: TOGGLE directly before the number word, no SPACE.
  AssertEquals(CellToggleSpacing, CellByte(C, Tenth + 5));
  AssertTrue(CellByte(C, Tenth + 6) <> CellSpace);
end;

procedure TTestOl.TestOlUnknownTagInOlErrorsNoEndList;
var
  D: TDocument;
  I: Int;
  Found: Boolean;
begin
  // A known block tag Ol::parse does not handle is
  // ERR1_NOENDLIST (116) and the token is returned unconsumed.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ol.' + #10 +
    ':p. stray' + #10 +
    ':li. one' + #10 +
    ':eol.' + #10 +
    ':euserdoc.' + #10);
  Found := False;
  for I := 0 to D.ErrorCount() - 1 do
    if Pos('Warning 116: ', D.ErrorAt(I)) >= 0 then
      Found := True;
  AssertTrue(Found);
end;

end.

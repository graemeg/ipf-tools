unit TestListNestLevel;

interface

uses
  SysUtils, blaise.testing, document, cell, elements;

type
  TTestListNestLevel = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    function DictHas(D: TDocument; const AText: string): Boolean;
    function LineBreakCount(const AData: string): Int;
  published
    // The C++ container parse() methods pass nest level 0 (not
    // _nestLevel + 1) for specific children:
    //   Ul: Ol, Sl;  Ol: Sl, Ul;  Sl: (all +1);
    //   Dl: Sl;  Parml: Sl.
    // :li classes return unhandled list tokens to the container,
    // so item-level nesting follows the same per-parent table.
    procedure TestOlInUlLiUsesNumbers;
    procedure TestOlDirectChildOfUlUsesNumbers;
    procedure TestUlInOlLiUsesLevelZeroBullet;
    procedure TestUlDirectChildOfOlUsesLevelZeroBullet;
    procedure TestUlInUlLiUsesLevelOneBullet;
    procedure TestOlInOlLiUsesLetters;
    procedure TestOlInSlLiUsesLetters;
    procedure TestUlInSlLiUsesLevelOneBullet;
    procedure TestSlInUlLiGetsEndTagBreak;
    procedure TestOlInUlLiGetsEndTagBreak;
    procedure TestSlInDlGetsEndTagBreak;
    procedure TestSlInParmlGetsEndTagBreak;
    procedure TestDlInUlLiStaysNested;
  end;

implementation

function TTestListNestLevel.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

function TTestListNestLevel.DictHas(D: TDocument; const AText: string): Boolean;
begin
  Result := D.Dict().FindWord(AText) <> nil;
end;

// TBrCmd.BuildText emits exactly one CellLineBreak; non-compact
// items emit CellEndParagraph instead. A list at nest level 0
// appends a TBrCmd after its end element in Linearize.
function TTestListNestLevel.LineBreakCount(const AData: string): Int;
var
  I: Int;
begin
  Result := 0;
  for I := 0 to Length(AData) - 1 do
    if OrdAt(AData, I) = CellLineBreak then
      Inc(Result);
end;

procedure TTestListNestLevel.TestOlInUlLiUsesNumbers;
var
  D: TDocument;
  Ul: TElement;
  Ol: TElement;
  Li: TOlLi;
begin
  // :ol nested in :ul :li has nest level 0 in the C++ (Ul::parse
  // passes 0), so items are numbered, not lettered.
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
  Ol := Ul.ChildAt(0).ChildAt(1);
  AssertTrue(Ol is TOl);
  Li := Ol.ChildAt(0) as TOlLi;
  AssertEquals('1', Li.NumberText());
  AssertEquals('.', Li.CloserText());
end;

procedure TTestListNestLevel.TestOlDirectChildOfUlUsesNumbers;
var
  D: TDocument;
  Ul: TElement;
  Li: TOlLi;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ul.' + #10 +
    ':ol.' + #10 +
    ':li. inner' + #10 +
    ':eol.' + #10 +
    ':eul.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Ul := D.PageAt(0).Head.ChildAt(0);
  AssertTrue(Ul is TUl);
  AssertTrue(Ul.ChildAt(0) is TOl);
  Li := Ul.ChildAt(0).ChildAt(0) as TOlLi;
  AssertEquals('1', Li.NumberText());
  AssertEquals('.', Li.CloserText());
end;

procedure TTestListNestLevel.TestUlInOlLiUsesLevelZeroBullet;
var
  D: TDocument;
begin
  // :ul nested in :ol :li has nest level 0 in the C++ (Ol::parse
  // passes 0), so the bullet is ulItemId1 ('•'), not ulItemId2.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ol.' + #10 +
    ':li. outer' + #10 +
    ':ul.' + #10 +
    ':li. inner' + #10 +
    ':eul.' + #10 +
    ':eol.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertTrue(DictHas(D, '•'));
  AssertTrue(not DictHas(D, '-'))
end;

procedure TTestListNestLevel.TestUlDirectChildOfOlUsesLevelZeroBullet;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ol.' + #10 +
    ':ul.' + #10 +
    ':li. inner' + #10 +
    ':eul.' + #10 +
    ':eol.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertTrue(DictHas(D, '•'));
  AssertTrue(not DictHas(D, '-'))
end;

procedure TTestListNestLevel.TestUlInUlLiUsesLevelOneBullet;
var
  D: TDocument;
begin
  // :ul in :ul stays _nestLevel + 1: bullet cycles to '-'.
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
  AssertTrue(DictHas(D, '•'));
  AssertTrue(DictHas(D, '-'));
end;

procedure TTestListNestLevel.TestOlInOlLiUsesLetters;
var
  D: TDocument;
  Ol: TElement;
  Inner: TElement;
  Li: TOlLi;
begin
  // :ol in :ol stays _nestLevel + 1: odd level letters.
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

procedure TTestListNestLevel.TestOlInSlLiUsesLetters;
var
  D: TDocument;
  Sl: TElement;
  Inner: TElement;
  Li: TOlLi;
begin
  // Sl::parse passes _nestLevel + 1 for every child.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':sl.' + #10 +
    ':li. outer' + #10 +
    ':ol.' + #10 +
    ':li. inner' + #10 +
    ':eol.' + #10 +
    ':esl.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Sl := D.PageAt(0).Head.ChildAt(0);
  AssertTrue(Sl is TSl);
  Inner := Sl.ChildAt(0).ChildAt(1);
  AssertTrue(Inner is TOl);
  Li := Inner.ChildAt(0) as TOlLi;
  AssertEquals('a', Li.NumberText());
  AssertEquals(')', Li.CloserText());
end;

procedure TTestListNestLevel.TestUlInSlLiUsesLevelOneBullet;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':sl.' + #10 +
    ':li. outer' + #10 +
    ':ul.' + #10 +
    ':li. inner' + #10 +
    ':eul.' + #10 +
    ':esl.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  // Only the nested :ul contributes a bullet, at level 1 ('-');
  // :sl itself has no bullet, so '•' is never interned.
  AssertTrue(DictHas(D, '-'));
  AssertTrue(not DictHas(D, '•'));
end;

procedure TTestListNestLevel.TestSlInUlLiGetsEndTagBreak;
var
  D: TDocument;
begin
  // :sl at nest level 0 appends a TBrCmd after :esl, like the
  // top-level :ul after :eul: two line breaks in the cell.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ul.' + #10 +
    ':li. outer' + #10 +
    ':sl.' + #10 +
    ':li. step' + #10 +
    ':esl.' + #10 +
    ':eul.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(2, LineBreakCount(D.CellAt(0).EncodedText));
end;

procedure TTestListNestLevel.TestOlInUlLiGetsEndTagBreak;
var
  D: TDocument;
begin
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
  AssertEquals(2, LineBreakCount(D.CellAt(0).EncodedText));
end;

procedure TTestListNestLevel.TestSlInDlGetsEndTagBreak;
var
  D: TDocument;
begin
  // Dl::parse passes nest level 0 for a direct :sl child.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':dl.' + #10 +
    ':sl.' + #10 +
    ':li. step' + #10 +
    ':esl.' + #10 +
    ':edl.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(2, LineBreakCount(D.CellAt(0).EncodedText));
end;

procedure TTestListNestLevel.TestSlInParmlGetsEndTagBreak;
var
  D: TDocument;
begin
  // Parml::parse passes nest level 0 for a direct :sl child.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':parml.' + #10 +
    ':sl.' + #10 +
    ':li. step' + #10 +
    ':esl.' + #10 +
    ':eparml.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(2, LineBreakCount(D.CellAt(0).EncodedText));
end;

procedure TTestListNestLevel.TestDlInUlLiStaysNested;
var
  D: TDocument;
begin
  // :dl in :ul stays _nestLevel + 1 (only Ol/Sl reset to 0);
  // the nested :dl has no end-tag break, only the outer :ul.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ul.' + #10 +
    ':li. outer' + #10 +
    ':dl.' + #10 +
    ':dt. term' + #10 +
    ':dd. definition' + #10 +
    ':edl.' + #10 +
    ':eul.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(1, LineBreakCount(D.CellAt(0).EncodedText));
end;

end.

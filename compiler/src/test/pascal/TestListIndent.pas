unit TestListIndent;

interface

uses
  SysUtils, blaise.testing, document, cell;

type
  TTestListIndent = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    function HasLm(const AData: string; AIndent: Int): Boolean;
  published
    procedure TestNestedUlIndent;
    procedure TestSingleUlHasNoNestedIndent;
    procedure TestTripleNestedUlIndent;
    procedure TestOlNestedInUlIndent;
    procedure TestSlNestedInUlIndent;
    procedure TestSlNestedInSlIndent;
    procedure TestTripleSlIndent;
    procedure TestDlNestedInUlIndent;
    procedure TestParmlNestedInUlIndent;
    procedure TestLpDirectChildOfUl;
    procedure TestLpDirectChildOfOl;
    procedure TestLpDirectChildOfSl;
    procedure TestUlDirectChildOfUl;
    procedure TestDlIndentNestedInUl;
  end;

implementation

function TTestListIndent.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

// A set-left-margin escape is CellEscape, 3, 2, indent.
function TTestListIndent.HasLm(const AData: string; AIndent: Int): Boolean;
var
  I: Int;
begin
  Result := False;
  for I := 0 to Length(AData) - 4 do
    if (OrdAt(AData, I) = CellEscape) and (OrdAt(AData, I + 1) = 3) and
       (OrdAt(AData, I + 2) = 2) and (OrdAt(AData, I + 3) = AIndent) then
      Exit(True);
end;

procedure TTestListIndent.TestNestedUlIndent;
var
  D: TDocument;
begin
  // Nested :ul in :ul :li: inner items use indent 4, bullet margin 6.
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
  AssertTrue('nested :ul item uses indent 4',
    HasLm(D.CellAt(0).EncodedText, 4));
  AssertTrue('nested :ul bullet margin is indent + 2',
    HasLm(D.CellAt(0).EncodedText, 6));
end;

procedure TTestListIndent.TestSingleUlHasNoNestedIndent;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ul.' + #10 +
    ':li. one' + #10 +
    ':eul.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertTrue('top-level :ul uses indent 1',
    HasLm(D.CellAt(0).EncodedText, 1));
  AssertTrue('top-level :ul bullet margin is 3',
    HasLm(D.CellAt(0).EncodedText, 3));
  AssertTrue('top-level :ul must not use nested indent 4',
    not HasLm(D.CellAt(0).EncodedText, 4));
end;

procedure TTestListIndent.TestTripleNestedUlIndent;
var
  D: TDocument;
begin
  // Indents: 1 -> 4 -> 7 (== 1 ? 4 : indent + 3).
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ul.' + #10 +
    ':li. one' + #10 +
    ':ul.' + #10 +
    ':li. two' + #10 +
    ':ul.' + #10 +
    ':li. three' + #10 +
    ':eul.' + #10 +
    ':eul.' + #10 +
    ':eul.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertTrue('third-level :ul uses indent 7',
    HasLm(D.CellAt(0).EncodedText, 7));
  AssertTrue('third-level :ul bullet margin is 9',
    HasLm(D.CellAt(0).EncodedText, 9));
end;

procedure TTestListIndent.TestOlNestedInUlIndent;
var
  D: TDocument;
begin
  // :ol nested in :ul :li: OlLi uses indent 4, number margin 7.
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
  AssertTrue('nested :ol item uses indent 4',
    HasLm(D.CellAt(0).EncodedText, 4));
  AssertTrue('nested :ol number margin is indent + 3',
    HasLm(D.CellAt(0).EncodedText, 7));
end;

procedure TTestListIndent.TestSlNestedInUlIndent;
var
  D: TDocument;
begin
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
  AssertTrue('nested :sl item uses indent 4',
    HasLm(D.CellAt(0).EncodedText, 4));
end;

procedure TTestListIndent.TestSlNestedInSlIndent;
var
  D: TDocument;
begin
  // :sl in :sl :li: nested indent is 4 (parent indent 1).
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':sl.' + #10 +
    ':li. outer' + #10 +
    ':sl.' + #10 +
    ':li. inner' + #10 +
    ':esl.' + #10 +
    ':esl.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertTrue('nested :sl item uses indent 4',
    HasLm(D.CellAt(0).EncodedText, 4));
end;

procedure TTestListIndent.TestTripleSlIndent;
var
  D: TDocument;
begin
  // :sl children use indent + 4 when the parent indent is not 1:
  // 1 -> 4 -> 8.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':sl.' + #10 +
    ':li. one' + #10 +
    ':sl.' + #10 +
    ':li. two' + #10 +
    ':sl.' + #10 +
    ':li. three' + #10 +
    ':esl.' + #10 +
    ':esl.' + #10 +
    ':esl.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertTrue('third-level :sl uses indent 8',
    HasLm(D.CellAt(0).EncodedText, 8));
end;

procedure TTestListIndent.TestDlNestedInUlIndent;
var
  D: TDocument;
begin
  // :dl nested in :ul :li: Dt uses indent 4, Dd uses 4 + tsize.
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
  AssertTrue('nested :dl term uses indent 4',
    HasLm(D.CellAt(0).EncodedText, 4));
  AssertTrue('nested :dl definition uses indent + tsize',
    HasLm(D.CellAt(0).EncodedText, 14));
end;

procedure TTestListIndent.TestParmlNestedInUlIndent;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ul.' + #10 +
    ':li. outer' + #10 +
    ':parml.' + #10 +
    ':pt. item' + #10 +
    ':eparml.' + #10 +
    ':eul.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertTrue('nested :parml term uses indent 4',
    HasLm(D.CellAt(0).EncodedText, 4));
end;

procedure TTestListIndent.TestLpDirectChildOfUl;
var
  D: TDocument;
begin
  // :lp directly in :ul uses indent + 2 (Ul::parse).
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ul.' + #10 +
    ':lp. lead' + #10 +
    ':eul.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertTrue(':lp in :ul uses indent 3',
    HasLm(D.CellAt(0).EncodedText, 3));
end;

procedure TTestListIndent.TestLpDirectChildOfOl;
var
  D: TDocument;
begin
  // :lp directly in :ol uses indent + 3 (Ol::parse).
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ol.' + #10 +
    ':lp. lead' + #10 +
    ':eol.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertTrue(':lp in :ol uses indent 4',
    HasLm(D.CellAt(0).EncodedText, 4));
end;

procedure TTestListIndent.TestLpDirectChildOfSl;
var
  D: TDocument;
begin
  // :lp directly in :sl keeps the sl indent (Sl::parse).
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':sl.' + #10 +
    ':lp. lead' + #10 +
    ':esl.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertTrue(':lp in :sl uses indent 1',
    HasLm(D.CellAt(0).EncodedText, 1));
end;

procedure TTestListIndent.TestUlDirectChildOfUl;
var
  D: TDocument;
begin
  // A :ul directly inside :ul (no :li) is legal in Ul::parse.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ul.' + #10 +
    ':ul.' + #10 +
    ':li. inner' + #10 +
    ':eul.' + #10 +
    ':eul.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertTrue('direct-child :ul item uses indent 4',
    HasLm(D.CellAt(0).EncodedText, 4));
end;

procedure TTestListIndent.TestDlIndentNestedInUl;
var
  D: TDocument;
begin
  // :dl as a direct child of :ul (not inside :li) also nests.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ul.' + #10 +
    ':dl.' + #10 +
    ':dt. term' + #10 +
    ':dd. definition' + #10 +
    ':edl.' + #10 +
    ':eul.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertTrue('direct-child :dl term uses indent 4',
    HasLm(D.CellAt(0).EncodedText, 4));
  AssertTrue('direct-child :dl definition uses indent + tsize',
    HasLm(D.CellAt(0).EncodedText, 14));
end;

end.

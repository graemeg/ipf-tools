unit TestFig;

interface

uses
  SysUtils, blaise.testing, document, elements, cell, outbuffer;

type
  TTestFig = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    function CellByte(const ACell: TCell; AIndex: Int): Int;
    function HasChildOf(const AParent: TElement; AKind: Int): Boolean;
    function HasWord(const AParent: TElement; const AText: string): Boolean;
  published
    procedure TestFigAttributeErrors;
    procedure TestFigcapAttributeErrors;
    procedure TestEFigAttributeErrors;
    procedure TestEFigFlagErrors;
    procedure TestFigBlockTagIsCleanedUp;
    procedure TestFigNestedFigIsCleanedUp;
    procedure TestFigInlineTagStillParsed;
    procedure TestFigcapInlineTagIsCleanedUp;
    procedure TestFigcapBlockTagIsCleanedUp;
    procedure TestFigcapBreakCommand;
    procedure TestFigcapBadCommandErrors;
    procedure TestFigNewlineEmitsLineBreak;
    procedure TestFigLeadingIndentEmitsSpace;
    procedure TestFigOddIndentEmitsToggleSpace;
    procedure TestFigInternalDoubleSpaceEmitsToggleSpace;
    procedure TestFigcapNewlineEmitsLineBreak;
    procedure TestFigcapDoubleSpaceEmitsToggleSpace;
  end;

implementation

function TTestFig.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

function TTestFig.CellByte(const ACell: TCell; AIndex: Int): Int;
begin
  Result := OrdAt(ACell.EncodedText, AIndex);
end;

// AKind: 1 = TEndFig, 2 = THpn, 3 = TEHpn, 4 = TBrCmd, 5 = TFig.
function TTestFig.HasChildOf(const AParent: TElement; AKind: Int): Boolean;
var
  I: Int;
  Child: TElement;
begin
  Result := False;
  for I := 0 to AParent.ChildCount() - 1 do
  begin
    Child := AParent.ChildAt(I);
    if (AKind = 1) and (Child is TEndFig) then
      Result := True
    else if (AKind = 2) and (Child is THpn) then
      Result := True
    else if (AKind = 3) and (Child is TEHpn) then
      Result := True
    else if (AKind = 4) and (Child is TBrCmd) then
      Result := True
    else if (AKind = 5) and (Child is TFig) then
      Result := True;
  end;
end;

function TTestFig.HasWord(const AParent: TElement; const AText: string): Boolean;
var
  I: Int;
begin
  Result := False;
  for I := 0 to AParent.ChildCount() - 1 do
    if (AParent.ChildAt(I) is TTextWord) and
       ((AParent.ChildAt(I) as TTextWord).Text = AText) then
      Result := True;
end;

procedure TTestFig.TestFigAttributeErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':fig foo=bar.' + #10 +
    'Text' + #10 +
    ':efig.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestFig.TestFigcapAttributeErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':fig.' + #10 +
    ':figcap foo=bar. Caption' + #10 +
    ':efig.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestFig.TestEFigAttributeErrors;
var
  D: TDocument;
begin
  // EFig has no parse() in the C++, so Tag::parseAttributes
  // reports attributes on :efig instead of skipping them.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':fig.' + #10 +
    'Text' + #10 +
    ':efig foo=bar.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestFig.TestEFigFlagErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':fig.' + #10 +
    'Text' + #10 +
    ':efig someflag.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestFig.TestFigBlockTagIsCleanedUp;
var
  D: TDocument;
  Fig: TElement;
begin
  // Fig::parse calls parseCleanup for a block tag: one error,
  // only the :p tag itself is skipped, its text stays inside
  // the figure and :efig still closes it.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':fig.' + #10 +
    ':p. Hello' + #10 +
    ':efig.' + #10 +
    ':p. After' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(1, D.ErrorCount());
  AssertEquals(2, D.PageAt(0).Head.ChildCount());
  Fig := D.PageAt(0).Head.ChildAt(0);
  AssertTrue(Fig is TFig);
  AssertTrue(D.PageAt(0).Head.ChildAt(1) is TP);
  AssertTrue(HasWord(Fig, 'Hello'));
  AssertTrue(HasChildOf(Fig, 1));
end;

procedure TTestFig.TestFigNestedFigIsCleanedUp;
var
  D: TDocument;
  Fig: TElement;
begin
  // A nested :fig is also a parseCleanup case in the C++: it
  // errors, only the inner opening tag is skipped, and the
  // following :efig closes the outer figure.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':fig.' + #10 +
    ':fig.' + #10 +
    'Inner' + #10 +
    ':efig.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(1, D.ErrorCount());
  AssertEquals(1, D.PageAt(0).Head.ChildCount());
  Fig := D.PageAt(0).Head.ChildAt(0);
  AssertTrue(Fig is TFig);
  AssertTrue(HasWord(Fig, 'Inner'));
  AssertTrue(HasChildOf(Fig, 1));
  AssertTrue(not HasChildOf(Fig, 5));
end;

procedure TTestFig.TestFigInlineTagStillParsed;
var
  D: TDocument;
  Fig: TElement;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':fig.' + #10 +
    ':hp1. Bold :ehp1. plain' + #10 +
    ':efig.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Fig := D.PageAt(0).Head.ChildAt(0);
  AssertTrue(Fig is TFig);
  AssertTrue(HasChildOf(Fig, 2));
  AssertTrue(HasChildOf(Fig, 3));
end;

procedure TTestFig.TestFigcapInlineTagIsCleanedUp;
var
  D: TDocument;
  Fig: TElement;
  Cap: TElement;
begin
  // Figcap::parse accepts only words, entities, punctuation,
  // whitespace and commands: an inline tag is a parseCleanup
  // error, only the tag itself is skipped, and the surrounding
  // words stay in the caption.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':fig.' + #10 +
    ':figcap. Cap :hp1. Bold :ehp1. Tail' + #10 +
    ':efig.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(2, D.ErrorCount());
  Fig := D.PageAt(0).Head.ChildAt(0);
  AssertTrue(Fig is TFig);
  Cap := Fig.ChildAt(0);
  AssertTrue(Cap is TFigcap);
  AssertTrue(HasWord(Cap, 'Cap'));
  AssertTrue(HasWord(Cap, 'Bold'));
  AssertTrue(HasWord(Cap, 'Tail'));
  AssertTrue(not HasChildOf(Cap, 2));
  AssertTrue(not HasChildOf(Cap, 3));
end;

procedure TTestFig.TestFigcapBlockTagIsCleanedUp;
var
  D: TDocument;
  Fig: TElement;
  Cap: TElement;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':fig.' + #10 +
    ':figcap. Cap :p. Para' + #10 +
    ':efig.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(1, D.ErrorCount());
  Fig := D.PageAt(0).Head.ChildAt(0);
  Cap := Fig.ChildAt(0);
  AssertTrue(Cap is TFigcap);
  AssertTrue(HasWord(Cap, 'Para'));
end;

procedure TTestFig.TestFigcapBreakCommand;
var
  D: TDocument;
  Fig: TElement;
  Cap: TElement;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':fig.' + #10 +
    ':figcap. Cap' + #10 +
    '.br' + #10 +
    ':efig.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Fig := D.PageAt(0).Head.ChildAt(0);
  Cap := Fig.ChildAt(0);
  AssertTrue(Cap is TFigcap);
  AssertTrue(HasChildOf(Cap, 4));
end;

procedure TTestFig.TestFigcapBadCommandErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':fig.' + #10 +
    ':figcap. Cap' + #10 +
    '.zz' + #10 +
    ':efig.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestFig.TestFigNewlineEmitsLineBreak;
var
  D: TDocument;
  C: TCell;
begin
  // :fig is LITERAL whitespace: the newline after the word is
  // a WhiteSpace node whose buildText emits LINE_BREAK.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':fig.' + #10 +
    'Diagram' + #10 +
    ':efig.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // Header: TOGGLE, ESC 03 1A 01, TOGGLE, then the 2-byte
  // word, then LINE_BREAK, then ESC 02 1B.
  AssertEquals($FC, CellByte(C, 0));
  AssertEquals($FF, CellByte(C, 1));
  AssertEquals(3, CellByte(C, 2));
  AssertEquals($1A, CellByte(C, 3));
  AssertEquals(1, CellByte(C, 4));
  AssertEquals($FC, CellByte(C, 5));
  AssertEquals($FD, CellByte(C, 8));
  AssertEquals($FF, CellByte(C, 9));
  AssertEquals(2, CellByte(C, 10));
  AssertEquals($1B, CellByte(C, 11));
end;

procedure TTestFig.TestFigLeadingIndentEmitsSpace;
var
  D: TDocument;
  C: TCell;
begin
  // Two leading spaces at column 1: one SPACE byte, then the
  // word, then the newline LINE_BREAK (WhiteSpace::buildText).
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':fig.' + #10 +
    '  Diagram' + #10 +
    ':efig.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals($FE, CellByte(C, 6));
  AssertEquals($FD, CellByte(C, 9));
  AssertEquals($FF, CellByte(C, 10));
  AssertEquals(2, CellByte(C, 11));
  AssertEquals($1B, CellByte(C, 12));
end;

procedure TTestFig.TestFigOddIndentEmitsToggleSpace;
var
  D: TDocument;
  C: TCell;
begin
  // Three leading spaces at column 1: SPACE, TOGGLE, SPACE,
  // TOGGLE (the odd remainder is toggle-wrapped).
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':fig.' + #10 +
    '   Diagram' + #10 +
    ':efig.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals($FE, CellByte(C, 6));
  AssertEquals($FC, CellByte(C, 7));
  AssertEquals($FE, CellByte(C, 8));
  AssertEquals($FC, CellByte(C, 9));
  AssertEquals($FD, CellByte(C, 12));
end;

procedure TTestFig.TestFigInternalDoubleSpaceEmitsToggleSpace;
var
  D: TDocument;
  C: TCell;
begin
  // Two spaces not at column 1: TOGGLE, SPACE, TOGGLE between
  // the two words (WhiteSpace::buildText, _col <> 1, even).
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':fig.' + #10 +
    'A  B' + #10 +
    ':efig.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals($FC, CellByte(C, 8));
  AssertEquals($FE, CellByte(C, 9));
  AssertEquals($FC, CellByte(C, 10));
  AssertEquals($FD, CellByte(C, 13));
end;

procedure TTestFig.TestFigcapNewlineEmitsLineBreak;
var
  D: TDocument;
  C: TCell;
begin
  // :figcap is LITERAL too: a newline inside the caption
  // emits LINE_BREAK.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':fig.' + #10 +
    ':figcap. First' + #10 +
    'Second' + #10 +
    ':efig.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals($FD, CellByte(C, 8));
end;

procedure TTestFig.TestFigcapDoubleSpaceEmitsToggleSpace;
var
  D: TDocument;
  C: TCell;
begin
  // Two spaces between caption words (not at column 1):
  // TOGGLE, SPACE, TOGGLE.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':fig.' + #10 +
    ':figcap. Caption  here' + #10 +
    ':efig.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals($FC, CellByte(C, 8));
  AssertEquals($FE, CellByte(C, 9));
  AssertEquals($FC, CellByte(C, 10));
  AssertEquals($FD, CellByte(C, 13));
end;

end.

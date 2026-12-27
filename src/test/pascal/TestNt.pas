unit TestNt;

interface

uses
  SysUtils, blaise.testing, document, elements, cell;

type
  TTestNt = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    function CellByte(const ACell: TCell; AIndex: Int): Int;
    function HasError(const D: TDocument; const APrefix: string): Boolean;
  published
    procedure TestNtParsesHeaderAndBody;
    procedure TestNtHeaderUsesTextAttribute;
    procedure TestNtEndsAtNextHeading;
    procedure TestNtEncodesNtLmAndEndNt;
    procedure TestNtUnknownAttributeErrors;
    procedure TestNtUnknownFlagErrors;
    procedure TestEndNtAttributesError;
    procedure TestNtUnhandledTagErrors;
  end;

implementation

function TTestNt.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

function TTestNt.CellByte(const ACell: TCell; AIndex: Int): Int;
begin
  Result := OrdAt(ACell.EncodedText, AIndex);
end;

function TTestNt.HasError(const D: TDocument; const APrefix: string): Boolean;
var
  I: Int;
begin
  Result := False;
  for I := 0 to D.ErrorCount() - 1 do
    if Pos(APrefix, D.ErrorAt(I)) >= 0 then
      Result := True;
end;

procedure TTestNt.TestNtParsesHeaderAndBody;
var
  D: TDocument;
  Nt: TNt;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':nt. Body text here.' + #10 +
    ':ent.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Nt := D.PageAt(0).Head.ChildAt(0) as TNt;
  AssertTrue(Nt is TNt);
  // Header paragraph, two-space run, NtLm, then the body word.
  AssertTrue(Nt.ChildAt(0) is TP);
  AssertEquals(3, Nt.ChildAt(0).ChildCount());
  AssertTrue(Nt.ChildAt(0).ChildAt(0) is THpn);
  AssertTrue(Nt.ChildAt(1) is TNtSpace);
  AssertTrue(Nt.ChildAt(2) is TNtLm);
end;

procedure TTestNt.TestNtHeaderUsesTextAttribute;
var
  D: TDocument;
  Nt: TNt;
  Header: TTextWord;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':nt text=Cautionary.' + #10 +
    ':ent.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Nt := D.PageAt(0).Head.ChildAt(0) as TNt;
  Header := Nt.ChildAt(0).ChildAt(1) as TTextWord;
  AssertEquals('Cautionary', Header.Text);
end;

procedure TTestNt.TestNtEndsAtNextHeading;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. First' + #10 +
    ':nt. Body' + #10 +
    ':h1 res=2. Second' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(2, D.PageCount());
end;

procedure TTestNt.TestNtEncodesNtLmAndEndNt;
var
  D: TDocument;
  C: TCell;
  N: Int;
  I: Int;
  FoundLm: Boolean;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':nt. Body.' + #10 +
    ':ent.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  N := C.TextCount();
  // ENt::buildText: ESC 03 02 00 END_PARAGRAPH at the end.
  AssertEquals($FF, CellByte(C, N - 5));
  AssertEquals(3, CellByte(C, N - 4));
  AssertEquals(2, CellByte(C, N - 3));
  AssertEquals(0, CellByte(C, N - 2));
  AssertEquals($FA, CellByte(C, N - 1));
  // NtLm::buildText: ESC 02 1C somewhere in the cell.
  FoundLm := False;
  for I := 0 to N - 3 do
    if (CellByte(C, I) = $FF) and (CellByte(C, I + 1) = 2) and
       (CellByte(C, I + 2) = $1C) then
      FoundLm := True;
  AssertTrue(FoundLm);
end;

procedure TTestNt.TestNtUnknownAttributeErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':nt foo=bar. Body' + #10 +
    ':ent.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 103: '));
end;

procedure TTestNt.TestNtUnknownFlagErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':nt bogus. Body' + #10 +
    ':ent.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 103: '));
end;

procedure TTestNt.TestEndNtAttributesError;
var
  D: TDocument;
begin
  // ENt has no parse() in the C++: base parseAttributes reports
  // attributes/flags instead of silently skipping them.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':nt. Body' + #10 +
    ':ent foo=bar.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 104: '));
end;

procedure TTestNt.TestNtUnhandledTagErrors;
var
  D: TDocument;
begin
  // A block tag :nt does not parse (parseCleanup in the C++).
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':nt. Body' + #10 +
    ':i1. Entry' + #10 +
    ':ent.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 105: '));
end;

end.

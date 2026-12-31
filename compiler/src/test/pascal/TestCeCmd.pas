unit TestCeCmd;

interface

uses
  SysUtils, blaise.testing, document, elements, cell;

type
  TTestCeCmd = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    function CellByte(const ACell: TCell; AIndex: Int): Int;
  published
    procedure TestCeCmdParsesLine;
    procedure TestCeCmdEncodesCenter;
    procedure TestBrCmdEncodesLineBreak;
  end;

implementation

function TTestCeCmd.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

function TTestCeCmd.CellByte(const ACell: TCell; AIndex: Int): Int;
begin
  Result := OrdAt(ACell.EncodedText, AIndex);
end;

procedure TTestCeCmd.TestCeCmdParsesLine;
var
  D: TDocument;
  Ce: TCeCmd;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    '.ce Centered words' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Ce := D.PageAt(0).Head.ChildAt(0) as TCeCmd;
  AssertTrue(Ce is TCeCmd);
  AssertTrue(Ce.ChildAt(0) is TTextWord);
  AssertEquals('Centered', (Ce.ChildAt(0) as TTextWord).Text);
  AssertTrue(Ce.ChildAt(1) is TTextWord);
  AssertEquals('words', (Ce.ChildAt(1) as TTextWord).Text);
  AssertTrue(Ce.ChildAt(2) is TBrCmd);
end;

procedure TTestCeCmd.TestCeCmdEncodesCenter;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    '.ce Title' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // CeCmd::buildText: Cell::CENTER ($FB) leads the element.
  AssertEquals($FB, CellByte(C, 0));
  // Then the word, then the trailing BrCmd LINE_BREAK ($FD).
  AssertEquals($FD, CellByte(C, C.TextCount() - 1));
end;

procedure TTestCeCmd.TestBrCmdEncodesLineBreak;
var
  D: TDocument;
  C: TCell;
  N: Int;
  I: Int;
  Found: Boolean;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. First' + #10 +
    '.br' + #10 +
    ':p. Second' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  N := C.TextCount();
  Found := False;
  for I := 0 to N - 1 do
    if CellByte(C, I) = $FD then
      Found := True;
  AssertTrue(Found);
end;

end.

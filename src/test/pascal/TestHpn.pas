unit TestHpn;

interface

uses
  SysUtils, blaise.testing, document, elements, cell;

type
  TTestHpn = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    // First index of the byte sequence APattern in ACell, or -1.
    function FindSeq(const ACell: TCell; const APattern: string): Int;
  published
    procedure TestNestedOpenKillsPreviousLevel;
    procedure TestNestedCloseReopensEnclosingLevel;
    procedure TestNestedLevelRecordsError;
    procedure TestColorLevelEscapes;
    procedure TestMismatchedEndLevelRecordsError;
  end;

implementation

function TTestHpn.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

function TTestHpn.FindSeq(const ACell: TCell; const APattern: string): Int;
var
  I: Int;
  J: Int;
  Match: Boolean;
begin
  for I := 0 to ACell.TextCount() - Length(APattern) do
  begin
    Match := True;
    for J := 0 to Length(APattern) - 1 do
      if OrdAt(ACell.EncodedText, I + J) <> OrdAt(APattern, J) then
        Match := False;
    if Match then
      Exit(I);
  end;
  Result := -1;
end;

procedure TTestHpn.TestNestedOpenKillsPreviousLevel;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. a :hp1. x :hp2. y :ehp2. z :ehp1. end' + #10 +
    ':euserdoc.' + #10);
  C := D.CellAt(0);
  // :hp2 kills the :hp1 level (ESC 03 04 00) before opening (04 02).
  AssertTrue(FindSeq(C, Chr($FF) + Chr(3) + Chr(4) + Chr(0) +
    Chr($FF) + Chr(3) + Chr(4) + Chr(2)) >= 0);
end;

procedure TTestHpn.TestNestedCloseReopensEnclosingLevel;
var
  D: TDocument;
  C: TCell;
  KillPos: Int;
  ReopenPos: Int;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. a :hp1. x :hp2. y :ehp2. z :ehp1. end' + #10 +
    ':euserdoc.' + #10);
  C := D.CellAt(0);
  // :ehp2 resets (ESC 03 04 00) then re-opens :hp1 (ESC 03 04 01).
  KillPos := FindSeq(C, Chr($FF) + Chr(3) + Chr(4) + Chr(0) +
    Chr($FF) + Chr(3) + Chr(4) + Chr(1));
  AssertTrue(KillPos >= 0);
  ReopenPos := FindSeq(C, Chr($FF) + Chr(3) + Chr(4) + Chr(2));
  AssertTrue(ReopenPos >= 0);
  AssertTrue(KillPos > ReopenPos);
end;

procedure TTestHpn.TestNestedLevelRecordsError;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. a :hp1. x :hp2. y :ehp2. z :ehp1. end' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() > 0);
end;

procedure TTestHpn.TestColorLevelEscapes;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. a :hp4. red :ehp4. b :hp9. blue :ehp9. end' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // Level 4 uses the special-color opcode 0x0D with value 1.
  AssertTrue(FindSeq(C, Chr($FF) + Chr(3) + Chr($0D) + Chr(1)) >= 0);
  // Level 9 uses 0x0D with value 9 - 6 = 3.
  AssertTrue(FindSeq(C, Chr($FF) + Chr(3) + Chr($0D) + Chr(3)) >= 0);
  // Closing a color level resets with 0x0D 00.
  AssertTrue(FindSeq(C, Chr($FF) + Chr(3) + Chr($0D) + Chr(0)) >= 0);
end;

procedure TTestHpn.TestMismatchedEndLevelRecordsError;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. a :hp1. x :ehp2. end' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() > 0);
end;

end.

unit TestHn;

interface

uses
  SysUtils, blaise.testing, document, elements, cell, outbuffer;

type
  TTestHn = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    function HasError(const D: TDocument; const APrefix: string): Boolean;
    function Head(const ADoc: TDocument): THn;
    // First index of the byte sequence APattern in ACell, or -1.
    function FindSeq(const ACell: TCell; const APattern: string): Int;
  published
    procedure TestNumericGeometryParses;
    procedure TestDynamicGeometryParses;
    procedure TestDynamicWithAbsoluteSizeErrors;
    procedure TestWrongAxisWordErrors;
    procedure TestBadUnitErrors;
    procedure TestUnitValueTrailingJunkAccepted;
    procedure TestUnitValueSignWraps;
    procedure TestUnitValueDigitlessUnit;
    procedure TestBadUnitCodedError;
    procedure TestStyleAttributesAccumulate;
    procedure TestBadStyleValueErrors;
    procedure TestViewportFlagsSetEtcFlags;
    procedure TestHideSetsHiddenOnly;
    procedure TestExtendedTocWritten;
    procedure TestGroupParses;
    procedure TestTocAttributeSetsHeaderCutOff;
    procedure TestBadTocValueErrors;
    procedure TestCtrlAreaPageSetsSetCtrl;
    procedure TestCtrlRefIdResolvesGroup;
    procedure TestUnknownCtrlRefIdErrors;
    procedure TestTutorialEncodesHideBegin;
  end;

implementation

function TTestHn.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

function TTestHn.HasError(const D: TDocument;
  const APrefix: string): Boolean;
var
  I: Int;
begin
  Result := False;
  for I := 0 to D.ErrorCount() - 1 do
    if Pos(APrefix, D.ErrorAt(I)) >= 0 then
      Result := True;
end;

function TTestHn.Head(const ADoc: TDocument): THn;
begin
  Result := ADoc.PageAt(0).Head as THn;
end;

function TTestHn.FindSeq(const ACell: TCell; const APattern: string): Int;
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

procedure TTestHn.TestNumericGeometryParses;
var
  D: TDocument;
  Hn: THn;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 x=10c y=20% width=80% height=30x. Heading' + #10 +
    ':p. Body.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Hn := Head(D);
  AssertEquals(0, Hn.XPosType());
  AssertEquals(10, Int(Hn.XPos()));
  AssertEquals(1, Hn.YPosType());
  AssertEquals(20, Int(Hn.YPos()));
  AssertEquals(1, Hn.WidthType());
  AssertEquals(80, Int(Hn.Width()));
  AssertEquals(2, Hn.HeightType());
  AssertEquals(30, Int(Hn.Height()));
  AssertTrue(Hn.Extended());
end;

procedure TTestHn.TestDynamicGeometryParses;
var
  D: TDocument;
  Hn: THn;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 x=left y=bottom width=50% height=25%. Heading' + #10 +
    ':p. Body.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Hn := Head(D);
  AssertEquals(4, Hn.XPosType());
  AssertEquals(1, Int(Hn.XPos()));
  AssertEquals(4, Hn.YPosType());
  AssertEquals(8, Int(Hn.YPos()));
end;

procedure TTestHn.TestDynamicWithAbsoluteSizeErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 x=center width=40x. Heading' + #10 +
    ':p. Body.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 width=40x x=center. Heading' + #10 +
    ':p. Body.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestHn.TestWrongAxisWordErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 x=top. Heading' + #10 +
    ':p. Body.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 y=left. Heading' + #10 +
    ':p. Body.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 width=center. Heading' + #10 +
    ':p. Body.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestHn.TestBadUnitErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 x=10z. Heading' + #10 +
    ':p. Body.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 x=10. Heading' + #10 +
    ':p. Body.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestHn.TestUnitValueTrailingJunkAccepted;
var
  D: TDocument;
  Hn: THn;
begin
  // wcstoul + *end: junk after the unit character is ignored.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 x=10cfoo width=20%junk. Heading' + #10 +
    ':p. Body.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Hn := Head(D);
  AssertEquals(10, Int(Hn.XPos()));
  AssertEquals(0, Hn.XPosType());
  AssertEquals(20, Int(Hn.Width()));
  AssertEquals(1, Hn.WidthType());
end;

procedure TTestHn.TestUnitValueSignWraps;
var
  D: TDocument;
  Hn: THn;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 x=-5%. Heading' + #10 +
    ':p. Body.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Hn := Head(D);
  AssertEquals(65531, Int(Hn.XPos()));
  AssertEquals(1, Hn.XPosType());
end;

procedure TTestHn.TestUnitValueDigitlessUnit;
var
  D: TDocument;
  Hn: THn;
begin
  // No digits: wcstoul leaves endptr at the first character, so
  // 'c' is a valid unit with value 0.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 x=c. Heading' + #10 +
    ':p. Body.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Hn := Head(D);
  AssertEquals(0, Int(Hn.XPos()));
  AssertEquals(0, Hn.XPosType());
end;

procedure TTestHn.TestBadUnitCodedError;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 x=10q. Heading' + #10 +
    ':p. Body.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 201: '));
end;

procedure TTestHn.TestStyleAttributesAccumulate;
var
  D: TDocument;
  Hn: THn;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 titlebar=both scroll=both rules=sizeborder. Heading' + #10 +
    ':p. Body.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Hn := Head(D);
  // TITLEBAR|SYSMENU|MINMAX|HSCROLL|VSCROLL|SIZEBORDER.
  AssertEquals($0700 + $0030 + $0008, Int(Hn.Style()));
  AssertTrue(Hn.Extended());
end;

procedure TTestHn.TestBadStyleValueErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 titlebar=foo. Heading' + #10 +
    ':p. Body.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 scroll=diagonal. Heading' + #10 +
    ':p. Body.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 rules=grid. Heading' + #10 +
    ':p. Body.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestHn.TestViewportFlagsSetEtcFlags;
var
  D: TDocument;
  Hn: THn;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 viewport clear nosearch noprint. Heading' + #10 +
    ':p. Body.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Hn := Head(D);
  // setView(1<<2) | noSearch(1<<4) | noPrint(1<<5) | clear(1<<8).
  AssertEquals($0134, Int(Hn.EtcFlags()));
  AssertTrue(Hn.Extended());
  AssertTrue(D.PageAt(0).Extended());
end;

procedure TTestHn.TestHideSetsHiddenOnly;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 hide. Heading' + #10 +
    ':p. Body.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(0, Int(Head(D).EtcFlags()));
  AssertTrue(Head(D).Hidden());
  AssertTrue(not Head(D).Extended());
  // TOC flags: nestLevel 1 | hidden (1<<6).
  AssertEquals($41, Ord(D.PageAt(0).TocFlags()));
end;

procedure TTestHn.TestExtendedTocWritten;
var
  D: TDocument;
  Buf: TOutBuffer;
  Data: string;
  Off: Int;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 viewport. Heading' + #10 +
    ':p. Body.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Buf := TOutBuffer.Create();
  D.Write(Buf);
  Data := Buf.ToString();
  Off := Int(D.Header().TocOffset);
  // hdrsize = 3 + 2*1 cell + 7 title + 2 etoc = 14.
  AssertEquals(14, OrdAt(Data, Off));
  AssertEquals($21, OrdAt(Data, Off + 1));
  AssertEquals(1, OrdAt(Data, Off + 2));
  // Extended TOC word: setView only, little-endian.
  AssertEquals($04, OrdAt(Data, Off + 3));
  AssertEquals(0, OrdAt(Data, Off + 4));
  AssertEquals(0, OrdAt(Data, Off + 5));
  AssertEquals(0, OrdAt(Data, Off + 6));
  AssertEquals(Ord('H'), OrdAt(Data, Off + 7));
end;

procedure TTestHn.TestGroupParses;
var
  D: TDocument;
  Hn: THn;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 group=7. Heading' + #10 +
    ':p. Body.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Hn := Head(D);
  AssertEquals(7, Int(Hn.Group()));
  AssertTrue(Hn.Extended());
end;

procedure TTestHn.TestTocAttributeSetsHeaderCutOff;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 toc=2. Heading' + #10 +
    ':p. Body.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(2, D.HeaderCutOff());
end;

procedure TTestHn.TestBadTocValueErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 toc=9. Heading' + #10 +
    ':p. Body.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestHn.TestCtrlAreaPageSetsSetCtrl;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 ctrlarea=page. Heading' + #10 +
    ':p. Body.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertTrue(D.PageAt(0).Extended());
  AssertEquals($40, Int(D.PageAt(0).EtcFlags()));
  AssertEquals(0, Int(D.PageAt(0).CtrlRefId()));
end;

procedure TTestHn.TestCtrlRefIdResolvesGroup;
var
  D: TDocument;
  Buf: TOutBuffer;
  Data: string;
  Off: Int;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':ctrldef.' + #10 +
    ':pbutton id=HELP res=100 text=Help.' + #10 +
    ':ctrl ctrlid=MAIN controls="ESC HELP".' + #10 +
    ':ectrldef.' + #10 +
    ':h1 res=1 ctrlarea=page ctrlrefid=MAIN. Heading' + #10 +
    ':p. Body.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(1, Int(D.PageAt(0).CtrlRefId()));
  Buf := TOutBuffer.Create();
  D.Write(Buf);
  Data := Buf.ToString();
  Off := Int(D.Header().TocOffset);
  // hdrsize = 3 + 2*1 cell + 7 title + 2 etoc + 2 control = 16.
  AssertEquals(16, OrdAt(Data, Off));
  AssertEquals($21, OrdAt(Data, Off + 1));
  AssertEquals(1, OrdAt(Data, Off + 2));
  AssertEquals($40, OrdAt(Data, Off + 3));
  AssertEquals(0, OrdAt(Data, Off + 4));
  AssertEquals(1, OrdAt(Data, Off + 5));
  AssertEquals(0, OrdAt(Data, Off + 6));
  AssertEquals(0, OrdAt(Data, Off + 7));
  AssertEquals(0, OrdAt(Data, Off + 8));
  AssertEquals(Ord('H'), OrdAt(Data, Off + 9));
end;

procedure TTestHn.TestUnknownCtrlRefIdErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 ctrlarea=page ctrlrefid=NOPE. Heading' + #10 +
    ':p. Body.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestHn.TestTutorialEncodesHideBegin;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 tutorial="Read me". Heading' + #10 +
    ':p. Body.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals($80, Int(Head(D).EtcFlags()));
  C := D.CellAt(0);
  // ESC, patched size (3 + 7 - 1), 0x15 begin-hide, text.
  AssertTrue(FindSeq(C, Chr($FF) + Chr(9) + Chr($15) + 'Read me') >= 0);
end;

end.

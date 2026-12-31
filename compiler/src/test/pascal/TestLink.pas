unit TestLink;

interface

uses
  SysUtils, blaise.testing, document, elements, cell, outbuffer;

type
  TTestLink = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    function ParseBuiltUnicode(const ASource: string): TDocument;
    function RepeatChar(const ACh: string; ACount: Int): string;
    function HasError(const D: TDocument; const APrefix: string): Boolean;
    // First index of the byte sequence APattern in ACell, or -1.
    function FindSeq(const ACell: TCell; const APattern: string): Int;
  published
    procedure TestViewportLinkEncodesFlagBytes;
    procedure TestGeometryStyleGroupEncodesComponents;
    procedure TestHotspotLinkEncodesPartialBitmap;
    procedure TestExternalHotspotEncodesPartial;
    procedure TestLaunchEncodesObjectAndData;
    procedure TestLaunchWithoutDataErrors;
    procedure TestInformEncodesRes;
    procedure TestInformWithoutResErrors;
    procedure TestFootnoteEncodesFootnoteType;
    procedure TestAutoLinkEncodesAutomaticFlag;
    procedure TestDependentSplitFlagsEncode;
    procedure TestBadReftypeErrors;
    procedure TestBadViewportUnitErrors;
    procedure TestViewportUnitTrailingJunkAccepted;
    procedure TestViewportUnitCodedError;
    procedure TestHotspotNonNumericNoError;
    procedure TestMixedUnitsErrors;
    procedure TestWrongAxisViewportErrors;
    procedure TestSplitLinkMarksParentExtended;
    procedure TestSplitWritesChildPagesTable;
    procedure TestNoSplitWritesNoChildPages;
    procedure TestChildPagesWrittenBeforeFts;
    procedure TestRefidInternedInHlp;
    procedure TestRefidNotInternedInInf;
    procedure TestExternalRefidTruncatesAt251;
    procedure TestExternalHypergraphicRefidTruncatesAt242;
    procedure TestExternalRefidTruncationKeepsUtf8Whole;
    procedure TestLaunchTruncatesOnBoundary;
  end;

implementation

function TTestLink.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

function TTestLink.ParseBuiltUnicode(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.SetUnicodeMode(True);
  Result.ParseString(ASource);
  Result.Build();
end;

function TTestLink.RepeatChar(const ACh: string; ACount: Int): string;
var
  I: Int;
begin
  Result := '';
  for I := 1 to ACount do
    Result := Result + ACh;
end;

function TTestLink.HasError(const D: TDocument;
  const APrefix: string): Boolean;
var
  I: Int;
begin
  Result := False;
  for I := 0 to D.ErrorCount() - 1 do
    if Pos(APrefix, D.ErrorAt(I)) >= 0 then
      Result := True;
end;

function TTestLink.FindSeq(const ACell: TCell; const APattern: string): Int;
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

procedure TTestLink.TestViewportLinkEncodesFlagBytes;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=10. Target' + #10 +
    ':p. See :link res=10 viewport. here :elink.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  // ESC, size 6, 0x05 text link, toc word 0, flag1=0x04 (viewport),
  // flag2=0.
  AssertTrue(FindSeq(D.CellAt(0),
    Chr($FF) + Chr(6) + Chr(5) + Chr(0) + Chr(0) + Chr($04) + Chr(0)) >= 0);
end;

procedure TTestLink.TestGeometryStyleGroupEncodesComponents;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=10. Target' + #10 +
    ':p. See :link res=10 vpx=10c vpy=20% vpcx=80% vpcy=30x ' +
    'titlebar=both scroll=both group=7. here :elink.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  // ESC, size 20, 0x05, toc 0, flag1 $0B (origin|size|style),
  // flag2 $04 (group), origin byte $01 (x type 0, y type 1),
  // x 10, y 20, size byte $21 (height type 2, width type 1),
  // width 80, height 30, style $0730, group 7.
  AssertTrue(FindSeq(D.CellAt(0),
    Chr($FF) + Chr(20) + Chr(5) + Chr(0) + Chr(0) + Chr($0B) + Chr($04) +
    Chr($01) + Chr(10) + Chr(0) + Chr(20) + Chr(0) +
    Chr($21) + Chr(80) + Chr(0) + Chr(30) + Chr(0) +
    Chr($30) + Chr($07) + Chr(7) + Chr(0)) >= 0);
end;

procedure TTestLink.TestHotspotLinkEncodesPartialBitmap;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=10. Target' + #10 +
    ':p. See :link res=10 x=1 y=2 cx=3 cy=4. here :elink.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  // ESC, size 12, 0x01 partial bitmap, toc 0, hotspot words
  // x=1 y=2 cx=3 cy=4.
  AssertTrue(FindSeq(D.CellAt(0),
    Chr($FF) + Chr(12) + Chr(1) + Chr(0) + Chr(0) +
    Chr(1) + Chr(0) + Chr(2) + Chr(0) + Chr(3) + Chr(0) +
    Chr(4) + Chr(0)) >= 0);
end;

procedure TTestLink.TestExternalHotspotEncodesPartial;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. See :link database="other.hlp" refid=FOO x=1 y=2 cx=3 cy=4. ' +
    'here :elink.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  // ESC, size 16, 0x0F hypergraphic, 0x17 partial bitmap,
  // db index 0, refid len 3, hotspot words, 'FOO'.
  AssertTrue(FindSeq(D.CellAt(0),
    Chr($FF) + Chr(16) + Chr($0F) + Chr($17) + Chr(0) + Chr(3) +
    Chr(1) + Chr(0) + Chr(2) + Chr(0) + Chr(3) + Chr(0) +
    Chr(4) + Chr(0) + 'FOO') >= 0);
end;

procedure TTestLink.TestExternalRefidTruncatesAt251;
var
  D: TDocument;
begin
  // 260-byte refid, no hotspot: the encoded refid is capped at
  // 255 - 4 (ESC, size, type, db index) = 251 bytes.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. See :link database="other.hlp" refid=' +
    RepeatChar('A', 260) + '. here :elink.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertTrue(FindSeq(D.CellAt(0),
    Chr($FF) + Chr(255) + Chr($1F) + Chr(0) + Chr(251) +
    RepeatChar('A', 251)) >= 0);
end;

procedure TTestLink.TestExternalHypergraphicRefidTruncatesAt242;
var
  D: TDocument;
begin
  // Hypergraphic escapes carry an extra type byte, so the cap
  // is 255 - 5 - 8 (hotspot) = 242 bytes.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. See :link database="other.hlp" refid=' +
    RepeatChar('A', 260) +
    ' x=1 y=2 cx=3 cy=4. here :elink.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertTrue(FindSeq(D.CellAt(0),
    Chr($FF) + Chr(255) + Chr($0F) + Chr($17) + Chr(0) + Chr(242) +
    Chr(1) + Chr(0) + Chr(2) + Chr(0) + Chr(3) + Chr(0) +
    Chr(4) + Chr(0) + RepeatChar('A', 242)) >= 0);
end;

procedure TTestLink.TestExternalRefidTruncationKeepsUtf8Whole;
var
  D: TDocument;
begin
  // 250 'A's + 'é' + 20 'A's: 'é' is one CP850 byte (0x82), so
  // it fits the 251-byte encoded cap exactly once the trailing
  // 'A's are dropped; a UTF-8 byte-count truncation would split
  // the 'é' sequence instead.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. See :link database="other.hlp" refid=' +
    RepeatChar('A', 250) + 'é' + RepeatChar('A', 20) +
    '. here :elink.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertTrue(FindSeq(D.CellAt(0),
    Chr($FF) + Chr(255) + Chr($1F) + Chr(0) + Chr(251) +
    RepeatChar('A', 250) + Chr($82)) >= 0);
end;

procedure TTestLink.TestLaunchEncodesObjectAndData;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. Go :link reftype=launch object=APP data=arg. now :elink.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  // ESC, size 10, 0x10, blank byte, 'APP arg'.
  AssertTrue(FindSeq(D.CellAt(0),
    Chr($FF) + Chr(10) + Chr($10) + Chr(0) + 'APP arg') >= 0);
end;

procedure TTestLink.TestLaunchWithoutDataErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. Go :link reftype=launch object=APP. now :elink.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestLink.TestInformEncodesRes;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. Go :link reftype=inform res=16. now :elink.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  // ESC, size 4, 0x16, res word 16.
  AssertTrue(FindSeq(D.CellAt(0),
    Chr($FF) + Chr(4) + Chr($16) + Chr(16) + Chr(0)) >= 0);
end;

procedure TTestLink.TestInformWithoutResErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. Go :link reftype=inform. now :elink.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestLink.TestFootnoteEncodesFootnoteType;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=10. Target' + #10 +
    ':p. See :link reftype=fn res=10. here :elink.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  // ESC, size 4, 0x07 footnote text link, toc word 0.
  AssertTrue(FindSeq(D.CellAt(0),
    Chr($FF) + Chr(4) + Chr(7) + Chr(0) + Chr(0)) >= 0);
end;

procedure TTestLink.TestAutoLinkEncodesAutomaticFlag;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=10. Target' + #10 +
    ':p. See :link res=10 auto. here :elink.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  // flag1 = 0x40 (automatic), flag2 = 0.
  AssertTrue(FindSeq(D.CellAt(0),
    Chr($FF) + Chr(6) + Chr(5) + Chr(0) + Chr(0) + Chr($40) + Chr(0)) >= 0);
end;

procedure TTestLink.TestDependentSplitFlagsEncode;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=10. Target' + #10 +
    ':p. See :link res=10 dependent split child. here :elink.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  // flag1 = 0x80 (split), flag2 = 0x02 (dependent).
  AssertTrue(FindSeq(D.CellAt(0),
    Chr($FF) + Chr(6) + Chr(5) + Chr(0) + Chr(0) + Chr($80) + Chr($02)) >= 0);
end;

procedure TTestLink.TestBadReftypeErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. Go :link reftype=weird. now :elink.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestLink.TestBadViewportUnitErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. Go :link res=10 vpx=10z. now :elink.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestLink.TestViewportUnitTrailingJunkAccepted;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=10. Target' + #10 +
    ':p. Go :link res=10 vpx=12xjunk. now :elink.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
end;

procedure TTestLink.TestViewportUnitCodedError;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. Go :link res=10 vpx=abc. now :elink.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 201: '));
end;

procedure TTestLink.TestHotspotNonNumericNoError;
var
  D: TDocument;
begin
  // Hotspots use wcstoul(value, 0, 10): no digits is 0, no error.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=10. Target' + #10 +
    ':p. Go :link res=10 x=abc. now :elink.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
end;

procedure TTestLink.TestMixedUnitsErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. Go :link res=10 vpx=center vpcx=40x. now :elink.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. Go :link res=10 vpcx=40x vpx=center. now :elink.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestLink.TestSplitLinkMarksParentExtended;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Root' + #10 +
    ':p. Go :link res=10 split. child :elink.' + #10 +
    ':h1 res=10. Child' + #10 +
    ':p. Child body.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  // The enclosing heading's page gains the extended bit and the
  // isParent etoc flag (1<<11), as in Hn::setIsParent.
  AssertTrue(D.PageAt(0).Extended());
  AssertEquals($0800, Int(D.PageAt(0).EtcFlags()));
  AssertEquals($21, Ord(D.PageAt(0).TocFlags()));
  AssertTrue(not D.PageAt(1).Extended());
end;

procedure TTestLink.TestSplitWritesChildPagesTable;
var
  D: TDocument;
  Buf: TOutBuffer;
  Data: string;
  Off: Int;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Root' + #10 +
    ':p. Go :link res=10 split. child :elink.' + #10 +
    ':h1 res=10. Child' + #10 +
    ':p. Child body.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Buf := TOutBuffer.Create();
  D.Write(Buf);
  Data := Buf.ToString();
  AssertTrue(D.ExtHeader().ChildPagesOffset <> 0);
  AssertEquals(5, Int(D.ExtHeader().ChildPagesSize));
  Off := Int(D.ExtHeader().ChildPagesOffset);
  // bytes: 1 + 2 + 1 child * 2; parent index 0; child index 1.
  AssertEquals(5, OrdAt(Data, Off));
  AssertEquals(0, OrdAt(Data, Off + 1));
  AssertEquals(0, OrdAt(Data, Off + 2));
  AssertEquals(1, OrdAt(Data, Off + 3));
  AssertEquals(0, OrdAt(Data, Off + 4));
end;

procedure TTestLink.TestNoSplitWritesNoChildPages;
var
  D: TDocument;
  Buf: TOutBuffer;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=10. Target' + #10 +
    ':p. See :link res=10. here :elink.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Buf := TOutBuffer.Create();
  D.Write(Buf);
  AssertEquals(0, Int(D.ExtHeader().ChildPagesOffset));
  AssertEquals(0, Int(D.ExtHeader().ChildPagesSize));
end;

procedure TTestLink.TestChildPagesWrittenBeforeFts;
var
  D: TDocument;
  Buf: TOutBuffer;
begin
  // Document::write writes the child-pages table before the FTS
  // table; pin the on-disk order.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Root' + #10 +
    ':p. Go :link res=10 split. child :elink.' + #10 +
    ':h1 res=10. Child' + #10 +
    ':p. Child body.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Buf := TOutBuffer.Create();
  D.Write(Buf);
  AssertTrue(D.ExtHeader().ChildPagesOffset <> 0);
  AssertTrue((D.Header().SearchOffset and $7FFFFFFF) > 0);
  AssertTrue(Int(D.ExtHeader().ChildPagesOffset) <
    Int(D.Header().SearchOffset and $7FFFFFFF));
end;

procedure TTestLink.TestWrongAxisViewportErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. Go :link res=10 vpx=top. now :elink.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. Go :link res=10 vpcx=center. now :elink.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestLink.TestRefidInternedInHlp;
var
  D: TDocument;
begin
  // Link::parseAttributes interns refid= via addTextToGD for HLP,
  // even when no heading carries the id (resolution then errors,
  // but the word is already in the dictionary).
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Target' + #10 +
    ':h1 res=2. Source' + #10 +
    ':p. See :link refid=LINKREF. here :elink.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.Dict().FindWord('LINKREF') <> nil);
end;

procedure TTestLink.TestRefidNotInternedInInf;
var
  D: TDocument;
begin
  D := TDocument.Create();
  D.SetInfMode(True);
  D.ParseString(':userdoc.' + #10 +
    ':h1 res=1. Target' + #10 +
    ':h1 res=2. Source' + #10 +
    ':p. See :link refid=LINKREF. here :elink.' + #10 +
    ':euserdoc.' + #10);
  D.Build();
  AssertTrue(D.Dict().FindWord('LINKREF') = nil);
end;

procedure TTestLink.TestLaunchTruncatesOnBoundary;
var
  D: TDocument;
begin
  // v3: 'APP ' + 247 'A's = 251 bytes; the following '漢' is 3
  // UTF-8 bytes and would cross the 252-byte payload cap, so it
  // (and the trailing 'B's) is dropped whole. A byte cut would
  // leave a dangling $E6 lead byte.
  D := ParseBuiltUnicode(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. Go :link reftype=launch object=APP data=' +
    RepeatChar('A', 247) + '漢' + RepeatChar('B', 10) +
    '. now :elink.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertTrue(FindSeq(D.CellAt(0),
    Chr($FF) + Chr(254) + Chr($10) + Chr(0) + 'APP ' +
    RepeatChar('A', 247)) >= 0);
  AssertTrue(FindSeq(D.CellAt(0),
    Chr($E6) + Chr($BC) + Chr($A2)) < 0);
end;

end.

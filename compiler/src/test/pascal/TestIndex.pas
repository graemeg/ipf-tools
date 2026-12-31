unit TestIndex;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, document, elements,
  cell, outbuffer;

type
  TTestIndex = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    function HeadChild(D: TDocument; AIndex: Int): TElement;
  published
    procedure TestI1ParsesText;
    procedure TestI2AttachesAsSecondary;
    procedure TestIndexWritesPrimaryEntry;
    procedure TestIndexWritesConvertedText;
    procedure TestIcmdWritesSection;
    procedure TestIsynRootAddsSynonymOffset;
    procedure TestI1Text255Ok;
    procedure TestI1Text256Errors;
    procedure TestI2MissingRefidErrors;
    procedure TestI2UnknownRefidErrors;
    procedure TestI1RootsKeepEmptySegments;
    procedure TestI1EmptyRootsIsOneSegment;
    procedure TestIcmdAttributeErrors;
    procedure TestIcmdFlagErrors;
    procedure TestIsynWithoutRootRegisters;
  end;

implementation

function TTestIndex.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

function TTestIndex.HeadChild(D: TDocument; AIndex: Int): TElement;
begin
  Result := D.PageAt(0).Head.ChildAt(AIndex);
end;

procedure TTestIndex.TestI1ParsesText;
var
  D: TDocument;
  I1: TElement;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 id=MAIN. Heading' + #10 +
    ':i1. Apple' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  I1 := HeadChild(D, 0);
  AssertTrue(I1 is TI1);
  AssertEquals('Apple', (I1 as TI1).Text);
  AssertEquals(1, D.IndexCount());
end;

procedure TTestIndex.TestI2AttachesAsSecondary;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':i1 id=MAIN. Apple' + #10 +
    ':i2 refid=MAIN. Fruit' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(2, D.IndexCount());
end;

procedure TTestIndex.TestIndexWritesPrimaryEntry;
var
  D: TDocument;
  OutBuf: TOutBuffer;
  Off: Int;
  Data: string;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=5. Heading' + #10 +
    ':i1. Apple' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  OutBuf := TOutBuffer.Create();
  try
    D.Write(OutBuf);
    AssertEquals(1, D.Header().IndexCount);
    Data := OutBuf.ToString();
    Off := Int(D.Header().IndexOffset);
    // IndexHeader: hdrsize, flags (primary=1), synonymCount, toc word.
    AssertEquals(5, OrdAt(Data, Off));
    AssertEquals(1, OrdAt(Data, Off + 1));
    AssertEquals(0, OrdAt(Data, Off + 2));
    AssertEquals(0, OrdAt(Data, Off + 3));
    AssertEquals(Ord('A'), OrdAt(Data, Off + 5));
    AssertEquals(Ord('e'), OrdAt(Data, Off + 9));
  finally
    OutBuf.Free();
  end;
end;

procedure TTestIndex.TestIndexWritesConvertedText;
var
  D: TDocument;
  OutBuf: TOutBuffer;
  Off: Int;
  Data: string;
begin
  // Default locale converter is ibm850: 'café' -> c a f $82.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=5. Heading' + #10 +
    ':i1. café' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  OutBuf := TOutBuffer.Create();
  try
    D.Write(OutBuf);
    Data := OutBuf.ToString();
    Off := Int(D.Header().IndexOffset);
    // hdrsize 4 (encoded text length, no sort key), flags,
    // synonymCount, toc word, then 'c','a','f',$82.
    AssertEquals(4, OrdAt(Data, Off));
    AssertEquals(Ord('c'), OrdAt(Data, Off + 5));
    AssertEquals($82, OrdAt(Data, Off + 8));
  finally
    OutBuf.Free();
  end;
end;

procedure TTestIndex.TestIcmdWritesSection;
var
  D: TDocument;
  OutBuf: TOutBuffer;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=10. Heading' + #10 +
    ':icmd. DOIT' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(1, D.IcmdCount());
  OutBuf := TOutBuffer.Create();
  try
    D.Write(OutBuf);
    AssertEquals(1, D.Header().IcmdCount);
    // 5-byte entry header + 4 text bytes (Document::writeICmd).
    AssertEquals(9, D.Header().IcmdSize);
  finally
    OutBuf.Free();
  end;
end;

procedure TTestIndex.TestIsynRootAddsSynonymOffset;
var
  D: TDocument;
  OutBuf: TOutBuffer;
  Off: Int;
  SynOff: Int;
  Data: string;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':isyn root=Apple. Apricot Banana' + #10 +
    ':i1 roots=Apple. Apple' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  OutBuf := TOutBuffer.Create();
  try
    D.Write(OutBuf);
    Data := OutBuf.ToString();
    Off := Int(D.Header().IndexOffset);
    // Primary header: synonymCount = 1, text 'Apple' at Off+5,
    // then a dword synonym offset.
    AssertEquals(1, OrdAt(Data, Off + 2));
    AssertEquals(Ord('A'), OrdAt(Data, Off + 5));
    SynOff := OrdAt(Data, Off + 10) + 256 * OrdAt(Data, Off + 11) +
      65536 * OrdAt(Data, Off + 12) + 16777216 * OrdAt(Data, Off + 13);
    // Synonym entry: word size, length byte, 'Apricot', ...
    AssertEquals(14, OrdAt(Data, SynOff));
    AssertEquals(7, OrdAt(Data, SynOff + 2));
    AssertEquals(Ord('A'), OrdAt(Data, SynOff + 3));
    AssertEquals(Ord('p'), OrdAt(Data, SynOff + 4));
  finally
    OutBuf.Free();
  end;
end;

procedure TTestIndex.TestI1Text255Ok;
var
  D: TDocument;
  Text: string;
  I: Int;
begin
  Text := '';
  for I := 1 to 255 do
    Text := Text + 'A';
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':i1. ' + Text + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
end;

procedure TTestIndex.TestI1Text256Errors;
var
  D: TDocument;
  Text: string;
  I: Int;
begin
  Text := '';
  for I := 1 to 256 do
    Text := Text + 'A';
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':i1. ' + Text + #10 +
    ':euserdoc.' + #10);
  // C++ I1::parse: ERR2_TEXTTOOLONG when text.size() > 255.
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestIndex.TestI2MissingRefidErrors;
var
  D: TDocument;
  OutBuf: TOutBuffer;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=5. Heading' + #10 +
    ':i1. Apple' + #10 +
    ':i2. Fruit' + #10 +
    ':euserdoc.' + #10);
  // C++ I2::parseAttributes: ERR1_NOREFID; buildIndex then fails
  // to resolve an empty refid, so the entry is never attached.
  AssertTrue(D.ErrorCount() >= 1);
  AssertEquals(1, D.IndexCount());
  OutBuf := TOutBuffer.Create();
  try
    D.Write(OutBuf);
    // Only the 5-byte primary 'Apple' entry is written.
    AssertEquals(10, D.Header().IndexSize);
  finally
    OutBuf.Free();
  end;
end;

procedure TTestIndex.TestI2UnknownRefidErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':i1 id=MAIN. Apple' + #10 +
    ':i2 refid=NOPE. Fruit' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
  AssertEquals(1, D.IndexCount());
end;

procedure TTestIndex.TestI1RootsKeepEmptySegments;
var
  D: TDocument;
  Roots: TList<string>;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':i1 roots=''A  B ''. Apple' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Roots := (HeadChild(D, 0) as TI1).SynRoots();
  // C++ splits on ' ' and pushes every segment, including
  // empties from double / trailing spaces.
  AssertEquals(4, Roots.Count);
  AssertEquals('A', Roots.Items[0]);
  AssertEquals('', Roots.Items[1]);
  AssertEquals('B', Roots.Items[2]);
  AssertEquals('', Roots.Items[3]);
end;

procedure TTestIndex.TestI1EmptyRootsIsOneSegment;
var
  D: TDocument;
  Roots: TList<string>;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':i1 roots=''''. Apple' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Roots := (HeadChild(D, 0) as TI1).SynRoots();
  // C++ pushes substr(0, npos) even for an empty value.
  AssertEquals(1, Roots.Count);
  AssertEquals('', Roots.Items[0]);
end;

procedure TTestIndex.TestIcmdAttributeErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':icmd foo=bar. DOIT' + #10 +
    ':euserdoc.' + #10);
  // C++ ICmd::parse reports ERR1_ATTRNOTDEF for attributes.
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestIndex.TestIcmdFlagErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':icmd global. DOIT' + #10 +
    ':euserdoc.' + #10);
  // C++ ICmd::parse reports ERR1_ATTRNOTDEF for flags.
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestIndex.TestIsynWithoutRootRegisters;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':isyn. Apricot Banana' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  // C++ ISyn::parse calls addSynonym unconditionally, even
  // with an empty root key.
  AssertEquals(1, D.SynonymCount());
end;

end.

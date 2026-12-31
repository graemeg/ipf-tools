unit TestGDict;

interface

uses
  SysUtils, blaise.testing, gdict, outbuffer, codepage;

type
  TTestGDict = class(TTestCase)
  published
    procedure TestInsertOrdersCaseInsensitive;
    procedure TestInsertCaseTieBreak;
    procedure TestInsertDuplicateReturnsExisting;
    procedure TestConvertAssignsIndexes;
    procedure TestFindIndex;
    procedure TestWriteWordLayout;
    procedure TestWriteWordTruncatesLongWord;
    procedure TestWriteWritesAllWordsInOrder;
    procedure TestWriteWordConvertsWithConverter;
  end;

implementation

procedure TTestGDict.TestInsertOrdersCaseInsensitive;
var
  D: TGlobalDictionary;
begin
  D := TGlobalDictionary.Create;
  D.Insert('banana');
  D.Insert('Apple');
  D.Insert('cherry');
  AssertEquals(3, D.Size());
  AssertEquals('Apple', D.WordAt(0).Text);
  AssertEquals('banana', D.WordAt(1).Text);
  AssertEquals('cherry', D.WordAt(2).Text);
end;

procedure TTestGDict.TestInsertCaseTieBreak;
var
  D: TGlobalDictionary;
begin
  D := TGlobalDictionary.Create;
  D.Insert('apple');
  D.Insert('Apple');
  AssertEquals(2, D.Size());
  AssertEquals('Apple', D.WordAt(0).Text);
  AssertEquals('apple', D.WordAt(1).Text);
end;

procedure TTestGDict.TestInsertDuplicateReturnsExisting;
var
  D: TGlobalDictionary;
  W1: TGDictWord;
  W2: TGDictWord;
begin
  D := TGlobalDictionary.Create;
  W1 := D.Insert('Hello');
  W2 := D.Insert('Hello');
  AssertEquals(1, D.Size());
  AssertTrue(W1 = W2);
end;

procedure TTestGDict.TestConvertAssignsIndexes;
var
  D: TGlobalDictionary;
begin
  D := TGlobalDictionary.Create;
  D.Insert('zebra');
  D.Insert('Apple');
  D.Insert('mango');
  D.Convert(5);
  AssertEquals(0, D.WordAt(0).Index);
  AssertEquals(1, D.WordAt(1).Index);
  AssertEquals(2, D.WordAt(2).Index);
  AssertEquals('Apple', D.WordAt(0).Text);
end;

procedure TTestGDict.TestFindIndex;
var
  D: TGlobalDictionary;
begin
  D := TGlobalDictionary.Create;
  D.Insert('zebra');
  D.Insert('Apple');
  D.Convert(1);
  AssertEquals(0, D.FindIndex('Apple'));
  AssertEquals(1, D.FindIndex('zebra'));
end;

procedure TTestGDict.TestWriteWordLayout;
var
  D: TGlobalDictionary;
  W: TGDictWord;
  B: TOutBuffer;
  S: string;
begin
  D := TGlobalDictionary.Create;
  W := D.Insert('Hi');
  B := TOutBuffer.Create;
  AssertEquals(3, W.WriteWord(B));
  S := B.ToString();
  AssertEquals(3, Length(S));
  AssertEquals(3, OrdAt(S, 0));
  AssertEquals(Ord('H'), OrdAt(S, 1));
  AssertEquals(Ord('i'), OrdAt(S, 2));
end;

procedure TTestGDict.TestWriteWordTruncatesLongWord;
var
  D: TGlobalDictionary;
  W: TGDictWord;
  B: TOutBuffer;
  S: string;
  I: Int;
begin
  D := TGlobalDictionary.Create;
  S := '';
  for I := 1 to 300 do
    S := S + 'x';
  W := D.Insert(S);
  B := TOutBuffer.Create;
  AssertEquals(255, W.WriteWord(B));
  S := B.ToString();
  AssertEquals(255, Length(S));
  AssertEquals(255, OrdAt(S, 0));
  AssertEquals(Ord('x'), OrdAt(S, 254));
end;

procedure TTestGDict.TestWriteWritesAllWordsInOrder;
var
  D: TGlobalDictionary;
  B: TOutBuffer;
  S: string;
begin
  D := TGlobalDictionary.Create;
  D.Insert('b');
  D.Insert('a');
  D.Convert(1);
  B := TOutBuffer.Create;
  AssertEquals(0, D.Write(B));
  S := B.ToString();
  AssertEquals(4, Length(S));
  AssertEquals(2, OrdAt(S, 0));
  AssertEquals(Ord('a'), OrdAt(S, 1));
  AssertEquals(2, OrdAt(S, 2));
  AssertEquals(Ord('b'), OrdAt(S, 3));
  AssertEquals(4, D.Length());
end;

procedure TTestGDict.TestWriteWordConvertsWithConverter;
var
  D: TGlobalDictionary;
  B: TOutBuffer;
  S: string;
  Cp: TCodePage;
begin
  D := TGlobalDictionary.Create;
  Cp := CodePageForName('ibm850');
  try
    D.SetConverter(Cp);
    D.Insert('café');
    B := TOutBuffer.Create;
    try
      D.Write(B);
      S := B.ToString();
      AssertEquals(5, Length(S));  // length byte + 4 encoded bytes
      AssertEquals(5, OrdAt(S, 0));  // length incl. itself
      AssertEquals($82, OrdAt(S, 4));  // é in CP850
    finally
      B.Free();
    end;
  finally
    Cp.Free();
  end;
end;

end.

unit TestCell;

interface

uses
  SysUtils, blaise.testing, cell, outbuffer, codepage;

type
  TTestCell = class(TTestCase)
  published
    procedure TestAddByteWordDWordLittleEndian;
    procedure TestAddTextAndGetPosUpdateByte;
    procedure TestLocalDictionarySortedInsertAndDedup;
    procedure TestLDIndex;
    procedure TestDictFull;
    procedure TestWriteLayout;
    procedure TestWriteEmptyLocalDictionary;
    procedure TestEnsureNonEmptyAddsSpace;
    procedure TestAddTextConvertsWithConverter;
    procedure TestEncodedLengthWithoutConverter;
  end;

implementation

procedure TTestCell.TestAddByteWordDWordLittleEndian;
var
  C: TCell;
  S: string;
begin
  C := TCell.Create(245);
  C.AddByte($41);
  C.AddWord($1234);
  C.AddDWord($89ABCDEF);
  S := C.EncodedText;
  AssertEquals(7, Length(S));
  AssertEquals($41, OrdAt(S, 0));
  AssertEquals($34, OrdAt(S, 1));
  AssertEquals($12, OrdAt(S, 2));
  AssertEquals($EF, OrdAt(S, 3));
  AssertEquals($CD, OrdAt(S, 4));
  AssertEquals($AB, OrdAt(S, 5));
  AssertEquals($89, OrdAt(S, 6));
end;

procedure TTestCell.TestAddTextAndGetPosUpdateByte;
var
  C: TCell;
  Start: Int;
begin
  C := TCell.Create(245);
  C.AddByte(CellEscape);
  Start := C.GetPos();
  C.AddByte($02);
  C.AddByte($0B);
  AssertEquals(2, C.GetPos(Start));
  C.UpdateByte(Start, $03);
  AssertEquals($03, OrdAt(C.EncodedText, 1));
  AssertEquals($0B, OrdAt(C.EncodedText, 2));
end;

procedure TTestCell.TestLocalDictionarySortedInsertAndDedup;
var
  C: TCell;
begin
  C := TCell.Create(245);
  C.AddTextToLD(10);
  C.AddTextToLD(3);
  C.AddTextToLD(7);
  C.AddTextToLD(3);
  AssertEquals(3, C.DictCount());
  AssertEquals(3, C.LocalDictAt(0));
  AssertEquals(7, C.LocalDictAt(1));
  AssertEquals(10, C.LocalDictAt(2));
end;

procedure TTestCell.TestLDIndex;
var
  C: TCell;
begin
  C := TCell.Create(245);
  C.AddTextToLD(10);
  C.AddTextToLD(3);
  AssertEquals(0, C.LDIndex(3));
  AssertEquals(1, C.LDIndex(10));
end;

procedure TTestCell.TestDictFull;
var
  C: TCell;
begin
  C := TCell.Create(2);
  AssertFalse(C.DictFull());
  C.AddTextToLD(1);
  AssertFalse(C.DictFull());
  C.AddTextToLD(2);
  AssertTrue(C.DictFull());
end;

procedure TTestCell.TestWriteLayout;
var
  C: TCell;
  B: TOutBuffer;
  S: string;
begin
  C := TCell.Create(245);
  C.AddTextToLD(5);
  C.AddTextToLD(9);
  C.AddByte(CellEndParagraph);
  C.AddWord(1);
  B := TOutBuffer.Create;
  AssertEquals(0, C.Write(B));
  S := B.ToString();
  // header 8 bytes: zero, dictOffset(11), dictCount(2), textCount(3)
  // data 3 bytes, dict 4 bytes
  AssertEquals(15, Length(S));
  AssertEquals(0, OrdAt(S, 0));
  AssertEquals(11, OrdAt(S, 1));
  AssertEquals(0, OrdAt(S, 2));
  AssertEquals(0, OrdAt(S, 3));
  AssertEquals(0, OrdAt(S, 4));
  AssertEquals(2, OrdAt(S, 5));
  AssertEquals(3, OrdAt(S, 6));
  AssertEquals(0, OrdAt(S, 7));
  AssertEquals(CellEndParagraph, OrdAt(S, 8));
  AssertEquals(1, OrdAt(S, 9));
  AssertEquals(0, OrdAt(S, 10));
  AssertEquals(5, OrdAt(S, 11));
  AssertEquals(0, OrdAt(S, 12));
  AssertEquals(9, OrdAt(S, 13));
  AssertEquals(0, OrdAt(S, 14));
end;

procedure TTestCell.TestWriteEmptyLocalDictionary;
var
  C: TCell;
  B: TOutBuffer;
  S: string;
begin
  C := TCell.Create(245);
  C.AddByte($FE);
  B := TOutBuffer.Create;
  C.Write(B);
  S := B.ToString();
  AssertEquals(9, Length(S));
  AssertEquals(0, OrdAt(S, 5)); // dictCount
  AssertEquals(1, OrdAt(S, 6)); // textCount
  AssertEquals($FE, OrdAt(S, 8));
end;

procedure TTestCell.TestAddTextConvertsWithConverter;
var
  C: TCell;
  Cp: TCodePage;
begin
  C := TCell.Create(245);
  Cp := CodePageForName('ibm850');
  try
    C.SetConverter(Cp);
    AssertEquals(1, C.EncodedLength('é'));
    AssertEquals(1, C.EncodedLength('€'));  // unmappable: one subchar
    C.AddText('café');
    C.AddText('€');
    AssertEquals(5, C.TextCount());
    AssertEquals(Ord('c'), OrdAt(C.EncodedText, 0));
    AssertEquals($82, OrdAt(C.EncodedText, 3));  // é in CP850
    AssertEquals($7F, OrdAt(C.EncodedText, 4));  // subchar
  finally
    Cp.Free();
  end;
end;

procedure TTestCell.TestEncodedLengthWithoutConverter;
var
  C: TCell;
begin
  C := TCell.Create(245);
  AssertEquals(2, C.EncodedLength('ab'));
  C.AddText('é');
  AssertEquals(2, C.TextCount());  // raw UTF-8 bytes, no conversion
end;

procedure TTestCell.TestEnsureNonEmptyAddsSpace;
var
  C: TCell;
begin
  C := TCell.Create(245);
  AssertTrue(C.Empty());
  C.EnsureNonEmpty();
  AssertFalse(C.Empty());
  AssertEquals(1, C.TextCount());
  AssertEquals(CellSpace, OrdAt(C.EncodedText, 0));
  C.AddByte(CellLineBreak);
  C.EnsureNonEmpty();
  AssertEquals(2, C.TextCount());
end;

end.

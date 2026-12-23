unit TestFts;

interface

uses
  SysUtils, blaise.testing, fts, outbuffer;

type
  TTestFts = class(TTestCase)
  published
    procedure TestNone;
    procedure TestAll;
    procedure TestPresent;
    procedure TestAbsent;
    procedure TestTrunc;
    procedure TestDoubleTrunc;
    procedure TestRle;
    procedure TestBigHeader;
  end;

implementation

procedure TTestFts.TestNone;
var
  E: TFTSElement;
  Buf: TOutBuffer;
  Data: string;
begin
  E := TFTSElement.Create();
  E.SetPages(4);
  E.Build();
  Buf := TOutBuffer.Create();
  AssertEquals(2, Int(E.Write(Buf, False)));
  Data := Buf.ToString();
  AssertEquals(2, OrdAt(Data, 0)); // size
  AssertEquals(0, OrdAt(Data, 1)); // NONE
end;

procedure TTestFts.TestAll;
var
  E: TFTSElement;
  Buf: TOutBuffer;
  Data: string;
  I: Int;
begin
  E := TFTSElement.Create();
  E.SetPages(3);
  for I := 0 to 2 do
    E.OnPage(I);
  E.Build();
  Buf := TOutBuffer.Create();
  E.Write(Buf, False);
  Data := Buf.ToString();
  AssertEquals(2, OrdAt(Data, 0));
  AssertEquals(1, OrdAt(Data, 1)); // ALL
end;

procedure TTestFts.TestPresent;
var
  E: TFTSElement;
  Buf: TOutBuffer;
  Data: string;
begin
  // Pages 0 and 39 of 40: the 5-byte bitstring loses to a 2-word
  // present list.
  E := TFTSElement.Create();
  E.SetPages(40);
  E.OnPage(0);
  E.OnPage(39);
  E.Build();
  Buf := TOutBuffer.Create();
  E.Write(Buf, False);
  Data := Buf.ToString();
  AssertEquals(6, OrdAt(Data, 0));
  AssertEquals(3, OrdAt(Data, 1)); // PRESENT
  AssertEquals(0, OrdAt(Data, 2));
  AssertEquals(0, OrdAt(Data, 3));
  AssertEquals(39, OrdAt(Data, 4));
  AssertEquals(0, OrdAt(Data, 5));
end;

procedure TTestFts.TestAbsent;
var
  E: TFTSElement;
  Buf: TOutBuffer;
  Data: string;
  I: Int;
begin
  // Every page of 40 except page 39: the absent list (1 word) wins.
  E := TFTSElement.Create();
  E.SetPages(40);
  for I := 0 to 38 do
    E.OnPage(I);
  E.Build();
  Buf := TOutBuffer.Create();
  E.Write(Buf, False);
  Data := Buf.ToString();
  AssertEquals(4, OrdAt(Data, 0));
  AssertEquals(4, OrdAt(Data, 1)); // ABSENT
  AssertEquals(39, OrdAt(Data, 2));
  AssertEquals(0, OrdAt(Data, 3));
end;

procedure TTestFts.TestTrunc;
var
  E: TFTSElement;
  Buf: TOutBuffer;
  Data: string;
begin
  E := TFTSElement.Create();
  E.SetPages(8);
  E.OnPage(0);
  E.Build();
  Buf := TOutBuffer.Create();
  E.Write(Buf, False);
  Data := Buf.ToString();
  AssertEquals(3, OrdAt(Data, 0));
  AssertEquals(5, OrdAt(Data, 1)); // TRUNC
  AssertEquals($80, OrdAt(Data, 2));
end;

procedure TTestFts.TestDoubleTrunc;
var
  E: TFTSElement;
  Buf: TOutBuffer;
  Data: string;
begin
  // Pages 32 and 33 of 40: TRUNC keeps 5 bytes, PRESENT 4 words,
  // DBL_TRUNC drops 4 leading zero bytes and wins with 3.
  E := TFTSElement.Create();
  E.SetPages(40);
  E.OnPage(32);
  E.OnPage(33);
  E.Build();
  Buf := TOutBuffer.Create();
  E.Write(Buf, False);
  Data := Buf.ToString();
  AssertEquals(5, OrdAt(Data, 0));
  AssertEquals(6, OrdAt(Data, 1)); // DBL_TRUNC
  AssertEquals(4, OrdAt(Data, 2));
  AssertEquals(0, OrdAt(Data, 3));
  AssertEquals($C0, OrdAt(Data, 4));
end;

procedure TTestFts.TestRle;
var
  E: TFTSElement;
  Buf: TOutBuffer;
  Data: string;
  I: Int;
begin
  // 5 bytes of 0x55: a single run beats TRUNC. encodeRun stores
  // the count post-decremented, as in the C++ original.
  E := TFTSElement.Create();
  E.SetPages(40);
  for I := 0 to 39 do
    if ((I mod 8) = 1) or ((I mod 8) = 3) or ((I mod 8) = 5) or
       ((I mod 8) = 7) then
      E.OnPage(I);
  E.Build();
  Buf := TOutBuffer.Create();
  E.Write(Buf, False);
  Data := Buf.ToString();
  AssertEquals(5, OrdAt(Data, 0));
  AssertEquals(2, OrdAt(Data, 1)); // RLE
  AssertEquals(1, OrdAt(Data, 2)); // marker
  AssertEquals(4, OrdAt(Data, 3)); // run count, post-decremented
  AssertEquals($55, OrdAt(Data, 4));
end;

procedure TTestFts.TestBigHeader;
var
  E: TFTSElement;
  Buf: TOutBuffer;
  Data: string;
  I: Int;
  J: Int;
  Value: Byte;
begin
  // 400 bytes in runs of three (0xAA x3, 0x55 x3, ...): RLE (134
  // runs x 2 bytes) is cheapest, and dataSize + 2 > 255, so the
  // entry uses a 16-bit size header.
  E := TFTSElement.Create();
  E.SetPages(3200);
  for I := 0 to 399 do
  begin
    if ((I div 3) mod 2) = 0 then
      Value := $AA
    else
      Value := $55;
    for J := 0 to 7 do
      if (Value and ($80 shr J)) <> 0 then
        E.OnPage(I * 8 + J);
  end;
  E.Build();
  AssertTrue(E.IsBigFts());
  Buf := TOutBuffer.Create();
  E.Write(Buf, True);
  Data := Buf.ToString();
  AssertEquals(272, Int(OrdAt(Data, 0)) + 256 * OrdAt(Data, 1));
  AssertEquals(2, OrdAt(Data, 2)); // RLE
  AssertEquals(272, Length(Data));
end;

end.

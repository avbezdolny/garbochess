unit GarboChess;

{$ifdef FPC}
    {$mode objfpc}{$H+}{$J-}
{$endif}

{$R-}  // Отключаем проверку диапазонов для всего этого модуля
{$Q-}  // Отключаем проверку переполнения для всего этого модуля

interface

uses
  SysUtils, Classes;

type
  TIntArray = array of integer;

  THashEntry = record
    Lock: cardinal;
    Value: integer;
    Flags: integer;
    HashDepth: integer;
    BestMove: integer;
    Valid: boolean;
  end;

  THashResult = record
    HashKeyLow: cardinal;
    HashKeyHigh: cardinal;
  end;

  TUndoHist = record
    Ep: integer;
    CastleRights: integer;
    InCheck: boolean;
    BaseEval: integer;
    HashKeyLow: cardinal;
    HashKeyHigh: cardinal;
    Move50: integer;
    Captured: integer;
  end;

  TMovePicker = record
    HashMove: integer;
    Depth: integer;
    Killer1: integer;
    Killer2: integer;
    Moves: TIntArray;
    LosingCaptures: TIntArray;
    MCount: integer;
    AtMove: integer;
    MScores: TIntArray;
    Stage: integer;
  end;

  TZobrist = record
    Mt: array[0..623] of cardinal;
    Mti: integer;
  end;

  TMoveCallback = procedure(BestMove, Value, Ply: integer; const Info: string) of object;

const
  colorBlack = 16; // 0x10
  colorWhite = 8;  // 0x08

  pieceEmpty = 0;
  piecePawn = 1;
  pieceKnight = 2;
  pieceBishop = 3;
  pieceRook = 4;
  pieceQueen = 5;
  pieceKing = 6;

  moveflagEPC = (2 shl 16);
  moveflagCastleKing = (4 shl 16);
  moveflagCastleQueen = (8 shl 16);
  moveflagPromotion = (16 shl 16);
  moveflagPromoteKnight = (32 shl 16);
  moveflagPromoteQueen = (64 shl 16);
  moveflagPromoteBishop = (128 shl 16);

  hashflagAlpha = 1;
  hashflagBeta = 2;
  hashflagExact = 3;

  minEval = -2000000;
  maxEval = 2000000;
  minMateBuffer = minEval + 2000;
  maxMateBuffer = maxEval - 2000;

  g_hashSize = (1 shl 22);
  g_hashMask = g_hashSize - 1;

var
  g_timeout: double = 10.0;
  g_maxfinCnt: integer = 100000;
  g_startTime: QWord = 0;
  g_finCnt: integer = 0;
  g_foundmove: integer = 0;

  g_board: array[0..255] of integer;
  g_toMove: integer = 0;
  g_castleRights: integer = 0;
  g_enPassentSquare: integer = 0;
  g_baseEval: integer = 0;
  g_hashKeyLow: cardinal = 0;
  g_hashKeyHigh: cardinal = 0;
  g_inCheck: boolean = False;

  g_moveCount: integer = 0;
  g_moveUndoStack: array of TUndoHist;
  g_move50: integer = 0;
  g_repMoveStack: array of cardinal;

  g_hashTable: array of THashEntry;
  g_killers: array[0..127, 0..1] of integer;
  historyTable: array[0..31, 0..255] of integer;

  g_zobristLow: array[0..255, 0..15] of cardinal;
  g_zobristHigh: array[0..255, 0..15] of cardinal;
  g_zobristBlackLow: cardinal = 0;
  g_zobristBlackHigh: cardinal = 0;

  g_mobUnit: array[0..1, 0..255] of integer;

  g_nodeCount: int64 = 0;
  g_qNodeCount: int64 = 0;
  g_searchValid: boolean = True;

  g_vectorDelta: array[0..255, 0..255] of integer;
  g_vectdelta: array[0..255] of integer;

  pieceSquareAdj: array[0..7, 0..255] of integer;
  flipTable: array[0..255] of integer;
  g_pieceIndex: array[0..255] of integer;
  g_pieceList: array[0..2 * 8 * 16 - 1] of integer;
  g_pieceCount: array[0..2 * 8 - 1] of integer;

  OnFinishPly: TMoveCallback = nil;
  OnFinishMove: TMoveCallback = nil;

procedure InitEngine;
procedure ResetGame;
procedure InitializeFromFen(const Fen: string);
function GetFen: string;
procedure Search(MaxPly: integer);
function MakeMove(Move: integer): boolean;
procedure UnmakeMove(Move: integer);
function GenerateValidMoves: TIntArray;
function FormatMove(Move: integer): string;
function GetMoveFromString(const MoveString: string): integer;
function GetMoveSAN(Move: integer; ValidMoves: TIntArray): string;
function FormatSquare(Square: integer): string;
function deFormatSquare(const AtStr: string): integer;
procedure AutoGame;

implementation

const
  g_bishopDeltas: array[0..3] of integer = (-15, -17, 15, 17);
  g_knightDeltas: array[0..7] of integer = (31, 33, 14, -14, -31, -33, 18, -18);
  g_rookDeltas: array[0..3] of integer = (-1, 1, -16, 16);
  g_queenDeltas: array[0..7] of integer = (-1, 1, -15, 15, -17, 17, -16, 16);

  g_seeValues: array[0..15] of integer =
    (0, 1, 3, 3, 5, 9, 900, 0, 0, 1, 3, 3, 5, 9, 900, 0);

  g_castleRightsMask: array[0..191] of integer = (
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 7, 15, 15, 15, 3, 15, 15, 11, 0, 0, 0, 0,
    0, 0, 0, 0, 15, 15, 15, 15, 15, 15, 15, 15, 0, 0, 0, 0,
    0, 0, 0, 0, 15, 15, 15, 15, 15, 15, 15, 15, 0, 0, 0, 0,
    0, 0, 0, 0, 15, 15, 15, 15, 15, 15, 15, 15, 0, 0, 0, 0,
    0, 0, 0, 0, 15, 15, 15, 15, 15, 15, 15, 15, 0, 0, 0, 0,
    0, 0, 0, 0, 15, 15, 15, 15, 15, 15, 15, 15, 0, 0, 0, 0,
    0, 0, 0, 0, 15, 15, 15, 15, 15, 15, 15, 15, 0, 0, 0, 0,
    0, 0, 0, 0, 13, 15, 15, 15, 12, 15, 15, 14, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    );

  materialTable: array[0..6] of integer = (0, 800, 3350, 3450, 5000, 9750, 600000);

  pawnAdj: array[0..63] of integer = (
    0, 0, 0, 0, 0, 0, 0, 0, -25, 105, 135, 270, 270,
    135, 105, -25, -80, 0, 30, 176, 176, 30, 0, -80, -85, -5,
    25, 175, 175, 25, -5, -85, -90, -10, 20, 125, 125, 20, -10,
    -90, -95, -15, 15, 75, 75, 15, -15, -95, -100, -20, 10, 70, 70, 10, -20, -100,
    0, 0, 0, 0, 0, 0, 0, 0
    );

  knightAdj: array[0..63] of integer =
    (-200, -100, -50, -50, -50, -50, -100, -200, -100, 0, 0, 0,
    0, 0, 0, -100, -50, 0, 60, 60, 60, 60, 0, -50, -50,
    0, 30, 60, 60, 30, 0, -50, -50, 0, 30, 60, 60, 30,
    0, -50, -50, 0, 30, 30, 30, 30, 0, -50, -100, 0, 0,
    0, 0, 0, 0, -100, -200, -50, -25, -25, -25, -25, -50, -200
    );

  bishopAdj: array[0..63] of integer =
    (-50, -50, -25, -10, -10, -25, -50, -50, -50, -25, -10, 0,
    0, -10, -25, -50, -25, -10, 0, 25, 25, 0, -10, -25, -10,
    0, 25, 40, 40, 25, 0, -10, -10, 0, 25, 40, 40, 25,
    0, -10, -25, -10, 0, 25, 25, 0, -10, -25, -50, -25, -10,
    0, 0, -10, -25, -50, -50, -50, -25, -10, -10, -25, -50, -50
    );

  rookAdj: array[0..63] of integer = (-60, -30, -10, 20, 20, -10, -30, -60,
    40, 70, 90, 120, 120, 90, 70, 40, -60, -30, -10, 20, 20,
    -10, -30, -60, -60, -30, -10, 20, 20, -10, -30, -60, -60, -30,
    -10, 20, 20, -10, -30, -60, -60, -30, -10, 20, 20, -10, -30,
    -60, -60, -30, -10, 20, 20, -10, -30, -60, -60, -30, -10, 20, 20, -10, -30, -60
    );

  kingAdj: array[0..63] of integer = (
    50, 150, -25, -125, -125, -25, 150, 50,
    50, 150, -25, -125, -125, -25, 150, 50,
    50, 150, -25, -125, -125, -25, 150, 50,
    50, 150, -25, -125, -125, -25, 150, 50,
    50, 150, -25, -125, -125, -25, 150, 50,
    50, 150, -25, -125, -125, -25, 150, 50,
    50, 150, -25, -125, -125, -25, 150, 50,
    150, 250, 75, -25, -25, 75, 250, 150
    );

  emptyAdj: array[0..63] of integer = (
    0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0
    );

  PieceCharList: array[0..7] of char = (' ', 'p', 'n', 'b', 'r', 'q', 'k', ' ');

function IIf(Ask: boolean; OnTrue, OnFalse: integer): integer; inline;
begin
  if Ask then Result := OnTrue
  else
    Result := OnFalse;
end;

function IIfStr(Ask: boolean; const OnTrue, OnFalse: string): string; inline;
begin
  if Ask then Result := OnTrue
  else
    Result := OnFalse;
end;

procedure AppendInt(var Arr: TIntArray; Val: integer); inline;
var
  L: integer;
begin
  L := Length(Arr);
  SetLength(Arr, L + 1);
  Arr[L] := Val;
end;

function FormatSquare(Square: integer): string;
begin
  Result := Chr(Ord('a') + (Square and 15) - 4) + IntToStr((9 - (Square shr 4)) + 1);
end;

function deFormatSquare(const AtStr: string): integer;
var
  h, v: integer;
begin
  h := Ord(AtStr[1]) - Ord('a') + 4;
  v := 9 - (Ord(AtStr[2]) - Ord('0') - 1);
  Result := h or (v shl 4);
end;

function MakeSquare(Row, Column: integer): integer; inline;
begin
  Result := ((Row + 2) shl 4) or (Column + 4);
end;

procedure MakeTable(kI: integer; const Table: array of integer);
var
  Row, Col: integer;
begin
  for Row := 0 to 7 do
    for Col := 0 to 7 do
      pieceSquareAdj[kI][MakeSquare(Row, Col)] := Table[(Row * 8) + Col];
end;

function GetFen: string;
var
  Row, Empty, Col, Piece: integer;
  PieceChar: char;
begin
  Result := '';
  for Row := 0 to 7 do
  begin
    if Row <> 0 then
      Result := Result + '/';
    Empty := 0;
    for Col := 0 to 7 do
    begin
      Piece := g_board[((Row + 2) shl 4) + Col + 4];
      if Piece = 0 then
        Inc(Empty)
      else
      begin
        if Empty <> 0 then
        begin
          Result := Result + IntToStr(Empty);
          Empty := 0;
        end;
        PieceChar := PieceCharList[Piece and 7];
        if (Piece and colorWhite) <> 0 then
          Result := Result + UpCase(PieceChar)
        else
          Result := Result + PieceChar;
      end;
    end;
    if Empty <> 0 then
      Result := Result + IntToStr(Empty);
  end;

  Result := Result + IIfStr(g_toMove > 0, ' w', ' b') + ' ';
  if g_castleRights = 0 then
    Result := Result + '-'
  else
  begin
    if (g_castleRights and 1) <> 0 then Result := Result + 'K';
    if (g_castleRights and 2) <> 0 then Result := Result + 'Q';
    if (g_castleRights and 4) <> 0 then Result := Result + 'k';
    if (g_castleRights and 8) <> 0 then Result := Result + 'q';
  end;

  Result := Result + ' ';
  if g_enPassentSquare < 1 then
    Result := Result + '-'
  else
    Result := Result + FormatSquare(g_enPassentSquare);
end;

procedure InitializeEval;
var
  i, Friend, Enemy: integer;
begin
  for i := 0 to 1 do
  begin
    Enemy := IIf(i = 0, 16, 8);
    Friend := IIf(i = 0, 8, 16);
    g_mobUnit[i][0] := 1;
    g_mobUnit[i][128] := 0;
    g_mobUnit[i][Enemy or piecePawn] := 1;
    g_mobUnit[i][Enemy or pieceBishop] := 1;
    g_mobUnit[i][Enemy or pieceKnight] := 1;
    g_mobUnit[i][Enemy or pieceRook] := 1;
    g_mobUnit[i][Enemy or pieceQueen] := 1;
    g_mobUnit[i][Enemy or pieceKing] := 1;
    g_mobUnit[i][Friend or piecePawn] := 0;
    g_mobUnit[i][Friend or pieceBishop] := 0;
    g_mobUnit[i][Friend or pieceKnight] := 0;
    g_mobUnit[i][Friend or pieceRook] := 0;
    g_mobUnit[i][Friend or pieceQueen] := 0;
    g_mobUnit[i][Friend or pieceKing] := 0;
  end;
end;

procedure StoreHash(Value, Flags, Ply, Move, Depth: integer);
var
  hs: THashEntry;
begin
  if Value >= maxMateBuffer then
    Value := Value + Depth
  else if Value <= minMateBuffer then
    Value := Value - Depth;
  hs.Lock := g_hashKeyHigh;
  hs.Value := Value;
  hs.Flags := Flags;
  hs.HashDepth := Ply;
  hs.BestMove := Move;
  hs.Valid := True;
  g_hashTable[g_hashKeyLow and g_hashMask] := hs;
end;

function SetHash: THashResult;
var
  i, Piece: integer;
begin
  Result.HashKeyLow := 0;
  Result.HashKeyHigh := 0;
  for i := 0 to 255 do
  begin
    Piece := g_board[i];
    if (Piece and 24) > 0 then
    begin
      Result.HashKeyLow := Result.HashKeyLow xor g_zobristLow[i][Piece and 15];
      Result.HashKeyHigh := Result.HashKeyHigh xor g_zobristHigh[i][Piece and 15];
    end;
  end;
  if g_toMove = 0 then
  begin
    Result.HashKeyLow := Result.HashKeyLow xor g_zobristBlackLow;
    Result.HashKeyHigh := Result.HashKeyHigh xor g_zobristBlackHigh;
  end;
end;

procedure InitializePieceList;
var
  i, j, Piece: integer;
begin
  for i := 0 to 15 do
  begin
    g_pieceCount[i] := 0;
    for j := 0 to 15 do
      g_pieceList[(i shl 4) or j] := 0;
  end;
  for i := 0 to 255 do
  begin
    g_pieceIndex[i] := 0;
    if (g_board[i] and (colorWhite or colorBlack)) > 0 then
    begin
      Piece := g_board[i] and 15;
      g_pieceList[(Piece shl 4) or g_pieceCount[Piece]] := i;
      g_pieceIndex[i] := g_pieceCount[Piece];
      Inc(g_pieceCount[Piece]);
    end;
  end;
end;

function IsSquareAttackableFrom(Target, SFrom: integer): boolean;
var
  Index, Piece, IncVal: integer;
begin
  Index := SFrom - Target + 128;
  Piece := g_board[SFrom];
  if (g_vectorDelta[Index][(Piece shr 3) and 1] and (1 shl (Piece and 7))) > 0 then
  begin
    IncVal := g_vectdelta[Index];
    while True do
    begin
      SFrom := SFrom + IncVal;
      if SFrom = Target then
        Exit(True);
      if g_board[SFrom] <> 0 then
        Break;
    end;
  end;
  Result := False;
end;

function IsSquareAttackable(Target, Color: integer): boolean;
var
  IncVal, Pawn, Index, Square, i: integer;
begin
  IncVal := IIf(Color > 0, -16, 16);
  Pawn := IIf(Color > 0, colorWhite, colorBlack) or 1;
  if g_board[Target - (IncVal - 1)] = Pawn then Exit(True);
  if g_board[Target - (IncVal + 1)] = Pawn then Exit(True);
  for i := 2 to 6 do
  begin
    Index := (Color or i) shl 4;
    Square := g_pieceList[Index];
    while Square <> 0 do
    begin
      if IsSquareAttackableFrom(Target, Square) then
        Exit(True);
      Inc(Index);
      Square := g_pieceList[Index];
    end;
  end;
  Result := False;
end;

procedure InitializeFromFen(const Fen: string);
var
  Chunks: TStringList;
  i, j, Row, Col, Piece: integer;
  Pieces: string;
  c: char;
  IsBlack: boolean;
  HashRes: THashResult;
begin
  Chunks := TStringList.Create;
  try
    Chunks.Delimiter := ' ';
    Chunks.StrictDelimiter := True;
    Chunks.DelimitedText := Trim(Fen);
    for i := 0 to 255 do
      g_board[i] := 128; // 0x80
    Row := 0;
    Col := 0;
    Pieces := Chunks[0];
    for i := 1 to Length(Pieces) do
    begin
      c := Pieces[i];
      if c = '/' then
      begin
        Inc(Row);
        Col := 0;
      end
      else if (c >= '0') and (c <= '9') then
      begin
        for j := 0 to (Ord(c) - Ord('0')) - 1 do
        begin
          g_board[((Row + 2) * 16) + (Col + 4)] := 0;
          Inc(Col);
        end;
      end
      else
      begin
        IsBlack := (c >= 'a') and (c <= 'z');
        Piece := IIf(IsBlack, colorBlack, colorWhite);
        if not IsBlack then
          c := LowerCase(c);
        case c of
          'p': Piece := Piece or piecePawn;
          'b': Piece := Piece or pieceBishop;
          'n': Piece := Piece or pieceKnight;
          'r': Piece := Piece or pieceRook;
          'q': Piece := Piece or pieceQueen;
          'k': Piece := Piece or pieceKing;
        end;
        g_board[((Row + 2) * 16) + (Col + 4)] := Piece;
        Inc(Col);
      end;
    end;
    InitializePieceList;
    if Chunks.Count > 1 then
      g_toMove := IIf(Chunks[1] = 'w', colorWhite, 0)
    else
      g_toMove := colorWhite;
    g_castleRights := 0;
    if Chunks.Count > 2 then
    begin
      if Pos('K', Chunks[2]) > 0 then g_castleRights := g_castleRights or 1;
      if Pos('Q', Chunks[2]) > 0 then g_castleRights := g_castleRights or 2;
      if Pos('k', Chunks[2]) > 0 then g_castleRights := g_castleRights or 4;
      if Pos('q', Chunks[2]) > 0 then g_castleRights := g_castleRights or 8;
    end;
    g_enPassentSquare := -1;
    if (Chunks.Count > 3) and (Pos('-', Chunks[3]) = 0) then
      g_enPassentSquare := deFormatSquare(Chunks[3]);
    HashRes := SetHash;
    g_hashKeyLow := HashRes.HashKeyLow;
    g_hashKeyHigh := HashRes.HashKeyHigh;
    g_baseEval := 0;
    for i := 0 to 255 do
    begin
      if (g_board[i] and colorWhite) > 0 then
      begin
        g_baseEval := g_baseEval + pieceSquareAdj[g_board[i] and 7][i];
        g_baseEval := g_baseEval + materialTable[g_board[i] and 7];
      end
      else if (g_board[i] and colorBlack) > 0 then
      begin
        g_baseEval := g_baseEval - pieceSquareAdj[g_board[i] and 7][flipTable[i]];
        g_baseEval := g_baseEval - materialTable[g_board[i] and 7];
      end;
    end;
    if g_toMove = 0 then
      g_baseEval := -g_baseEval;
    g_move50 := 0;
    g_moveCount := 0;
    g_inCheck := IsSquareAttackable(g_pieceList[(g_toMove or pieceKing) shl 4],
      8 - g_toMove);
  finally
    Chunks.Free;
  end;
end;

function IsHashMoveValid(HashMove: integer): boolean;
var
  SFrom, STo, Dir, OurPiece, PieceType, Row: integer;
begin
  if HashMove = 0 then Exit(False);
  SFrom := HashMove and 255;
  STo := (HashMove shr 8) and 255;
  Dir := STo - SFrom;
  OurPiece := g_board[SFrom];
  PieceType := OurPiece and 7;
  if (PieceType < piecePawn) or (PieceType > pieceKing) then Exit(False);
  if g_toMove <> (OurPiece and 8) then Exit(False);
  if (g_board[STo] <> 0) and (g_toMove = (g_board[STo] and 8)) then Exit(False);
  if PieceType = piecePawn then
  begin
    if (HashMove and moveflagEPC) > 0 then Exit(False);
    if (g_toMove = colorWhite) <> (Dir < 0) then Exit(False);
    Row := STo and 240; // 0xF0
    if (((Row = 144) and (g_toMove = 0)) or ((Row = 32) and (g_toMove > 0))) <>
      ((HashMove and moveflagPromotion) > 0) then
      Exit(False);
    if (Dir = -16) or (Dir = 16) then
      Exit(g_board[STo] = 0)
    else if (Dir = -15) or (Dir = -17) or (Dir = 15) or (Dir = 17) then
      Exit(g_board[STo] <> 0)
    else if Dir = -32 then
    begin
      if (Row <> 96) or (g_board[STo] <> 0) or (g_board[SFrom - 16] <> 0) then Exit(False);
    end
    else if Dir = 32 then
    begin
      if (Row <> 80) or (g_board[STo] <> 0) or (g_board[SFrom + 16] <> 0) then Exit(False);
    end
    else
      Exit(False);
    Result := True;
  end
  else
  begin
    if (HashMove shr 16) > 0 then Exit(False);
    Result := IsSquareAttackableFrom(STo, SFrom);
  end;
end;

function IsRepDraw: boolean;
var
  i, Stop: integer;
begin
  i := g_moveCount - 5;
  Stop := g_moveCount - 1 - g_move50;
  if Stop < 0 then Stop := 0;
  while i >= Stop do
  begin
    if g_repMoveStack[i] = g_hashKeyLow then
      Exit(True);
    Dec(i, 2);
  end;
  Result := False;
end;

function GenerateMove(SFrom, STo: integer): integer; inline;
begin
  Result := SFrom or (STo shl 8);
end;

function GenerateMove2(SFrom, STo, Flags: integer): integer; inline;
begin
  Result := SFrom or ((STo shl 8) or Flags);
end;

procedure MovePawnTo(var MoveStack: TIntArray; Start, Square: integer);
var
  Row: integer;
begin
  Row := Square and 240;
  if (Row = 144) or (Row = 32) then
  begin
    AppendInt(MoveStack, GenerateMove2(Start, Square, moveflagPromotion or
      moveflagPromoteQueen));
    AppendInt(MoveStack, GenerateMove2(Start, Square, moveflagPromotion or
      moveflagPromoteKnight));
    AppendInt(MoveStack, GenerateMove2(Start, Square, moveflagPromotion or
      moveflagPromoteBishop));
    AppendInt(MoveStack, GenerateMove2(Start, Square, moveflagPromotion));
  end
  else
    AppendInt(MoveStack, GenerateMove2(Start, Square, 0));
end;

procedure GeneratePawnMoves(var MoveStack: TIntArray; SFrom: integer);
var
  Piece, Color, IncVal, STo: integer;
begin
  Piece := g_board[SFrom];
  Color := Piece and colorWhite;
  IncVal := IIf(Color = colorWhite, -16, 16);
  STo := SFrom + IncVal;
  if g_board[STo] = 0 then
  begin
    MovePawnTo(MoveStack, SFrom, STo);
    if (((SFrom and 240) = 48) and (Color <> colorWhite)) or
      (((SFrom and 240) = 128) and (Color = colorWhite)) then
    begin
      STo := STo + IncVal;
      if g_board[STo] = 0 then
        AppendInt(MoveStack, GenerateMove(SFrom, STo));
    end;
  end;
end;

procedure MSt(var MoveStack: TIntArray; Usage, SFrom, Dt, Enemy: integer);
var
  STo: integer;
begin
  STo := SFrom + Dt;
  if Usage = 1 then
  begin
    if ((Enemy = 0) and (g_board[STo] = 0)) or ((Enemy <> 0) and
      ((g_board[STo] and Enemy) > 0)) then
      AppendInt(MoveStack, GenerateMove(SFrom, STo));
  end
  else if Usage = 2 then
  begin
    while g_board[STo] = 0 do
    begin
      AppendInt(MoveStack, GenerateMove(SFrom, STo));
      STo := STo + Dt;
    end;
  end
  else if Usage = 3 then
  begin
    while g_board[STo] = 0 do
      STo := STo + Dt;
    if (g_board[STo] and Enemy) > 0 then
      AppendInt(MoveStack, GenerateMove(SFrom, STo));
  end;
end;

procedure GenerateAllMoves(var MoveStack: TIntArray);
var
  SFrom, PieceIdx, CastleRights: integer;
begin
  PieceIdx := (g_toMove or 1) shl 4;
  SFrom := g_pieceList[PieceIdx];
  Inc(PieceIdx);
  while SFrom <> 0 do
  begin
    GeneratePawnMoves(MoveStack, SFrom);
    SFrom := g_pieceList[PieceIdx];
    Inc(PieceIdx);
  end;
  PieceIdx := (g_toMove or 2) shl 4;
  SFrom := g_pieceList[PieceIdx];
  Inc(PieceIdx);
  while SFrom <> 0 do
  begin
    MSt(MoveStack, 1, SFrom, 31, 0);
    MSt(MoveStack, 1, SFrom, 33, 0);
    MSt(MoveStack, 1, SFrom, 14, 0);
    MSt(MoveStack, 1, SFrom, -14, 0);
    MSt(MoveStack, 1, SFrom, -31, 0);
    MSt(MoveStack, 1, SFrom, -33, 0);
    MSt(MoveStack, 1, SFrom, 18, 0);
    MSt(MoveStack, 1, SFrom, -18, 0);
    SFrom := g_pieceList[PieceIdx];
    Inc(PieceIdx);
  end;
  PieceIdx := (g_toMove or 3) shl 4;
  SFrom := g_pieceList[PieceIdx];
  Inc(PieceIdx);
  while SFrom <> 0 do
  begin
    MSt(MoveStack, 2, SFrom, -15, 0);
    MSt(MoveStack, 2, SFrom, -17, 0);
    MSt(MoveStack, 2, SFrom, 15, 0);
    MSt(MoveStack, 2, SFrom, 17, 0);
    SFrom := g_pieceList[PieceIdx];
    Inc(PieceIdx);
  end;
  PieceIdx := (g_toMove or 4) shl 4;
  SFrom := g_pieceList[PieceIdx];
  Inc(PieceIdx);
  while SFrom <> 0 do
  begin
    MSt(MoveStack, 2, SFrom, -1, 0);
    MSt(MoveStack, 2, SFrom, 1, 0);
    MSt(MoveStack, 2, SFrom, 16, 0);
    MSt(MoveStack, 2, SFrom, -16, 0);
    SFrom := g_pieceList[PieceIdx];
    Inc(PieceIdx);
  end;
  PieceIdx := (g_toMove or 5) shl 4;
  SFrom := g_pieceList[PieceIdx];
  Inc(PieceIdx);
  while SFrom <> 0 do
  begin
    MSt(MoveStack, 2, SFrom, -15, 0);
    MSt(MoveStack, 2, SFrom, -17, 0);
    MSt(MoveStack, 2, SFrom, 15, 0);
    MSt(MoveStack, 2, SFrom, 17, 0);
    MSt(MoveStack, 2, SFrom, -1, 0);
    MSt(MoveStack, 2, SFrom, 1, 0);
    MSt(MoveStack, 2, SFrom, 16, 0);
    MSt(MoveStack, 2, SFrom, -16, 0);
    SFrom := g_pieceList[PieceIdx];
    Inc(PieceIdx);
  end;
  PieceIdx := (g_toMove or 6) shl 4;
  SFrom := g_pieceList[PieceIdx];
  MSt(MoveStack, 1, SFrom, -15, 0);
  MSt(MoveStack, 1, SFrom, -17, 0);
  MSt(MoveStack, 1, SFrom, 15, 0);
  MSt(MoveStack, 1, SFrom, 17, 0);
  MSt(MoveStack, 1, SFrom, -1, 0);
  MSt(MoveStack, 1, SFrom, 1, 0);
  MSt(MoveStack, 1, SFrom, -16, 0);
  MSt(MoveStack, 1, SFrom, 16, 0);
  if not g_inCheck then
  begin
    CastleRights := g_castleRights;
    if g_toMove = 0 then
      CastleRights := CastleRights shr 2;
    if (CastleRights and 1) > 0 then
    begin
      if (g_board[SFrom + 1] = pieceEmpty) and (g_board[SFrom + 2] = pieceEmpty) then
        AppendInt(MoveStack, GenerateMove2(SFrom, SFrom + 2, moveflagCastleKing));
    end;
    if (CastleRights and 2) > 0 then
    begin
      if (g_board[SFrom - 1] = pieceEmpty) and (g_board[SFrom - 2] = pieceEmpty) and
        (g_board[SFrom - 3] = pieceEmpty) then
        AppendInt(MoveStack, GenerateMove2(SFrom, SFrom - 2, moveflagCastleQueen));
    end;
  end;
end;

procedure GenerateCaptureMoves(var MoveStack: TIntArray);
var
  SFrom, STo, PieceIdx, Pawn, IncVal, Enemy: integer;
begin
  IncVal := IIf(g_toMove = 8, -16, 16);
  Enemy := IIf(g_toMove = 8, 16, 8);
  PieceIdx := (g_toMove or 1) shl 4;
  SFrom := g_pieceList[PieceIdx];
  Inc(PieceIdx);
  while SFrom <> 0 do
  begin
    STo := SFrom + IncVal - 1;
    if (g_board[STo] and Enemy) > 0 then
      MovePawnTo(MoveStack, SFrom, STo);
    STo := SFrom + IncVal + 1;
    if (g_board[STo] and Enemy) > 0 then
      MovePawnTo(MoveStack, SFrom, STo);
    SFrom := g_pieceList[PieceIdx];
    Inc(PieceIdx);
  end;
  if g_enPassentSquare <> -1 then
  begin
    IncVal := IIf(g_toMove = colorWhite, -16, 16);
    Pawn := g_toMove or piecePawn;
    SFrom := g_enPassentSquare - (IncVal + 1);
    if (g_board[SFrom] and 15) = Pawn then
      AppendInt(MoveStack, GenerateMove2(SFrom, g_enPassentSquare, moveflagEPC));
    SFrom := g_enPassentSquare - (IncVal - 1);
    if (g_board[SFrom] and 15) = Pawn then
      AppendInt(MoveStack, GenerateMove2(SFrom, g_enPassentSquare, moveflagEPC));
  end;
  PieceIdx := (g_toMove or 2) shl 4;
  SFrom := g_pieceList[PieceIdx];
  Inc(PieceIdx);
  while SFrom <> 0 do
  begin
    MSt(MoveStack, 1, SFrom, 31, Enemy);
    MSt(MoveStack, 1, SFrom, 33, Enemy);
    MSt(MoveStack, 1, SFrom, 14, Enemy);
    MSt(MoveStack, 1, SFrom, -14, Enemy);
    MSt(MoveStack, 1, SFrom, -31, Enemy);
    MSt(MoveStack, 1, SFrom, -33, Enemy);
    MSt(MoveStack, 1, SFrom, 18, Enemy);
    MSt(MoveStack, 1, SFrom, -18, Enemy);
    SFrom := g_pieceList[PieceIdx];
    Inc(PieceIdx);
  end;
  PieceIdx := (g_toMove or 3) shl 4;
  SFrom := g_pieceList[PieceIdx];
  Inc(PieceIdx);
  while SFrom <> 0 do
  begin
    MSt(MoveStack, 3, SFrom, -15, Enemy);
    MSt(MoveStack, 3, SFrom, -17, Enemy);
    MSt(MoveStack, 3, SFrom, 15, Enemy);
    MSt(MoveStack, 3, SFrom, 17, Enemy);
    SFrom := g_pieceList[PieceIdx];
    Inc(PieceIdx);
  end;
  PieceIdx := (g_toMove or 4) shl 4;
  SFrom := g_pieceList[PieceIdx];
  Inc(PieceIdx);
  while SFrom <> 0 do
  begin
    MSt(MoveStack, 3, SFrom, -1, Enemy);
    MSt(MoveStack, 3, SFrom, 1, Enemy);
    MSt(MoveStack, 3, SFrom, -16, Enemy);
    MSt(MoveStack, 3, SFrom, 16, Enemy);
    SFrom := g_pieceList[PieceIdx];
    Inc(PieceIdx);
  end;
  PieceIdx := (g_toMove or 5) shl 4;
  SFrom := g_pieceList[PieceIdx];
  Inc(PieceIdx);
  while SFrom <> 0 do
  begin
    MSt(MoveStack, 3, SFrom, -15, Enemy);
    MSt(MoveStack, 3, SFrom, -17, Enemy);
    MSt(MoveStack, 3, SFrom, 15, Enemy);
    MSt(MoveStack, 3, SFrom, 17, Enemy);
    MSt(MoveStack, 3, SFrom, -1, Enemy);
    MSt(MoveStack, 3, SFrom, 1, Enemy);
    MSt(MoveStack, 3, SFrom, -16, Enemy);
    MSt(MoveStack, 3, SFrom, 16, Enemy);
    SFrom := g_pieceList[PieceIdx];
    Inc(PieceIdx);
  end;
  PieceIdx := (g_toMove or 6) shl 4;
  SFrom := g_pieceList[PieceIdx];
  MSt(MoveStack, 1, SFrom, -15, Enemy);
  MSt(MoveStack, 1, SFrom, -17, Enemy);
  MSt(MoveStack, 1, SFrom, 15, Enemy);
  MSt(MoveStack, 1, SFrom, 17, Enemy);
  MSt(MoveStack, 1, SFrom, -1, Enemy);
  MSt(MoveStack, 1, SFrom, 1, Enemy);
  MSt(MoveStack, 1, SFrom, -16, Enemy);
  MSt(MoveStack, 1, SFrom, 16, Enemy);
end;

function IsSquareOnPieceLine(Target, SFrom: integer): boolean; inline;
var
  Index, Piece: integer;
begin
  Index := SFrom - Target + 128;
  Piece := g_board[SFrom];
  Result := (g_vectorDelta[Index][(Piece shr 3) and 1] and (1 shl (Piece and 7))) > 0;
end;

procedure SeeAddXrayAttack(Target, Square, Sus: integer;
  var UsAttacks, ThemAttacks: TIntArray);
var
  Index, Delta: integer;
begin
  Index := Square - Target + 128;
  Delta := -g_vectdelta[Index];
  if Delta = 0 then Exit;
  Square := Square + Delta;
  while g_board[Square] = 0 do
    Square := Square + Delta;
  if ((g_board[Square] and 24) > 0) and IsSquareOnPieceLine(Target, Square) then
  begin
    if (g_board[Square] and 8) = Sus then
      AppendInt(UsAttacks, Square)
    else
      AppendInt(ThemAttacks, Square);
  end;
end;

procedure SeeAddKnightAttacks(Target, Sus: integer; var Attacks: TIntArray);
var
  PieceIdx, AttackerSq: integer;
begin
  PieceIdx := (Sus or pieceKnight) shl 4;
  AttackerSq := g_pieceList[PieceIdx];
  Inc(PieceIdx);
  while AttackerSq <> 0 do
  begin
    if IsSquareOnPieceLine(Target, AttackerSq) then
      AppendInt(Attacks, AttackerSq);
    AttackerSq := g_pieceList[PieceIdx];
    Inc(PieceIdx);
  end;
end;

function SeeAddSliderAttacks(Target, Sus: integer; var Attacks: TIntArray;
  PieceType: integer): boolean;
var
  PieceIdx, AttackerSq: integer;
begin
  Result := False;
  PieceIdx := (Sus or PieceType) shl 4;
  AttackerSq := g_pieceList[PieceIdx];
  Inc(PieceIdx);
  while AttackerSq <> 0 do
  begin
    if IsSquareAttackableFrom(Target, AttackerSq) then
    begin
      AppendInt(Attacks, AttackerSq);
      Result := True;
    end;
    AttackerSq := g_pieceList[PieceIdx];
    Inc(PieceIdx);
  end;
end;

function See(Move: integer): boolean;
var
  SFrom, STo, FromPiece, Sus, SThem, FromValue, ToValue, SeeValue,
  IncVal, CaptureDeficit: integer;
  PieceType, PieceValue, i, CapturingPieceSquare, CapturingPieceValue,
  CapturingPieceIndex: integer;
  ThemAttacks, UsAttacks: TIntArray;
begin
  SFrom := Move and 255;
  STo := (Move shr 8) and 255;
  FromPiece := g_board[SFrom];
  Sus := IIf((FromPiece and colorWhite) > 0, colorWhite, 0);
  SThem := 8 - Sus;
  FromValue := g_seeValues[FromPiece and 15];
  ToValue := g_seeValues[g_board[STo] and 15];
  SeeValue := ToValue - FromValue;
  IncVal := IIf((FromPiece and colorWhite) > 0, -16, 16);
  CaptureDeficit := FromValue - ToValue;
  if FromValue <= ToValue then Exit(True);
  if (Move shr 16) > 0 then Exit(True);
  if ((g_board[STo + IncVal + 1] and 15) = (piecePawn or SThem)) or
    ((g_board[STo + IncVal - 1] and 15) = (piecePawn or SThem)) then
    Exit(False);
  SetLength(ThemAttacks, 0);
  SetLength(UsAttacks, 0);
  SeeAddKnightAttacks(STo, SThem, ThemAttacks);
  if (Length(ThemAttacks) <> 0) and (CaptureDeficit > g_seeValues[pieceKnight]) then
    Exit(False);
  g_board[SFrom] := 0;
  for PieceType := pieceBishop to pieceQueen do
  begin
    if SeeAddSliderAttacks(STo, SThem, ThemAttacks, PieceType) then
    begin
      if CaptureDeficit > g_seeValues[PieceType] then
      begin
        g_board[SFrom] := FromPiece;
        Exit(False);
      end;
    end;
  end;
  if ((g_board[STo - IncVal + 1] and 15) = (piecePawn or Sus)) or
    ((g_board[STo - IncVal - 1] and 15) = (piecePawn or Sus)) then
  begin
    g_board[SFrom] := FromPiece;
    Exit(True);
  end;
  SeeAddSliderAttacks(STo, SThem, ThemAttacks, pieceKing);
  SeeAddKnightAttacks(STo, Sus, UsAttacks);
  for PieceType := pieceBishop to pieceKing do
    SeeAddSliderAttacks(STo, Sus, UsAttacks, PieceType);
  g_board[SFrom] := FromPiece;
  while True do
  begin
    CapturingPieceValue := 1000;
    CapturingPieceIndex := -1;
    for i := 0 to Length(ThemAttacks) - 1 do
    begin
      if ThemAttacks[i] <> 0 then
      begin
        PieceValue := g_seeValues[g_board[ThemAttacks[i]] and 7];
        if PieceValue < CapturingPieceValue then
        begin
          CapturingPieceValue := PieceValue;
          CapturingPieceIndex := i;
        end;
      end;
    end;
    if CapturingPieceIndex = -1 then Exit(True);
    SeeValue := SeeValue + CapturingPieceValue;
    if SeeValue < 0 then Exit(False);
    CapturingPieceSquare := ThemAttacks[CapturingPieceIndex];
    ThemAttacks[CapturingPieceIndex] := 0;
    SeeAddXrayAttack(STo, CapturingPieceSquare, Sus, UsAttacks, ThemAttacks);
    CapturingPieceValue := 1000;
    CapturingPieceIndex := -1;
    for i := 0 to Length(UsAttacks) - 1 do
    begin
      if UsAttacks[i] <> 0 then
      begin
        PieceValue := g_seeValues[g_board[UsAttacks[i]] and 7];
        if PieceValue < CapturingPieceValue then
        begin
          CapturingPieceValue := PieceValue;
          CapturingPieceIndex := i;
        end;
      end;
    end;
    if CapturingPieceIndex = -1 then Exit(False);
    SeeValue := SeeValue - CapturingPieceValue;
    if SeeValue >= 0 then Exit(True);
    CapturingPieceSquare := UsAttacks[CapturingPieceIndex];
    UsAttacks[CapturingPieceIndex] := 0;
    SeeAddXrayAttack(STo, CapturingPieceSquare, Sus, UsAttacks, ThemAttacks);
  end;
end;

function ScoreMove(Move: integer): integer;
var
  MoveTo, Captured, Piece, PieceType: integer;
begin
  MoveTo := (Move shr 8) and 255;
  Captured := g_board[MoveTo] and 7;
  Piece := g_board[Move and 255];
  PieceType := Piece and 7;
  if Captured <> 0 then
    Result := (Captured shl 5) - PieceType
  else
    Result := historyTable[Piece and 15][MoveTo];
end;

procedure InitMovePicker(var mp: TMovePicker;
  pHashMove, pDepth, pKiller1, pKiller2: integer);
begin
  mp.HashMove := pHashMove;
  mp.Depth := pDepth;
  mp.Killer1 := pKiller1;
  mp.Killer2 := pKiller2;
  SetLength(mp.Moves, 0);
  SetLength(mp.LosingCaptures, 0);
  mp.MCount := 0;
  mp.AtMove := -1;
  SetLength(mp.MScores, 0);
  mp.Stage := 0;
end;

function MPNextMove(var mp: TMovePicker): integer;
var
  i, j, Captured, PieceType, BestMove, TmpMove, TmpScore, CandidateMove: integer;
begin
  Inc(mp.AtMove);
  if mp.AtMove = mp.MCount then
  begin
    Inc(mp.Stage);
    if mp.Stage = 1 then
    begin
      if (mp.HashMove <> 0) and IsHashMoveValid(mp.HashMove) then
      begin
        AppendInt(mp.Moves, mp.HashMove);
        mp.MCount := 1;
      end;
      if mp.MCount <> 1 then
      begin
        mp.HashMove := 0;
        Inc(mp.Stage);
      end;
    end;
    if mp.Stage = 2 then
    begin
      GenerateCaptureMoves(mp.Moves);
      mp.MCount := Length(mp.Moves);
      SetLength(mp.MScores, mp.MCount);
      for i := mp.AtMove to mp.MCount - 1 do
      begin
        Captured := g_board[(mp.Moves[i] shr 8) and 255] and 7;
        PieceType := g_board[mp.Moves[i] and 255] and 7;
        mp.MScores[i] := (Captured shl 5) - PieceType;
      end;
      if mp.AtMove = mp.MCount then
        Inc(mp.Stage);
    end;
    if mp.Stage = 3 then
    begin
      if IsHashMoveValid(mp.Killer1) and (mp.Killer1 <> mp.HashMove) then
      begin
        AppendInt(mp.Moves, mp.Killer1);
        mp.MCount := Length(mp.Moves);
      end
      else
      begin
        mp.Killer1 := 0;
        Inc(mp.Stage);
      end;
    end;
    if mp.Stage = 4 then
    begin
      if IsHashMoveValid(mp.Killer2) and (mp.Killer2 <> mp.HashMove) then
      begin
        AppendInt(mp.Moves, mp.Killer2);
        mp.MCount := Length(mp.Moves);
      end
      else
      begin
        mp.Killer2 := 0;
        Inc(mp.Stage);
      end;
    end;
    if mp.Stage = 5 then
    begin
      GenerateAllMoves(mp.Moves);
      mp.MCount := Length(mp.Moves);
      SetLength(mp.MScores, mp.MCount);
      for i := mp.AtMove to mp.MCount - 1 do
        mp.MScores[i] := ScoreMove(mp.Moves[i]);
      if mp.AtMove = mp.MCount then
        Inc(mp.Stage);
    end;
    if mp.Stage = 6 then
    begin
      if Length(mp.LosingCaptures) > 0 then
      begin
        for i := 0 to Length(mp.LosingCaptures) - 1 do
          AppendInt(mp.Moves, mp.LosingCaptures[i]);
        SetLength(mp.MScores, Length(mp.Moves));
        for i := mp.AtMove to mp.MCount - 1 do
          mp.MScores[i] := ScoreMove(mp.Moves[i]);
        mp.MCount := Length(mp.Moves);
      end;
      if mp.AtMove = mp.MCount then
        Inc(mp.Stage);
    end;
    if mp.Stage = 7 then
      Exit(0);
  end;
  BestMove := mp.AtMove;
  for j := mp.AtMove + 1 to mp.MCount - 1 do
  begin
    if j >= Length(mp.MScores) then Break;
    if mp.MScores[j] > mp.MScores[BestMove] then
      BestMove := j;
  end;
  if BestMove <> mp.AtMove then
  begin
    TmpMove := mp.Moves[mp.AtMove];
    mp.Moves[mp.AtMove] := mp.Moves[BestMove];
    mp.Moves[BestMove] := TmpMove;
    if BestMove < Length(mp.MScores) then
    begin
      TmpScore := mp.MScores[mp.AtMove];
      mp.MScores[mp.AtMove] := mp.MScores[BestMove];
      mp.MScores[BestMove] := TmpScore;
    end;
  end;
  CandidateMove := mp.Moves[mp.AtMove];
  if ((mp.Stage > 1) and (CandidateMove = mp.HashMove)) or
    ((mp.Stage > 3) and (CandidateMove = mp.Killer1)) or
    ((mp.Stage > 4) and (CandidateMove = mp.Killer2)) then
    Exit(MPNextMove(mp));
  if (mp.Stage = 2) and (not See(CandidateMove)) then
  begin
    AppendInt(mp.LosingCaptures, CandidateMove);
    Exit(MPNextMove(mp));
  end;
  Result := mp.Moves[mp.AtMove];
end;

function ExposesCheck(SFrom, KingPos: integer): boolean;
var
  Index, Delta, PosVal, Piece, BackwardIndex: integer;
begin
  Index := KingPos - SFrom + 128;
  if (g_vectorDelta[Index][0] and (1 shl pieceQueen)) <> 0 then
  begin
    Delta := g_vectdelta[Index];
    PosVal := KingPos + Delta;
    while g_board[PosVal] = 0 do
      PosVal := PosVal + Delta;
    Piece := g_board[PosVal];
    if ((Piece and (g_board[KingPos] xor 24)) and 24) = 0 then
      Exit(False);
    BackwardIndex := PosVal - KingPos + 128;
    Exit((g_vectorDelta[BackwardIndex][(Piece shr 3) and 1] and (1 shl (Piece and 7))) <> 0);
  end;
  Result := False;
end;

function MakeMove(Move: integer): boolean;
var
  SMe, OtherColor, Flags, STo, SFrom, Diff, Captured, Piece, EpcEnd: integer;
  Rook, RookIndex, NewPiece, PawnType, PromoteType, KingPos, TheirKingPos: integer;
  CapturedType, LastPieceSquare, LastPawnSquare: integer;
  suh: TUndoHist;
begin
  SMe := g_toMove shr 3;
  OtherColor := 8 - g_toMove;
  Flags := Move and 16711680; // 0xFF0000
  STo := (Move shr 8) and 255;
  SFrom := Move and 255;
  Diff := STo - SFrom;
  Captured := g_board[STo];
  Piece := g_board[SFrom];
  EpcEnd := STo;
  Inc(g_finCnt);
  if (Flags and moveflagEPC) > 0 then
  begin
    EpcEnd := IIf(SMe > 0, STo + 16, STo - 16);
    Captured := g_board[EpcEnd];
    g_board[EpcEnd] := pieceEmpty;
  end;
  suh.Ep := g_enPassentSquare;
  suh.CastleRights := g_castleRights;
  suh.InCheck := g_inCheck;
  suh.BaseEval := g_baseEval;
  suh.HashKeyLow := g_hashKeyLow;
  suh.HashKeyHigh := g_hashKeyHigh;
  suh.Move50 := g_move50;
  suh.Captured := Captured;
  if g_moveCount >= Length(g_moveUndoStack) then
    SetLength(g_moveUndoStack, g_moveCount + 16);
  g_moveUndoStack[g_moveCount] := suh;
  Inc(g_moveCount);
  g_enPassentSquare := -1;
  if Flags > 0 then
  begin
    if (Flags and moveflagCastleKing) > 0 then
    begin
      if IsSquareAttackable(SFrom + 1, OtherColor) or
        IsSquareAttackable(SFrom + 2, OtherColor) then
      begin
        Dec(g_moveCount);
        Exit(False);
      end;
      Rook := g_board[STo + 1];
      g_hashKeyLow := g_hashKeyLow xor g_zobristLow[STo + 1][Rook and 15];
      g_hashKeyHigh := g_hashKeyHigh xor g_zobristHigh[STo + 1][Rook and 15];
      g_hashKeyLow := g_hashKeyLow xor g_zobristLow[STo - 1][Rook and 15];
      g_hashKeyHigh := g_hashKeyHigh xor g_zobristHigh[STo - 1][Rook and 15];
      g_board[STo - 1] := Rook;
      g_board[STo + 1] := pieceEmpty;
      g_baseEval := g_baseEval - pieceSquareAdj[Rook and 7][IIf(SMe = 0,
        flipTable[STo + 1], STo + 1)];
      g_baseEval := g_baseEval + pieceSquareAdj[Rook and 7][IIf(SMe = 0,
        flipTable[STo - 1], STo - 1)];
      RookIndex := g_pieceIndex[STo + 1];
      g_pieceIndex[STo - 1] := RookIndex;
      g_pieceList[((Rook and 15) shl 4) or RookIndex] := STo - 1;
    end
    else if (Flags and moveflagCastleQueen) > 0 then
    begin
      if IsSquareAttackable(SFrom - 1, OtherColor) or
        IsSquareAttackable(SFrom - 2, OtherColor) then
      begin
        Dec(g_moveCount);
        Exit(False);
      end;
      Rook := g_board[STo - 2];
      g_hashKeyLow := g_hashKeyLow xor g_zobristLow[STo - 2][Rook and 15];
      g_hashKeyHigh := g_hashKeyHigh xor g_zobristHigh[STo - 2][Rook and 15];
      g_hashKeyLow := g_hashKeyLow xor g_zobristLow[STo + 1][Rook and 15];
      g_hashKeyHigh := g_hashKeyHigh xor g_zobristHigh[STo + 1][Rook and 15];
      g_board[STo + 1] := Rook;
      g_board[STo - 2] := pieceEmpty;
      g_baseEval := g_baseEval - pieceSquareAdj[Rook and 7][IIf(SMe = 0,
        flipTable[STo - 2], STo - 2)];
      g_baseEval := g_baseEval + pieceSquareAdj[Rook and 7][IIf(SMe = 0,
        flipTable[STo + 1], STo + 1)];
      RookIndex := g_pieceIndex[STo - 2];
      g_pieceIndex[STo + 1] := RookIndex;
      g_pieceList[((Rook and 15) shl 4) or RookIndex] := STo + 1;
    end;
  end;
  if Captured > 0 then
  begin
    CapturedType := Captured and 15;
    Dec(g_pieceCount[CapturedType]);
    LastPieceSquare := g_pieceList[(CapturedType shl 4) or g_pieceCount[CapturedType]];
    g_pieceIndex[LastPieceSquare] := g_pieceIndex[EpcEnd];
    g_pieceList[(CapturedType shl 4) or g_pieceIndex[LastPieceSquare]] := LastPieceSquare;
    g_pieceList[(CapturedType shl 4) or g_pieceCount[CapturedType]] := 0;
    g_baseEval := g_baseEval + materialTable[Captured and 7];
    g_baseEval := g_baseEval + pieceSquareAdj[Captured and
      7][IIf(SMe > 0, flipTable[EpcEnd], EpcEnd)];
    g_hashKeyLow := g_hashKeyLow xor g_zobristLow[EpcEnd][CapturedType];
    g_hashKeyHigh := g_hashKeyHigh xor g_zobristHigh[EpcEnd][CapturedType];
    g_move50 := 0;
  end
  else if (Piece and 7) = piecePawn then
  begin
    if Diff < 0 then Diff := -Diff;
    if Diff > 16 then
      g_enPassentSquare := IIf(SMe > 0, STo + 16, STo - 16);
    g_move50 := 0;
  end;
  g_hashKeyLow := g_hashKeyLow xor g_zobristLow[SFrom][Piece and 15];
  g_hashKeyHigh := g_hashKeyHigh xor g_zobristHigh[SFrom][Piece and 15];
  g_hashKeyLow := g_hashKeyLow xor g_zobristLow[STo][Piece and 15];
  g_hashKeyHigh := g_hashKeyHigh xor g_zobristHigh[STo][Piece and 15];
  g_hashKeyLow := g_hashKeyLow xor g_zobristBlackLow;
  g_hashKeyHigh := g_hashKeyHigh xor g_zobristBlackHigh;
  g_castleRights := g_castleRights and (g_castleRightsMask[SFrom] and
    g_castleRightsMask[STo]);
  g_baseEval := g_baseEval - pieceSquareAdj[Piece and
    7][IIf(SMe = 0, flipTable[SFrom], SFrom)];
  g_pieceIndex[STo] := g_pieceIndex[SFrom];
  g_pieceList[((Piece and 15) shl 4) or g_pieceIndex[STo]] := STo;
  if (Flags and moveflagPromotion) > 0 then
  begin
    NewPiece := Piece and (not 7);
    if (Flags and moveflagPromoteKnight) > 0 then
      NewPiece := NewPiece or pieceKnight
    else if (Flags and moveflagPromoteQueen) > 0 then
      NewPiece := NewPiece or pieceQueen
    else if (Flags and moveflagPromoteBishop) > 0 then
      NewPiece := NewPiece or pieceBishop
    else
      NewPiece := NewPiece or pieceRook;
    g_hashKeyLow := g_hashKeyLow xor g_zobristLow[STo][Piece and 15];
    g_hashKeyHigh := g_hashKeyHigh xor g_zobristHigh[STo][Piece and 15];
    g_board[STo] := NewPiece;
    g_hashKeyLow := g_hashKeyLow xor g_zobristLow[STo][NewPiece and 15];
    g_hashKeyHigh := g_hashKeyHigh xor g_zobristHigh[STo][NewPiece and 15];
    g_baseEval := g_baseEval + pieceSquareAdj[NewPiece and
      7][IIf(SMe = 0, flipTable[STo], STo)];
    g_baseEval := g_baseEval - materialTable[piecePawn];
    g_baseEval := g_baseEval + materialTable[NewPiece and 7];
    PawnType := Piece and 15;
    PromoteType := NewPiece and 15;
    Dec(g_pieceCount[PawnType]);
    LastPawnSquare := g_pieceList[(PawnType shl 4) or g_pieceCount[PawnType]];
    g_pieceIndex[LastPawnSquare] := g_pieceIndex[STo];
    g_pieceList[(PawnType shl 4) or g_pieceIndex[LastPawnSquare]] := LastPawnSquare;
    g_pieceList[(PawnType shl 4) or g_pieceCount[PawnType]] := 0;
    g_pieceIndex[STo] := g_pieceCount[PromoteType];
    g_pieceList[(PromoteType shl 4) or g_pieceIndex[STo]] := STo;
    Inc(g_pieceCount[PromoteType]);
  end
  else
  begin
    g_board[STo] := g_board[SFrom];
    g_baseEval := g_baseEval + pieceSquareAdj[Piece and
      7][IIf(SMe = 0, flipTable[STo], STo)];
  end;
  g_board[SFrom] := pieceEmpty;
  g_toMove := OtherColor;
  g_baseEval := -g_baseEval;
  if ((Piece and 7) > 0) = ((pieceKing > 0) or g_inCheck) then
  begin
    if IsSquareAttackable(g_pieceList[(pieceKing or (8 - g_toMove)) shl 4], OtherColor) then
    begin
      UnmakeMove(Move);
      Exit(False);
    end;
  end
  else
  begin
    KingPos := g_pieceList[(pieceKing or (8 - g_toMove)) shl 4];
    if ExposesCheck(SFrom, KingPos) then
    begin
      UnmakeMove(Move);
      Exit(False);
    end;
    if EpcEnd <> STo then
    begin
      if ExposesCheck(EpcEnd, KingPos) then
      begin
        UnmakeMove(Move);
        Exit(False);
      end;
    end;
  end;
  g_inCheck := False;
  if Flags <= moveflagEPC then
  begin
    TheirKingPos := g_pieceList[(pieceKing or g_toMove) shl 4];
    g_inCheck := IsSquareAttackableFrom(TheirKingPos, STo);
    if not g_inCheck then
    begin
      g_inCheck := ExposesCheck(SFrom, TheirKingPos);
      if (not g_inCheck) and (EpcEnd <> STo) then
        g_inCheck := ExposesCheck(EpcEnd, TheirKingPos);
    end;
  end
  else
    g_inCheck := IsSquareAttackable(g_pieceList[(pieceKing or g_toMove) shl 4],
      8 - g_toMove);
  if Length(g_repMoveStack) < g_moveCount then
    SetLength(g_repMoveStack, g_moveCount + 16);
  g_repMoveStack[g_moveCount - 1] := g_hashKeyLow;
  Inc(g_move50);
  Result := True;
end;

procedure UnmakeMove(Move: integer);
var
  Flags, Captured, STo, SFrom, Piece, Rook, RookIndex, EpcEnd: integer;
  PawnType, PromoteType, LastPromoteSquare, CaptureType: integer;
begin
  g_toMove := 8 - g_toMove;
  g_baseEval := -g_baseEval;
  Dec(g_moveCount);
  Flags := Move and 16711680; // 0xFF0000
  Captured := g_moveUndoStack[g_moveCount].Captured;
  STo := (Move shr 8) and 255;
  SFrom := Move and 255;
  Piece := g_board[STo];
  g_enPassentSquare := g_moveUndoStack[g_moveCount].Ep;
  g_castleRights := g_moveUndoStack[g_moveCount].CastleRights;
  g_inCheck := g_moveUndoStack[g_moveCount].InCheck;
  g_baseEval := g_moveUndoStack[g_moveCount].BaseEval;
  g_hashKeyLow := g_moveUndoStack[g_moveCount].HashKeyLow;
  g_hashKeyHigh := g_moveUndoStack[g_moveCount].HashKeyHigh;
  g_move50 := g_moveUndoStack[g_moveCount].Move50;
  if Flags > 0 then
  begin
    if (Flags and moveflagCastleKing) > 0 then
    begin
      Rook := g_board[STo - 1];
      g_board[STo + 1] := Rook;
      g_board[STo - 1] := pieceEmpty;
      RookIndex := g_pieceIndex[STo - 1];
      g_pieceIndex[STo + 1] := RookIndex;
      g_pieceList[((Rook and 15) shl 4) or RookIndex] := STo + 1;
    end
    else if (Flags and moveflagCastleQueen) > 0 then
    begin
      Rook := g_board[STo + 1];
      g_board[STo - 2] := Rook;
      g_board[STo + 1] := pieceEmpty;
      RookIndex := g_pieceIndex[STo + 1];
      g_pieceIndex[STo - 2] := RookIndex;
      g_pieceList[((Rook and 15) shl 4) or RookIndex] := STo - 2;
    end;
  end;
  if (Flags and moveflagPromotion) > 0 then
  begin
    Piece := (g_board[STo] and (not 7)) or piecePawn;
    g_board[SFrom] := Piece;
    PawnType := g_board[SFrom] and 15;
    PromoteType := g_board[STo] and 15;
    Dec(g_pieceCount[PromoteType]);
    LastPromoteSquare := g_pieceList[(PromoteType shl 4) or g_pieceCount[PromoteType]];
    g_pieceIndex[LastPromoteSquare] := g_pieceIndex[STo];
    g_pieceList[(PromoteType shl 4) or g_pieceIndex[LastPromoteSquare]] := LastPromoteSquare;
    g_pieceList[(PromoteType shl 4) or g_pieceCount[PromoteType]] := 0;
    g_pieceIndex[STo] := g_pieceCount[PawnType];
    g_pieceList[(PawnType shl 4) or g_pieceIndex[STo]] := STo;
    Inc(g_pieceCount[PawnType]);
  end
  else
    g_board[SFrom] := g_board[STo];
  EpcEnd := STo;
  if (Flags and moveflagEPC) > 0 then
  begin
    if g_toMove = colorWhite then
      EpcEnd := STo + 16
    else
      EpcEnd := STo - 16;
    g_board[STo] := pieceEmpty;
  end;
  g_board[EpcEnd] := Captured;
  g_pieceIndex[SFrom] := g_pieceIndex[STo];
  g_pieceList[((Piece and 15) shl 4) or g_pieceIndex[SFrom]] := SFrom;
  if Captured > 0 then
  begin
    CaptureType := Captured and 15;
    g_pieceIndex[EpcEnd] := g_pieceCount[CaptureType];
    g_pieceList[(CaptureType shl 4) or g_pieceCount[CaptureType]] := EpcEnd;
    Inc(g_pieceCount[CaptureType]);
  end;
end;

function AdjMob(SFrom, Dto, Mob, Enemy: integer): integer; inline;
var
  STo: integer;
begin
  STo := SFrom + Dto;
  Result := Mob;
  while g_board[STo] = 0 do
  begin
    STo := STo + Dto;
    Inc(Result);
  end;
  if (g_board[STo] and Enemy) > 0 then
    Inc(Result);
end;

function Mobility(Color: integer): integer;
var
  SFrom, Mob, PieceIdx, Enemy, MobIdx: integer;
begin
  Result := 0;
  Enemy := IIf(Color = 8, 16, 8);
  MobIdx := IIf(Color = 8, 0, 1);
  Mob := -3;
  PieceIdx := (Color or 2) shl 4;
  SFrom := g_pieceList[PieceIdx];
  Inc(PieceIdx);
  while SFrom <> 0 do
  begin
    Mob := Mob + g_mobUnit[MobIdx][g_board[SFrom + 31]];
    Mob := Mob + g_mobUnit[MobIdx][g_board[SFrom + 33]];
    Mob := Mob + g_mobUnit[MobIdx][g_board[SFrom + 14]];
    Mob := Mob + g_mobUnit[MobIdx][g_board[SFrom - 14]];
    Mob := Mob + g_mobUnit[MobIdx][g_board[SFrom - 31]];
    Mob := Mob + g_mobUnit[MobIdx][g_board[SFrom - 33]];
    Mob := Mob + g_mobUnit[MobIdx][g_board[SFrom + 18]];
    Mob := Mob + g_mobUnit[MobIdx][g_board[SFrom - 18]];
    SFrom := g_pieceList[PieceIdx];
    Inc(PieceIdx);
  end;
  Result := Result + (65 * Mob);
  Mob := -4;
  PieceIdx := (Color or 3) shl 4;
  SFrom := g_pieceList[PieceIdx];
  Inc(PieceIdx);
  while SFrom <> 0 do
  begin
    Mob := AdjMob(SFrom, -15, Mob, Enemy);
    Mob := AdjMob(SFrom, -17, Mob, Enemy);
    Mob := AdjMob(SFrom, 15, Mob, Enemy);
    Mob := AdjMob(SFrom, 17, Mob, Enemy);
    SFrom := g_pieceList[PieceIdx];
    Inc(PieceIdx);
  end;
  Result := Result + (50 * Mob);
  Mob := -4;
  PieceIdx := (Color or 4) shl 4;
  SFrom := g_pieceList[PieceIdx];
  Inc(PieceIdx);
  while SFrom <> 0 do
  begin
    Mob := AdjMob(SFrom, -1, Mob, Enemy);
    Mob := AdjMob(SFrom, 1, Mob, Enemy);
    Mob := AdjMob(SFrom, -16, Mob, Enemy);
    Mob := AdjMob(SFrom, 16, Mob, Enemy);
    SFrom := g_pieceList[PieceIdx];
    Inc(PieceIdx);
  end;
  Result := Result + (25 * Mob);
  Mob := -2;
  PieceIdx := (Color or 5) shl 4;
  SFrom := g_pieceList[PieceIdx];
  Inc(PieceIdx);
  while SFrom <> 0 do
  begin
    Mob := AdjMob(SFrom, -15, Mob, Enemy);
    Mob := AdjMob(SFrom, -17, Mob, Enemy);
    Mob := AdjMob(SFrom, 15, Mob, Enemy);
    Mob := AdjMob(SFrom, 17, Mob, Enemy);
    Mob := AdjMob(SFrom, -1, Mob, Enemy);
    Mob := AdjMob(SFrom, 1, Mob, Enemy);
    Mob := AdjMob(SFrom, -16, Mob, Enemy);
    Mob := AdjMob(SFrom, 16, Mob, Enemy);
    SFrom := g_pieceList[PieceIdx];
    Inc(PieceIdx);
  end;
  Result := Result + (22 * Mob);
end;

function Evaluate: integer;
var
  CurEval, MobVal, EvalAdjust: integer;
begin
  CurEval := g_baseEval;
  MobVal := Mobility(8) - Mobility(0);
  EvalAdjust := 0;
  if g_pieceList[pieceQueen shl 4] = 0 then
    EvalAdjust := EvalAdjust - pieceSquareAdj[pieceKing]
      [g_pieceList[(colorWhite or pieceKing) shl 4]];
  if g_pieceList[(colorWhite or pieceQueen) shl 4] = 0 then
    EvalAdjust := EvalAdjust + pieceSquareAdj[pieceKing]
      [flipTable[g_pieceList[pieceKing shl 4]]];
  if g_pieceCount[pieceBishop] >= 2 then
    EvalAdjust := EvalAdjust - 500;
  if g_pieceCount[pieceBishop or colorWhite] >= 2 then
    EvalAdjust := EvalAdjust + 500;
  if g_toMove = 0 then
  begin
    CurEval := CurEval - MobVal;
    CurEval := CurEval - EvalAdjust;
  end
  else
  begin
    CurEval := CurEval + MobVal;
    CurEval := CurEval + EvalAdjust;
  end;
  Result := CurEval;
end;

function QSearch(Alpha, Beta, Ply: integer): integer;
var
  RealEval, i, j, Captured, PieceType, BestMove, TmpMove, TmpScore, Value: integer;
  WasInCheck, Checking, Brk: boolean;
  Moves, MoveScores: TIntArray;
begin
  Inc(g_qNodeCount);
  RealEval := IIf(g_inCheck, minEval + 1, Evaluate);
  if RealEval >= Beta then Exit(RealEval);
  if RealEval > Alpha then Alpha := RealEval;
  WasInCheck := g_inCheck;
  SetLength(Moves, 0);
  if WasInCheck then
  begin
    GenerateCaptureMoves(Moves);
    GenerateAllMoves(Moves);
    SetLength(MoveScores, Length(Moves));
    for i := 0 to Length(Moves) - 1 do
      MoveScores[i] := ScoreMove(Moves[i]);
  end
  else
  begin
    GenerateCaptureMoves(Moves);
    SetLength(MoveScores, Length(Moves));
    for i := 0 to Length(Moves) - 1 do
    begin
      Captured := g_board[(Moves[i] shr 8) and 255] and 7;
      PieceType := g_board[Moves[i] and 255] and 7;
      MoveScores[i] := (Captured shl 5) - PieceType;
    end;
  end;
  for i := 0 to Length(Moves) - 1 do
  begin
    BestMove := i;
    for j := Length(Moves) - 1 downto i + 1 do
    begin
      if MoveScores[j] > MoveScores[BestMove] then
        BestMove := j;
    end;
    TmpMove := Moves[i];
    Moves[i] := Moves[BestMove];
    Moves[BestMove] := TmpMove;
    TmpScore := MoveScores[i];
    MoveScores[i] := MoveScores[BestMove];
    MoveScores[BestMove] := TmpScore;
    if (WasInCheck or See(Moves[i])) and MakeMove(Moves[i]) then
    begin
      Value := -QSearch(-Beta, -Alpha, Ply - 1);
      UnmakeMove(Moves[i]);
      if Value > RealEval then
      begin
        if Value >= Beta then Exit(Value);
        if Value > Alpha then Alpha := Value;
        RealEval := Value;
      end;
    end;
  end;
  if (Ply = 0) and (not WasInCheck) then
  begin
    SetLength(Moves, 0);
    GenerateAllMoves(Moves);
    SetLength(MoveScores, Length(Moves));
    for i := 0 to Length(Moves) - 1 do
      MoveScores[i] := ScoreMove(Moves[i]);
    for i := 0 to Length(Moves) - 1 do
    begin
      BestMove := i;
      for j := Length(Moves) - 1 downto i + 1 do
      begin
        if MoveScores[j] > MoveScores[BestMove] then
          BestMove := j;
      end;
      TmpMove := Moves[i];
      Moves[i] := Moves[BestMove];
      Moves[BestMove] := TmpMove;
      TmpScore := MoveScores[i];
      MoveScores[i] := MoveScores[BestMove];
      MoveScores[BestMove] := TmpScore;
      Brk := False;
      if not MakeMove(Moves[i]) then
        Brk := True
      else
      begin
        Checking := g_inCheck;
        UnmakeMove(Moves[i]);
        if (not Checking) or (not See(Moves[i])) then
          Brk := True;
      end;
      if not Brk then
      begin
        MakeMove(Moves[i]);
        Value := -QSearch(-Beta, -Alpha, Ply - 1);
        UnmakeMove(Moves[i]);
        if Value > RealEval then
        begin
          if Value >= Beta then Exit(Value);
          if Value > Alpha then Alpha := Value;
          RealEval := Value;
        end;
      end;
    end;
  end;
  Result := RealEval;
end;

function AllCutNode(Ply, Depth, Beta: integer; AllowNull: boolean): integer;
var
  HashMove, HashValue, RazorMargin, RazorBeta, v, r, Value, RealEval: integer;
  CurrentMove, PlyToSearch, Reduced, HistTo, HistPiece, h: integer;
  HashNode: THashEntry;
  MoveMade, DoFullSearch: boolean;
  mp: TMovePicker;
begin
  if Ply <= 0 then
    Exit(QSearch(Beta - 1, Beta, 0));
  if ((GetTickCount64 - g_startTime) / 1000.0) > g_timeout then
  begin
    g_searchValid := False;
    Exit(Beta - 1);
  end;
  if g_finCnt > g_maxfinCnt then
  begin
    g_searchValid := False;
    Exit(Beta - 1);
  end;
  Inc(g_nodeCount);
  if IsRepDraw then Exit(0);
  if (minEval + Depth) >= Beta then Exit(Beta);
  if (maxEval - (Depth + 1)) < Beta then Exit(Beta - 1);
  HashMove := 0;
  HashNode := g_hashTable[g_hashKeyLow and g_hashMask];
  if HashNode.Valid and (HashNode.Lock = g_hashKeyHigh) then
  begin
    HashMove := HashNode.BestMove;
    if HashNode.HashDepth >= Ply then
    begin
      HashValue := HashNode.Value;
      if HashValue >= maxMateBuffer then
        HashValue := HashValue - Depth
      else if HashValue <= minMateBuffer then
        HashValue := HashValue + Depth;
      if HashNode.Flags = hashflagExact then Exit(HashValue);
      if (HashNode.Flags = hashflagAlpha) and (HashValue < Beta) then Exit(HashValue);
      if (HashNode.Flags = hashflagBeta) and (HashValue >= Beta) then Exit(HashValue);
    end;
  end;
  RazorMargin := 2500 + 200 * Ply;
  if (not g_inCheck) and AllowNull and (Beta > minMateBuffer) and
    (Beta < maxMateBuffer) then
  begin
    if (HashMove = 0) and (Ply < 4) then
    begin
      if g_baseEval < (Beta - RazorMargin) then
      begin
        RazorBeta := Beta - RazorMargin;
        v := QSearch(RazorBeta - 1, RazorBeta, 0);
        if v < RazorBeta then Exit(v);
      end;
    end;
    if (Ply > 1) and (g_baseEval >= Beta - IIf(Ply >= 4, 2500, 0)) and
      ((g_pieceCount[pieceBishop or g_toMove] <> 0) or
      (g_pieceCount[pieceKnight or g_toMove] <> 0) or
      (g_pieceCount[pieceRook or g_toMove] <> 0) or
      (g_pieceCount[pieceQueen or g_toMove] <> 0)) then
    begin
      r := 3 + IIf(Ply >= 5, 1, Ply div 4);
      if (g_baseEval - Beta) > 1500 then
        Inc(r);
      g_toMove := 8 - g_toMove;
      g_baseEval := -g_baseEval;
      g_hashKeyLow := g_hashKeyLow xor g_zobristBlackLow;
      g_hashKeyHigh := g_hashKeyHigh xor g_zobristBlackHigh;
      Value := -AllCutNode(Ply - r, Depth + 1, -(Beta - 1), False);
      g_hashKeyLow := g_hashKeyLow xor g_zobristBlackLow;
      g_hashKeyHigh := g_hashKeyHigh xor g_zobristBlackHigh;
      g_toMove := 8 - g_toMove;
      g_baseEval := -g_baseEval;
      if Value >= Beta then Exit(Beta);
    end;
  end;
  MoveMade := False;
  RealEval := minEval;
  InitMovePicker(mp, HashMove, Depth, g_killers[Depth][0], g_killers[Depth][1]);
  while True do
  begin
    CurrentMove := MPNextMove(mp);
    if CurrentMove = 0 then Break;
    PlyToSearch := Ply - 1;
    if MakeMove(CurrentMove) then
    begin
      DoFullSearch := True;
      if g_inCheck then
        Inc(PlyToSearch)
      else
      begin
        if (mp.Stage = 5) and (mp.AtMove > 5) and (Ply >= 3) then
        begin
          Reduced := PlyToSearch - IIf(mp.AtMove > 14, 2, 1);
          Value := -AllCutNode(Reduced, Depth + 1, -(Beta - 1), True);
          DoFullSearch := (Value >= Beta);
        end;
      end;
      if DoFullSearch then
        Value := -AllCutNode(PlyToSearch, Depth + 1, -(Beta - 1), True);
      MoveMade := True;
      UnmakeMove(CurrentMove);
      if not g_searchValid then
        Exit(Beta - 1);
      if Value > RealEval then
      begin
        if Value >= Beta then
        begin
          HistTo := (CurrentMove shr 8) and 255;
          if g_board[HistTo] = 0 then
          begin
            HistPiece := g_board[CurrentMove and 255] and 15;
            h := historyTable[HistPiece][HistTo] + (Ply * Ply);
            if h > 32767 then h := h shr 1;
            historyTable[HistPiece][HistTo] := h;
            if g_killers[Depth][0] <> CurrentMove then
            begin
              g_killers[Depth][1] := g_killers[Depth][0];
              g_killers[Depth][0] := CurrentMove;
            end;
          end;
          StoreHash(Value, hashflagBeta, Ply, CurrentMove, Depth);
          Exit(Value);
        end;
        RealEval := Value;
        HashMove := CurrentMove;
      end;
    end;
  end;
  if not MoveMade then
  begin
    if g_inCheck then
      Exit(minEval + Depth)
    else
      Exit(0);
  end;
  StoreHash(RealEval, hashflagAlpha, Ply, HashMove, Depth);
  Result := RealEval;
end;

function AlphaBeta(Ply, Depth, Alpha, Beta: integer): integer;
var
  MoveMade, InCheck: boolean;
  RealEval, OldAlpha, HashMove, HashFlag, CurrentMove, Value: integer;
  HistTo, HistPiece, PlyToSearch, h: integer;
  HashNode: THashEntry;
  mp: TMovePicker;
begin
  if Ply <= 0 then
    Exit(QSearch(Alpha, Beta, 0));
  Inc(g_nodeCount);
  if (Depth > 0) and IsRepDraw then
    Exit(0);
  Alpha := IIf(Alpha < minEval + Depth, Alpha, minEval + Depth);
  Beta := IIf(Beta > maxEval - (Depth + 1), Beta, maxEval - (Depth + 1));
  if Alpha >= Beta then Exit(Alpha);
  OldAlpha := Alpha;
  HashMove := 0;
  HashFlag := hashflagAlpha;
  HashNode := g_hashTable[g_hashKeyLow and g_hashMask];
  if HashNode.Valid and (HashNode.Lock = g_hashKeyHigh) then
    HashMove := HashNode.BestMove;
  InCheck := g_inCheck;
  MoveMade := False;
  RealEval := minEval;
  InitMovePicker(mp, HashMove, Depth, g_killers[Depth][0], g_killers[Depth][1]);
  while True do
  begin
    CurrentMove := MPNextMove(mp);
    if CurrentMove = 0 then Break;
    PlyToSearch := Ply - 1;
    if MakeMove(CurrentMove) then
    begin
      if g_inCheck then
        Inc(PlyToSearch);
      if MoveMade then
      begin
        Value := -AllCutNode(PlyToSearch, Depth + 1, -Alpha, True);
        if Value > Alpha then
          Value := -AlphaBeta(PlyToSearch, Depth + 1, -Beta, -Alpha);
      end
      else
        Value := -AlphaBeta(PlyToSearch, Depth + 1, -Beta, -Alpha);
      MoveMade := True;
      UnmakeMove(CurrentMove);
      if not g_searchValid then
        Exit(Alpha);
      if Value > RealEval then
      begin
        if Value >= Beta then
        begin
          HistTo := (CurrentMove shr 8) and 255;
          if g_board[HistTo] = 0 then
          begin
            HistPiece := g_board[CurrentMove and 255] and 15;
            h := historyTable[HistPiece][HistTo] + (Ply * Ply);
            if h > 32767 then h := h shr 1;
            historyTable[HistPiece][HistTo] := h;
            if g_killers[Depth][0] <> CurrentMove then
            begin
              g_killers[Depth][1] := g_killers[Depth][0];
              g_killers[Depth][0] := CurrentMove;
            end;
          end;
          StoreHash(Value, hashflagBeta, Ply, CurrentMove, Depth);
          Exit(Value);
        end;
        if Value > OldAlpha then
        begin
          HashFlag := hashflagExact;
          Alpha := Value;
        end;
        RealEval := Value;
        HashMove := CurrentMove;
      end;
    end;
  end;
  if not MoveMade then
  begin
    if InCheck then
      Exit(minEval + Depth)
    else
      Exit(0);
  end;
  StoreHash(RealEval, HashFlag, Ply, HashMove, Depth);
  Result := RealEval;
end;

function GenerateValidMoves: TIntArray;
var
  AllMoves: TIntArray;
  i: integer;
begin
  SetLength(Result, 0);
  SetLength(AllMoves, 0);
  GenerateCaptureMoves(AllMoves);
  GenerateAllMoves(AllMoves);
  for i := Length(AllMoves) - 1 downto 0 do
  begin
    if MakeMove(AllMoves[i]) then
    begin
      AppendInt(Result, AllMoves[i]);
      UnmakeMove(AllMoves[i]);
    end;
  end;
end;

function GetMoveSAN(Move: integer; ValidMoves: TIntArray): string;
var
  i, SFrom, STo, MoveFrom, MoveTo, PieceType: integer;
  Dupe, RowDiff, ColDiff: boolean;
  PosMoves: TIntArray;
  FMove: string;
begin
  SFrom := Move and 255;
  STo := (Move shr 8) and 255;
  if (Move and moveflagCastleKing) > 0 then Exit('O-O');
  if (Move and moveflagCastleQueen) > 0 then Exit('O-O-O');
  PieceType := g_board[SFrom] and 7;
  Result := Trim(UpCase(PieceCharList[PieceType]));
  Dupe := False;
  RowDiff := True;
  ColDiff := True;
  if Length(ValidMoves) = 0 then
    ValidMoves := GenerateValidMoves;
  for i := 0 to Length(ValidMoves) - 1 do
  begin
    MoveFrom := ValidMoves[i] and 255;
    MoveTo := (ValidMoves[i] shr 8) and 255;
    if (MoveFrom <> SFrom) and (MoveTo = STo) and
      ((g_board[MoveFrom] and 7) = PieceType) then
    begin
      Dupe := True;
      if (MoveFrom and 240) = (SFrom and 240) then RowDiff := False;
      if (MoveFrom and 15) = (SFrom and 15) then ColDiff := False;
    end;
  end;
  FMove := FormatSquare(SFrom);
  if Dupe then
  begin
    if ColDiff then
      Result := Result + FMove[1]
    else if RowDiff then
      Result := Result + FMove[2]
    else
      Result := Result + FMove;
  end
  else if (PieceType = piecePawn) and (g_board[STo] <> 0) then
    Result := Result + FMove[1];
  if (g_board[STo] <> 0) or ((Move and moveflagEPC) > 0) then
    Result := Result + 'x';
  Result := Result + FormatSquare(STo);
  if (Move and moveflagPromotion) > 0 then
  begin
    if (Move and moveflagPromoteBishop) > 0 then
      Result := Result + '=B'
    else if (Move and moveflagPromoteKnight) > 0 then
      Result := Result + '=N'
    else if (Move and moveflagPromoteQueen) > 0 then
      Result := Result + '=Q'
    else
      Result := Result + '=R';
  end;
  MakeMove(Move);
  if g_inCheck then
  begin
    PosMoves := GenerateValidMoves;
    Result := Result + IIfStr(Length(PosMoves) = 0, '#', '+');
  end;
  UnmakeMove(Move);
end;

function FormatMove(Move: integer): string;
begin
  Result := FormatSquare(Move and 255) + FormatSquare((Move shr 8) and 255);
  if (Move and moveflagPromotion) > 0 then
  begin
    if (Move and moveflagPromoteBishop) > 0 then
      Result := Result + 'b'
    else if (Move and moveflagPromoteKnight) > 0 then
      Result := Result + 'n'
    else if (Move and moveflagPromoteQueen) > 0 then
      Result := Result + 'q'
    else
      Result := Result + 'r';
  end;
end;

function GetMoveFromString(const MoveString: string): integer;
var
  Moves: TIntArray;
  i: integer;
begin
  Moves := GenerateValidMoves;
  for i := 0 to Length(Moves) - 1 do
  begin
    if FormatMove(Moves[i]) = MoveString then
      Exit(Moves[i]);
  end;
  Result := 0;
end;

function PVFromHash(Move, Ply: integer): string;
var
  HashNode: THashEntry;
  EmptyMoves: TIntArray;
begin
  Result := '';
  SetLength(EmptyMoves, 0);
  if (Ply <> 0) and (Move <> 0) then
  begin
    Result := ' ' + GetMoveSAN(Move, EmptyMoves);
    if MakeMove(Move) then
    begin
      HashNode := g_hashTable[g_hashKeyLow and g_hashMask];
      if HashNode.Valid and (HashNode.Lock = g_hashKeyHigh) and (HashNode.BestMove <> 0) then
        Result := Result + PVFromHash(HashNode.BestMove, Ply - 1);
      UnmakeMove(Move);
    end;
  end;
end;

function BuildPVMessage(BestMove, Value, Ply: integer): string;
var
  TotalNodes: int64;
begin
  TotalNodes := g_nodeCount + g_qNodeCount;
  Result := 'Ply:' + IntToStr(Ply) + ' Score:' + IntToStr(Value) + ' Nodes:' +
    IntToStr(TotalNodes) + PVFromHash(BestMove, 15);
end;

procedure FinishPlyCallback(BestMove, Value, Ply: integer);
var
  Msg: string;
begin
  if BestMove <> 0 then
  begin
    Msg := BuildPVMessage(BestMove, Value, Ply);
    if Assigned(OnFinishPly) then
      OnFinishPly(BestMove, Value, Ply, Msg)
    else if IsConsole then
      WriteLn(Msg);
  end;
end;

procedure FinishMoveCallback(BestMove, Value, Ply: integer);
var
  MoveStr: string;
begin
  if BestMove <> 0 then
  begin
    MakeMove(BestMove);
    MoveStr := FormatMove(BestMove);
    g_foundmove := BestMove;
    if Assigned(OnFinishMove) then
      OnFinishMove(BestMove, Value, Ply, MoveStr)
    else if IsConsole then
      WriteLn(MoveStr);
  end;
end;

procedure Search(MaxPly: integer);
var
  Alpha, Beta, BestMove, Value, i, Tmp: integer;
begin
  Alpha := minEval;
  Beta := maxEval;
  BestMove := 0;
  Value := 0;
  i := 1;
  g_nodeCount := 0;
  g_qNodeCount := 0;
  g_searchValid := True;
  g_foundmove := 0;
  g_finCnt := 0;
  g_startTime := GetTickCount64;
  while (i <= MaxPly) and g_searchValid do
  begin
    Tmp := AlphaBeta(i, 0, Alpha, Beta);
    if not g_searchValid then
      Break;
    Value := Tmp;
    if (Value > Alpha) and (Value < Beta) then
    begin
      Alpha := Value - 500;
      Beta := Value + 500;
      if Alpha < minEval then Alpha := minEval;
      if Beta > maxEval then Beta := maxEval;
    end
    else if Alpha <> minEval then
    begin
      Alpha := minEval;
      Beta := maxEval;
      Dec(i);
    end;
    if g_hashTable[g_hashKeyLow and g_hashMask].Valid then
      BestMove := g_hashTable[g_hashKeyLow and g_hashMask].BestMove;
    FinishPlyCallback(BestMove, Value, i);
    Inc(i);
  end;
  FinishMoveCallback(BestMove, Value, i - 1);
end;

procedure ZbSetSeed(var Zb: TZobrist; N0: cardinal);
var
  i: integer;
  s: cardinal;
begin
  Zb.Mt[0] := N0;
  for i := 1 to 623 do
  begin
    s := Zb.Mt[i - 1] xor (Zb.Mt[i - 1] shr 26);
    Zb.Mt[i] := cardinal((QWord(1812433253) * ((s and 4294901760) shr 16)) shl
      16) + cardinal(QWord(1812433253) * (s and 65535)) + cardinal(i);
  end;
  Zb.Mti := 624;
end;

function ZbNext(var Zb: TZobrist; Bits: integer): cardinal;
const
  MAG01: array[0..1] of cardinal = (0, 2567483615);
var
  x, y: cardinal;
  k: integer;
begin
  if Zb.Mti >= 624 then
  begin
    for k := 0 to (624 - 397) - 1 do
    begin
      x := (Zb.Mt[k] and 2147483648) or (Zb.Mt[k + 1] and 2147483647);
      Zb.Mt[k] := (Zb.Mt[k + 397] xor (x shr 1)) xor MAG01[x and 1];
    end;
    for k := (624 - 397) to 622 do
    begin
      x := (Zb.Mt[k] and 2147483648) or (Zb.Mt[k + 1] and 2147483647);
      Zb.Mt[k] := (Zb.Mt[k + (397 - 624)] xor (x shr 1)) xor MAG01[x and 1];
    end;
    x := (Zb.Mt[623] and 2147483648) or (Zb.Mt[1] and 2147483647);
    Zb.Mt[623] := (Zb.Mt[396] xor (x shr 1)) xor MAG01[x and 1];
    Zb.Mti := 0;
  end;
  y := Zb.Mt[Zb.Mti];
  Inc(Zb.Mti);
  y := y xor (y shr 11);
  y := y xor ((y shl 7) and 2636928640);
  y := y xor ((y shl 15) and 4022730752);
  y := y xor (y shr 18);
  Result := (y shr (32 - Bits)) and 4294967295;
end;

procedure ResetGame;
var
  i, j, Row, Col, Square, Index, Dir, Target, Flip: integer;
  mt: TZobrist;
  PieceDeltas: array[2..6] of TIntArray;
begin
  SetLength(g_hashTable, g_hashSize);
  FillChar(g_hashTable[0], g_hashSize * SizeOf(THashEntry), 0);
  FillChar(g_killers, SizeOf(g_killers), 0);
  FillChar(historyTable, SizeOf(historyTable), 0);
  FillChar(g_vectorDelta, SizeOf(g_vectorDelta), 0);
  FillChar(g_vectdelta, SizeOf(g_vectdelta), 0);
  ZbSetSeed(mt, 447606797); // 0x1BADF00D
  for i := 0 to 255 do
    for j := 0 to 15 do
    begin
      g_zobristLow[i][j] := ZbNext(mt, 32);
      g_zobristHigh[i][j] := ZbNext(mt, 32);
    end;
  g_zobristBlackLow := ZbNext(mt, 32);
  g_zobristBlackHigh := ZbNext(mt, 32);
  for Row := 0 to 7 do
    for Col := 0 to 7 do
    begin
      Square := MakeSquare(Row, Col);
      flipTable[Square] := MakeSquare(7 - Row, Col);
    end;
  MakeTable(piecePawn, pawnAdj);
  MakeTable(pieceKnight, knightAdj);
  MakeTable(pieceBishop, bishopAdj);
  MakeTable(pieceRook, rookAdj);
  MakeTable(pieceQueen, emptyAdj);
  MakeTable(pieceKing, kingAdj);
  SetLength(PieceDeltas[pieceKnight], 8);
  for i := 0 to 7 do PieceDeltas[pieceKnight][i] := g_knightDeltas[i];
  SetLength(PieceDeltas[pieceBishop], 4);
  for i := 0 to 3 do PieceDeltas[pieceBishop][i] := g_bishopDeltas[i];
  SetLength(PieceDeltas[pieceRook], 4);
  for i := 0 to 3 do PieceDeltas[pieceRook][i] := g_rookDeltas[i];
  SetLength(PieceDeltas[pieceQueen], 8);
  for i := 0 to 7 do PieceDeltas[pieceQueen][i] := g_queenDeltas[i];
  SetLength(PieceDeltas[pieceKing], 8);
  for i := 0 to 7 do PieceDeltas[pieceKing][i] := g_queenDeltas[i];
  Row := 0;
  while Row < 128 do
  begin
    for Col := 0 to 7 do
    begin
      Square := Row or Col;
      Index := Square - (Square - 17) + 128;
      g_vectorDelta[Index][colorWhite shr 3] :=
        g_vectorDelta[Index][colorWhite shr 3] or (1 shl piecePawn);
      Index := Square - (Square - 15) + 128;
      g_vectorDelta[Index][colorWhite shr 3] :=
        g_vectorDelta[Index][colorWhite shr 3] or (1 shl piecePawn);
      Index := Square - (Square + 17) + 128;
      g_vectorDelta[Index][0] := g_vectorDelta[Index][0] or (1 shl piecePawn);
      Index := Square - (Square + 15) + 128;
      g_vectorDelta[Index][0] := g_vectorDelta[Index][0] or (1 shl piecePawn);
      for i := pieceKnight to pieceKing do
      begin
        for Dir := 0 to Length(PieceDeltas[i]) - 1 do
        begin
          Target := Square + PieceDeltas[i][Dir];
          while (Target and 136) = 0 do // 0x88
          begin
            Index := Square - Target + 128;
            g_vectorDelta[Index][colorWhite shr 3] :=
              g_vectorDelta[Index][colorWhite shr 3] or (1 shl i);
            g_vectorDelta[Index][0] := g_vectorDelta[Index][0] or (1 shl i);
            Flip := IIf(Square < Target, 1, -1);
            if (Square and 240) = (Target and 240) then
              g_vectdelta[Index] := Flip * 1
            else if (Square and 15) = (Target and 15) then
              g_vectdelta[Index] := Flip * 16
            else if (Square mod 15) = (Target mod 15) then
              g_vectdelta[Index] := Flip * 15
            else if (Square mod 17) = (Target mod 17) then
              g_vectdelta[Index] := Flip * 17;
            if i = pieceKnight then
            begin
              g_vectdelta[Index] := PieceDeltas[i][Dir];
              Break;
            end;
            if i = pieceKing then
              Break;
            Target := Target + PieceDeltas[i][Dir];
          end;
        end;
      end;
    end;
    Inc(Row, 16);
  end;
end;

procedure InitEngine;
begin
  InitializeEval;
  ResetGame;
  InitializeFromFen('rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1');
end;

procedure AutoGame;
var
  mv, col: integer;
begin
  mv := 0;
  col := -1;
  while True do
  begin
    col := -col;
    if col > 0 then
    begin
      Inc(mv);
      if IsConsole then
        WriteLn('Move: ', mv, '. ');
    end;
    Search(5);
    if g_foundmove = 0 then
      Break;
  end;
end;

initialization
  InitEngine;
end.

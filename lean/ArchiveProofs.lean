/-
  ArchiveProofs -- a Lean 4 model of two routines of archive_engine's `arc_util`:
  `base64_encode/base64_decode` (core/util/src/base64.cc) and `md5` (core/util/src/md5.cc).

  WHAT IS PROVED: statements about this model (bit-vectors of the same widths the C++ uses).
  WHAT IS NOT: that the C++ equals the model. That link is made by tests/md5_base64_test.cc,
  which feeds the real code the inputs of `Vectors.lean` and compares with what the model prints.
  The model of the decode loop is unrolled by hand from the C++ loop.
-/
import Std.Tactic.BVDecide

namespace ArchiveProofs

/-! ## Base64 -/

def alphabet : List Char :=
  "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/".toList

theorem alphabet_len : alphabet.length = 64 := by decide
theorem alphabet_nodup : alphabet.Nodup := by decide

/-- Position of a character in the alphabet: what `build_reverse_table` stores. -/
def rev (c : Char) : Option Nat := alphabet.findIdx? (· == c) |>.filter (· < 64)

/-- The reverse table inverts the alphabet for all 64 symbols. -/
theorem rev_alphabet : ∀ i : Fin 64, rev (alphabet.getD i 'A') = some i := by decide

/-- Encoder: 3 bytes -> 4 six-bit groups, the C++ `n = b0<<16 | b1<<8 | b2`. -/
def pack3 (b0 b1 b2 : BitVec 8) : BitVec 32 :=
  (b0.zeroExtend 32 <<< 16) ||| (b1.zeroExtend 32 <<< 8) ||| b2.zeroExtend 32

/-- Decoder loop for four sextets, unrolled: bits 6,12(emit),10(emit),8(emit). -/
def decode4 (s0 s1 s2 s3 : BitVec 32) : BitVec 8 × BitVec 8 × BitVec 8 :=
  let b1 := (s0 <<< 6) ||| s1                 -- after 2 symbols, bits=12 -> 4
  let o0 := ((b1 >>> 4) &&& 0xFF).truncate 8
  let b2 := (b1 <<< 6) ||| s2                 -- bits=10 -> 2
  let o1 := ((b2 >>> 2) &&& 0xFF).truncate 8
  let b3 := (b2 <<< 6) ||| s3                 -- bits=8 -> 0
  let o2 := (b3 &&& 0xFF).truncate 8
  (o0, o1, o2)

/-- Full block: decode(encode(b0,b1,b2)) = (b0,b1,b2) for every one of the 2^24 triples. -/
theorem base64_block_roundtrip (b0 b1 b2 : BitVec 8) :
    let n := pack3 b0 b1 b2
    let d := decode4 ((n >>> 18) &&& 63) ((n >>> 12) &&& 63) ((n >>> 6) &&& 63) (n &&& 63)
    d.1 = b0 ∧ d.2.1 = b1 ∧ d.2.2 = b2 := by
  simp only [pack3, decode4]
  bv_decide

/-- One trailing byte ("xx=="): two sextets, one output byte. -/
theorem base64_rem1_roundtrip (b0 : BitVec 8) :
    let n : BitVec 32 := b0.zeroExtend 32 <<< 16
    let s0 := (n >>> 18) &&& 63
    let s1 := (n >>> 12) &&& 63
    ((((s0 <<< 6) ||| s1) >>> 4) &&& 0xFF).truncate 8 = b0 := by
  simp only
  bv_decide

/-- Two trailing bytes ("xxx="): three sextets, two output bytes. -/
theorem base64_rem2_roundtrip (b0 b1 : BitVec 8) :
    let n : BitVec 32 := (b0.zeroExtend 32 <<< 16) ||| (b1.zeroExtend 32 <<< 8)
    let s0 := (n >>> 18) &&& 63
    let s1 := (n >>> 12) &&& 63
    let s2 := (n >>> 6) &&& 63
    let c1 := (s0 <<< 6) ||| s1
    let c2 := (c1 <<< 6) ||| s2
    ((c1 >>> 4) &&& 0xFF).truncate 8 = b0 ∧ ((c2 >>> 2) &&& 0xFF).truncate 8 = b1 := by
  simp only
  bv_decide

/-! ## MD5 -/

/-- Message-word index of step i (RFC 1321): the C++ `g`. -/
def g (i : Nat) : Nat :=
  if i < 16 then i
  else if i < 32 then (5 * i + 1) % 16
  else if i < 48 then (3 * i + 5) % 16
  else (7 * i) % 16

/-- Each of the four rounds reads every message word exactly once. -/
theorem g_round_is_permutation :
    ∀ r : Fin 4, (List.range 16).all (fun v =>
      ((List.range 16).filter (fun k => g (16 * r.val + k) == v)).length == 1) = true := by
  decide

/-- Per-round rotation amounts (the C++ `kShift`): 4 values repeated 4 times per round. -/
def shiftAmt (i : Nat) : Nat :=
  let tbl : List (List Nat) := [[7, 12, 17, 22], [5, 9, 14, 20], [4, 11, 16, 23], [6, 10, 15, 21]]
  (tbl.getD (i / 16) []).getD (i % 4) 0

/-- Rotation amounts are in 1..31, so `x << n | x >> (32-n)` never shifts by 32 (no UB in C++). -/
theorem shift_in_range : ∀ i : Fin 64, 0 < shiftAmt i ∧ shiftAmt i < 32 := by decide

/-- The sine table: floor(2^32 * |sin(i+1)|), computed (not typed) so it is independent of the C++. -/
def kTable : Array UInt32 :=
  (Array.range 64).map fun i =>
    (Float.floor (Float.abs (Float.sin (Float.ofNat (i + 1))) * 4294967296.0)).toUInt32

def rotl (x : UInt32) (n : Nat) : UInt32 := (x <<< n.toUInt32) ||| (x >>> (32 - n).toUInt32)

def processBlock (st : Array UInt32) (blk : Array UInt32) : Array UInt32 := Id.run do
  let mut a := st[0]!
  let mut b := st[1]!
  let mut c := st[2]!
  let mut d := st[3]!
  for i in [0:64] do
    let f : UInt32 :=
      if i < 16 then (b &&& c) ||| ((~~~b) &&& d)
      else if i < 32 then (d &&& b) ||| ((~~~d) &&& c)
      else if i < 48 then b ^^^ c ^^^ d
      else c ^^^ (b ||| (~~~d))
    let tmp := d
    d := c
    c := b
    b := b + rotl (a + f + kTable[i]! + blk[g i]!) (shiftAmt i)
    a := tmp
  #[st[0]! + a, st[1]! + b, st[2]! + c, st[3]! + d]

def md5 (msg : ByteArray) : ByteArray := Id.run do
  let len := msg.size
  let mut m := msg.push 0x80
  while m.size % 64 != 56 do m := m.push 0
  let bits : UInt64 := (UInt64.ofNat len) * 8
  for k in [0:8] do m := m.push ((bits >>> (8 * k).toUInt64) &&& 0xFF).toUInt8
  let mut st : Array UInt32 := #[0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476]
  for blkIdx in [0:m.size / 64] do
    let w := (Array.range 16).map fun j =>
      let o := blkIdx * 64 + j * 4
      (m[o]!.toUInt32) ||| (m[o+1]!.toUInt32 <<< 8) ||| (m[o+2]!.toUInt32 <<< 16) ||| (m[o+3]!.toUInt32 <<< 24)
    st := processBlock st w
  let mut out := ByteArray.empty
  for v in st do
    for k in [0:4] do out := out.push ((v >>> (8 * k).toUInt32) &&& 0xFF).toUInt8
  return out

def hex (b : ByteArray) : String :=
  b.foldl (fun s x =>
    let d := "0123456789abcdef".toList
    s.push (d.getD (x.toNat / 16) '0') |>.push (d.getD (x.toNat % 16) '0')) ""


/-! ## base64_decode fast path (core/util/src/base64.cc)

  The shipped decoder takes four valid alphabet characters at a byte boundary and writes three bytes at once. `decode4_fast_path`
  proves that this equals what the original bit-buffer loop emits for the same four digits: from bits = 0, whatever the buffer
  held, the loop emits exactly the bytes v >> 16, (v >> 8) mod 256 and v mod 256 of v = d0 * 2^18 + d1 * 2^12 + d2 * 2^6 + d3
  and returns to bits = 0. NOT PROVED: spaces, '=', invalid characters and the tail (they take the original loop unchanged,
  so no new behaviour arises) and that the C++ equals this model -- tests/md5_base64_test.cc compares the shipped functions
  with a verbatim copy of the old ones on 400,000 random cases.
-/
/-- One step of the original base64_decode loop on a valid digit d (< 64): buffer = buffer*64 + d, bits += 6, and when bits >= 8
    one byte (buffer >> (bits-8)) & 255 is emitted. State: (buffer, bits), the emitted bytes are returned. -/
def step (st : Nat × Nat) (d : Nat) : (Nat × Nat) × List Nat :=
  let buf := st.1 * 64 + d
  let bits := st.2 + 6
  if 8 ≤ bits then ((buf, bits - 8), [(buf / 2 ^ (bits - 8)) % 256]) else ((buf, bits), [])

/-- Four digits from a byte boundary (bits = 0), whatever the buffer held before: exactly three bytes, those of the 24-bit value. -/
theorem decode4_fast_path (buf0 d0 d1 d2 d3 : Nat) (h0 : d0 < 64) (h1 : d1 < 64) (h2 : d2 < 64) (h3 : d3 < 64) :
    let r1 := step (buf0, 0) d0
    let r2 := step r1.1 d1
    let r3 := step r2.1 d2
    let r4 := step r3.1 d3
    r1.2 ++ r2.2 ++ r3.2 ++ r4.2 =
      [(d0 * 2 ^ 18 + d1 * 2 ^ 12 + d2 * 2 ^ 6 + d3) / 2 ^ 16,
       ((d0 * 2 ^ 18 + d1 * 2 ^ 12 + d2 * 2 ^ 6 + d3) / 2 ^ 8) % 256,
       (d0 * 2 ^ 18 + d1 * 2 ^ 12 + d2 * 2 ^ 6 + d3) % 256] ∧
    (r4.1.2 = 0) := by
  simp only [step]
  refine ⟨?_, by simp⟩
  simp
  omega
end ArchiveProofs

#print axioms ArchiveProofs.base64_block_roundtrip
#print axioms ArchiveProofs.base64_rem1_roundtrip
#print axioms ArchiveProofs.base64_rem2_roundtrip
#print axioms ArchiveProofs.g_round_is_permutation

/-- The optimised C++ replaces `g` by a 64-entry table; this is that table. -/
def kIndexTable : List Nat :=
  [0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,
   1,6,11,0,5,10,15,4,9,14,3,8,13,2,7,12,
   5,8,11,14,1,4,7,10,13,0,3,6,9,12,15,2,
   0,7,14,5,12,3,10,1,8,15,6,13,4,11,2,9]
theorem kIndex_eq_g : kIndexTable = (List.range 64).map ArchiveProofs.g := by decide
#print axioms ArchiveProofs.decode4_fast_path

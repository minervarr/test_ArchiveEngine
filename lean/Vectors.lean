import ArchiveProofs
open ArchiveProofs

/-- Deterministic input: byte j of case n is the low byte of an xorshift stream. Same in the C++ test. -/
def inputBytes (n : Nat) : ByteArray := Id.run do
  let mut x : UInt32 := 0x9E3779B9 + n.toUInt32
  let mut out := ByteArray.empty
  for _ in [0:n] do
    x := x ^^^ (x <<< 13)
    x := x ^^^ (x >>> 17)
    x := x ^^^ (x <<< 5)
    out := out.push (x &&& 0xFF).toUInt8
  return out

def b64chars : String := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

def main : IO Unit := do
  -- the sine table must equal the standard RFC 1321 constants (spot-check first/last)
  assert! kTable[0]! == 0xd76aa478 && kTable[63]! == 0xeb86d391
  -- RFC 1321 appendix A.5 vectors, then lengths 0..300 around the padding boundaries
  IO.println s!"{hex (md5 "abc".toUTF8)}"
  for n in [0:301] do
    IO.println s!"{n} {hex (md5 (inputBytes n))}"

{ PasPackageBroker
  Copyright (C) 2026 Tony Stone
  SPDX-License-Identifier: 0BSD (the text is in the file LICENSE) }

unit pcSign;
{$mode objfpc}{$H+}

{ Ed25519 signatures of a catalog site's index.  The site signs the exact
  bytes of the index it sends; this program keeps the site's public key
  and checks every index against it. }

interface

uses SysUtils;

const
  // A public key and a signature, in bytes.
  SiteKeySize = 32;
  SignatureSize = 64;

{ The bytes of a base64 text when it holds exactly Size bytes, else nil.
  Spaces and line ends around it are ignored. }
function DecodeBase64Exact(const Text: string; Size: integer): TBytes;
{ Whether Text is a public key: base64 of 32 bytes. }
function IsSiteKey(const Text: string): boolean;
{ The key as it is kept: base64 without spaces. }
function CleanKey(const Text: string): string;
{ "SHA256:" and the base64 of the SHA-256 of the key's bytes, without
  padding, as ssh shows a key.  '' for a text that is not a key. }
function KeyFingerprint(const Key: string): string;
{ Whether Signature (base64 of 64 bytes) is the Ed25519 signature of Body
  made with the private half of Key.  False for anything malformed. }
function SignatureMatches(const Body, Signature, Key: string): boolean;

implementation

uses base64, fpsha256, ClpEd25519, ClpCryptoLibTypes;

function DecodeBase64Exact(const Text: string; Size: integer): TBytes;
var
  Clean, Decoded: string;
  C: char;
  P: integer;
begin
  Result := nil;
  Clean := Trim(Text);
  for C in Clean do
    if not (C in ['A'..'Z', 'a'..'z', '0'..'9', '+', '/', '=']) then Exit;
  // Base64 of Size bytes is this long, padding included.
  if Length(Clean) <> ((Size + 2) div 3) * 4 then Exit;
  // Padding only at the end, and a text the decoder refuses is no key either.
  P := Pos('=', Clean);
  if (P > 0) and ((P < Length(Clean) - 1) or (Clean[Length(Clean)] <> '=')) then Exit;
  try
    Decoded := DecodeStringBase64(Clean, True);
  except
    on Exception do Exit;
  end;
  if Length(Decoded) <> Size then Exit;
  SetLength(Result, Size);
  Move(Decoded[1], Result[0], Size);
end;

function IsSiteKey(const Text: string): boolean;
begin
  Result := DecodeBase64Exact(Text, SiteKeySize) <> nil;
end;

function CleanKey(const Text: string): string;
begin
  Result := Trim(Text);
end;

function KeyFingerprint(const Key: string): string;
var
  Bytes: TBytes;
  Hash: TSHA256;
  Digest: string;
begin
  Result := '';
  Bytes := DecodeBase64Exact(Key, SiteKeySize);
  if Bytes = nil then Exit;
  Hash.Init;
  Hash.Update(@Bytes[0], Length(Bytes));
  Hash.Final;
  SetLength(Digest, SizeOf(Hash.Digest));
  Move(Hash.Digest[0], Digest[1], SizeOf(Hash.Digest));
  Result := EncodeStringBase64(Digest);
  while (Result <> '') and (Result[Length(Result)] = '=') do SetLength(Result, Length(Result) - 1);
  Result := 'SHA256:' + Result;
end;

function SignatureMatches(const Body, Signature, Key: string): boolean;
var
  KeyBytes, SignatureBytes: TBytes;
  Message, PublicKey, Sig: TCryptoLibByteArray;
  Signer: TEd25519;
begin
  Result := False;
  KeyBytes := DecodeBase64Exact(Key, SiteKeySize);
  SignatureBytes := DecodeBase64Exact(Signature, SignatureSize);
  if (KeyBytes = nil) or (SignatureBytes = nil) then Exit;
  PublicKey := TCryptoLibByteArray(KeyBytes);
  Sig := TCryptoLibByteArray(SignatureBytes);
  Message := nil;
  SetLength(Message, Length(Body));
  if Body <> '' then Move(Body[1], Message[0], Length(Body));
  Signer := TEd25519.Create;
  try
    try
      Result := Signer.Verify(Sig, 0, PublicKey, 0, Message, 0, Length(Message));
    except
      // A key that is not a point on the curve.
      on Exception do Result := False;
    end;
  finally
    Signer.Free;
  end;
end;

end.

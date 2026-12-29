# 0067: Encryption

- **Version**: later
- **Status**: to review
- **Needs**: [0034](0034-secret.md)

## Why

Some data has to be read again later, but only by the program: the token of another service, a bank account number, a private note. When it is stored as it is, whoever gets a copy of the database reads it.

[SHA-256](0006-sha-256.md) does not help, since nothing turns the 32 bytes back into the text. Encryption does: the same key hides the data, then gives it back.

This is not for the passwords of users, which nobody should be able to read back: see [Storing passwords](0066-storing-passwords.md).

## What it looks like

Hiding a note, then reading it again:

```typescript
type Notebook {
  key: Secret<Bytes>
}

union NoteError {
  ConversionError
  DecryptionError
}

function (notebook: Notebook) hide(note: String): Result<String, KeyLengthError> {
  variable encrypted: Bytes = try note.to_bytes().encrypt_xchacha20(key = notebook.key)

  return Result.Ok(value = encrypted.to_base64(format = Base64Format.Standard))
}

function (notebook: Notebook) show(hidden: String): Result<String, NoteError> {
  variable encrypted: Bytes = try hidden.parse_base64(format = Base64Format.Standard)
  variable note: Bytes = try encrypted.decrypt_xchacha20(key = notebook.key)

  return note.to_string()
}
```

A key is 32 random bytes, made once and kept:

```typescript
variable key: Result<Bytes, NegativeLengthError> = Random.bytes(length = 32)
```

## API

<!-- skip -->
```typescript
union DecryptionError {
  KeyLengthError
  NotDecryptedError
}

function (bytes: Bytes) encrypt_xchacha20(key: Secret<Bytes>): Result<Bytes, KeyLengthError>
function (bytes: Bytes) decrypt_xchacha20(key: Secret<Bytes>): Result<Bytes, DecryptionError>
```

## The algorithm

One algorithm, XChaCha20-Poly1305. XChaCha20 hides the data, and Poly1305 adds 16 bytes that prove nobody changed it.

- **It sees changes.** With AES-CBC alone, bytes that were changed still decrypt, to something wrong, and nothing says so.
- **Vex can make the nonce.** A nonce is a value that must never be used twice with the same key. This one has 24 bytes, so it can be [drawn at random](https://doc.libsodium.org/secret-key_cryptography/aead/chacha20-poly1305/xchacha20-poly1305_construction) each time, for as many messages as needed. The usual one of AES-GCM has 12 bytes: drawn at random, it is only allowed for [2^32 messages](https://csrc.nist.gov/pubs/sp/800/38/d/r1/iprd) with one key, about 4 billion. Nobody counts them, and using one twice lets others make false messages.
- **It can be written in the runtime**, like SHA-256: it only adds, multiplies, turns and mixes numbers. AES in plain C usually reads tables, and the time this takes can tell the key. Done well, it needs instructions of the processor, or OpenSSL, which the playground does not have.

What it costs:

- **Fewer programs read it.** libsodium does, but OpenSSL 3.5 does not: it only has the form with a nonce of 12 bytes.
- **It never became an official standard.** Its [description](https://datatracker.ietf.org/doc/draft-irtf-cfrg-xchacha/) is a draft that expired in 2020. It is built on ChaCha20-Poly1305, which is one: [RFC 8439](https://www.rfc-editor.org/rfc/rfc8439). Some companies may only use what NIST approves, like AES.
- **AES is faster** on processors that have instructions for it.

## Rules

- **The result holds all that is needed to read it, except the key**: the nonce (24 bytes), the hidden data (as long as the data), then the proof (16 bytes). So it is 40 bytes longer than the data. A program that uses libsodium can read it, by cutting off the first 24 bytes.
- **The program never gives the nonce.** The README says that Vex makes it, and where it goes.
- **The same data gives other bytes each time**, because of the nonce. So a database cannot search for an encrypted value.
- **The length of the data is not hidden.** The README says so.
- **The key has 32 bytes**, or it is a `KeyLengthError`, whose message gives both lengths, never the key. It is not cut, nor completed with zeros.
- **A password is not a key**, even one of 32 characters: it is much easier to guess. The README says so, and says how to make a key.
- **`NotDecryptedError` says that the key is not the right one, or that the bytes changed.** Nobody can tell which. Bytes too short to be a result, under 40, give it too.
- **Nothing is given before the proof is checked**, not even a part of the data.
- **Only on `Bytes`**, like `to_sha256`: a text says how it becomes bytes first, with `to_bytes()`, and the result becomes a text with `to_base64(...)`.
- **The algorithm is in the name**, like in `to_sha256`. Another one can come later, without breaking programs or what they stored.
- **A key that is lost cannot be found again**, and neither can the data. The README says so.

## How it is built

- **In a file of its own in the runtime**, and in OCaml for `--run`, like SHA-256. A program that encrypts and has no network needs no OpenSSL.
- **No table and no jump depends on the key or on the data**, so the time tells nothing about them. The two proofs are compared to the end, as `equals` does.
- **What is made from the key is filled with zeros after use**, as a `Secret` does for what it holds.
- **It blocks the other tasks** while it runs, like any computation.

## Compiled, `--run` and the playground

The same results everywhere, so one can read what another wrote.

- **Poly1305 multiplies large numbers**, and an `int` of OCaml has 32 bits in the browser. They are cut in parts small enough, or use `Int64`, which is the same everywhere but slower there. To measure.
- **Only compiled programs promise that the time tells nothing.** OCaml and browsers do not give the means to be sure of it. The README says so.

## Tests

- The published examples of the draft, and those of RFC 8439 for the parts. They give their nonce, so they are in `tests/runtime`, where the C is called directly.
- Every length from 0 to 200 bytes, encrypted then decrypted.
- One byte changed at each place of a result, one byte missing, and another key: all refused.
- Encrypting twice gives two different results.
- What was compiled read by `--run`, and the opposite.
- By hand: random values compared with libsodium, and the playground compared with a compiled program.

## Refused

- **Encryption with no proof**, like AES-CBC or AES-CTR alone: a change is not seen.
- **AES-ECB**, which also shows which parts of the data are the same.
- **A nonce given by the program**: using it twice compiles, and breaks everything.
- **ChaCha20-Poly1305 with its nonce of 12 bytes**: the same limit as AES-GCM.

## Not in this version

- **AES-256-GCM**, to exchange data with programs that only read this one. It can come from OpenSSL when someone needs it, with a name of its own. The limit on the number of messages then needs an answer.
- **A key made from a password**, for a file that a person opens. It needs a slow function like Argon2id, which comes with [Storing passwords](0066-storing-passwords.md).
- **Encrypting for someone else**, with a public key that only their private key can read.
- **A file too large for the memory**, read piece by piece. Cutting it by hand is not safe: pieces can be moved or removed, and each one still decrypts. It comes after files read in pieces, in [0019](0019-http-streaming.md).

## Questions

1. **Is the key a `Secret<Bytes>`, or a type of its own?** With a `Secret<Bytes>`, a key of the wrong length is found at the first use, and every call can fail with a `KeyLengthError`. With an `EncryptionKey`, the length is checked once, when the program starts: `encrypt_xchacha20` then cannot fail, and `decrypt_xchacha20` has one error. `EncryptionKey.random()` also replaces the 32 to write. Suggestion: a type of its own, which hides what it holds like a `Secret`.
2. **Where does the key come from?** Programs cannot read environment variables, where servers often keep their keys: this is a question of [0017](0017-command.md). Today it can only be in a file. Suggestion: environment variables become an item of their own, done before this one.
3. **Should a value be tied to its place?** Someone who can write in the database can copy the encrypted value of a user to another one, and it still decrypts. The algorithm can prevent it, with a context given to both functions, like the number of the user. Suggestion: yes, and always written, like the form of base64. Added later, nothing would tell the programs that need it.
4. **Does decrypting give a `Secret<Bytes>`?** What was worth hiding is often a secret. Suggestion: no, it gives `Bytes`, and the program puts them in a `Secret` when they are one.
5. **What about more than 256 GB at once**, where the algorithm stops? Suggestion: the program stops with a message, like when it has no memory left.

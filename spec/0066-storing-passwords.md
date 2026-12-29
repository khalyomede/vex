# 0066: Storing passwords

- **Version**: later
- **Status**: outline
- **Needs**: [0008](0008-base64.md), [0034](0034-secret.md)

## Why

A web site with accounts has to check passwords, without keeping them: the day its database leaks, nobody should be able to read them. [SHA-256](0006-sha-256.md) is not made for this. It is fast, so whoever has the database can try billions of passwords.

This needs a function that is slow and uses a lot of memory on purpose, like Argon2id.

## The idea

Two functions: one gives a text to store, and the other checks a password against it.

- **The text holds everything**: the function, its settings, the random bytes and the result, in the usual form of Argon2id (`$argon2id$v=19$...`). The settings can then become harder later, and the old texts still work.
- **The random bytes are made by Vex**, never given by the program, so two users with the same password have two different texts.
- **The check always takes the same time**, as `equals` does on `Bytes`: see [HMAC](0007-hmac.md).
- **The password is a [`Secret`](0034-secret.md).**

## What it looks like

A suggestion, not decided yet. Two questions can change it: `hash` takes the settings if they are written in the code (question 1), and both functions need an `await` if they run in a thread of their own (question 2).

```typescript
variable password: Secret<String> = Secret(value = "correct horse")
variable stored: String = Argon2id.hash(password = password)
variable typed: Secret<String> = Secret(value = "correct house")

variable message: String = match Argon2id.verify(password = typed, hash = stored) {
  Result.Ok(matches: Boolean) -> match matches {
    Boolean.True -> "Welcome back!"
    Boolean.False -> "The email or the password is wrong."
  }
  Result.Error -> "The stored text was not made by Argon2id."
}
```

<!-- skip -->
```typescript
function Argon2id.hash(password: Secret<String>): String
function Argon2id.verify(password: Secret<String>, hash: String): Result<Boolean, ConversionError>
```

- **Checking asks for no settings**, since the text holds them.
- **A wrong password is not an error**: it gives `Boolean.False`. The error is for a stored text that Argon2id did not make, like one cut by a column too short.

## Refused already

- **Making bcrypt texts.** It uses about 4 KiB of memory, so many passwords can be tried at the same time on special hardware. Most versions also ignore what comes after 72 bytes, without saying it. [OWASP](https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html) keeps it for older systems that have neither Argon2 nor scrypt.

## Not in this version

- **Checking the bcrypt texts of an existing site** (`$2b$...`), which moves to Vex with its users. They cannot be converted without the passwords: each one is checked when its user logs in, then replaced by a new text. It can come with a real need, without breaking programs, since the text says its function. A password longer than 72 bytes then needs an answer that hides nothing.

## Questions

1. **Which settings?** They have to be said somewhere: chosen by Vex and written in the README, or written in the code? "No hidden rules" speaks for the code, and most people do not know which numbers are safe.
2. **It blocks the other tasks** for tens of milliseconds each time, and a server has one thread. Should it run in a thread of its own?
3. **Written in the runtime, or taken from OpenSSL?** OpenSSL only has it since its version 3.2, and the playground has none.
4. **How does a program know that an old text should be made again**, with harder settings?
5. **An email that no account has answers faster**, since there is no password to check, and this tells who has an account. Should Vex help, with a check against a false text, or with a piece of code that lasts a minimum time? Or is it for web frameworks?
6. **The names.** Suggestion: `Argon2id.hash` and `Argon2id.verify`, so the code says which function it uses, like `to_sha256`. If bcrypt texts are checked one day, they get a type of their own.
7. **What does a stored text that cannot be read give?** Suggestion: a `ConversionError`, like `parse_hex`. Answering `Boolean.False` would hide a broken database behind a wrong password.

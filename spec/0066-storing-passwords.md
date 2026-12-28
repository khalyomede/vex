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

## Questions

1. **Which settings?** They have to be said somewhere: chosen by Vex and written in the README, or written in the code? "No hidden rules" speaks for the code, and most people do not know which numbers are safe.
2. **It blocks the other tasks** for tens of milliseconds each time, and a server has one thread. Should it run in a thread of its own?
3. **Written in the runtime, or taken from OpenSSL?** OpenSSL only has it since its version 3.2, and the playground has none.
4. **How does a program know that an old text should be made again**, with harder settings?
5. **An email that no account has answers faster**, since there is no password to check, and this tells who has an account. Should Vex help, with a check against a false text, or with a piece of code that lasts a minimum time? Or is it for web frameworks?

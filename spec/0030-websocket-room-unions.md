# 0030: Typed messages in `WebSocketRoom`

- **Version**: later
- **Status**: outline
- **Needs**: [0029](0029-unions-in-json.md)

## Why

A `WebSocketRoom` only sends texts, so each program writes and reads its JSON by hand.

## The idea

`WebSocketRoom<Message>` sends everyone values of any type, like a union of messages.

## Questions

1. **What browsers send and what the room sends** are often two types. Suggestion: two type parameters, so no browser can pass its message off as one of the server.
2. **A message that cannot be read**: is the socket closed, or is `on_message` told? Suggestion: told, with a `Result`, since only the program knows how serious it is.

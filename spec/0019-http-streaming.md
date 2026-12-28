# 0019: HTTP bodies in pieces

- **Version**: later
- **Status**: outline
- **Needs**: [0011](0011-writing-bytes-to-files.md)

## Why

A body is held whole in memory, both ways. A large download takes as much memory as its size, for each person.

## The idea

Constant memory, whatever the size:

- a response of `HttpServer` sent in pieces, for a large file, or for events sent to a browser over time;
- a request's body read in pieces, for a large upload, and a response's body in the client;
- files read and written in pieces of `Bytes`, so a large file goes from the disk to the network, or back, without being held.

The roadmap names the first one. The others are the same work, seen from the other side.

## Questions

1. **How is it written?** Perhaps a handler that receives a writer, like `WebSocketRequest.open` receives a socket. Its end then closes the response.
2. **What does the client see when the handler fails in the middle?** The status is already sent. Suggestion: the connection is cut, so the client knows that the body is not whole.

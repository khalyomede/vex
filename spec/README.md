# Specs

One file for each item of the [roadmap](../README.md#roadmap): what it does, how it is written, and what is still to decide. A spec is reviewed before any code is written.

- **The number never changes.** It is only a name: an item can move in the roadmap, and its file keeps its number. A new item takes the next free number. The numbers of the roadmap only say its order.
- **The status** is at the top of each file:
  - `outline`: the idea, and what is already known. Too short to start from;
  - `to review`: complete enough to be discussed;
  - `accepted`: every question has an answer, so the work can start;
  - `done`: released. The [README](../README.md) and the [standard library](../STANDARD_LIBRARY.md) now say how it works, and the file stays for its history;
  - `aborted`: it will not be built. The file says why, and stays for its history;
  - `deprecated`: another spec replaced it. The file links to this one with `Replaced by`, and stays for its history.
- **The links to other specs** are under the status, and go both ways:
  - `Needs`: what must be done before this one;
  - `Blocks`: the reverse, what waits for this one. The older specs may only have `Needs`;
  - `Replaces` and `Replaced by`: for a spec that is `deprecated`;
  - `Related`: neither waits for the other, but a choice in one changes the other.
- **Questions** are at the end, each with a suggestion. Answer there, or change the text itself.
- **An answered question** moves into the text of the spec. Its reason, and what was refused, go to [DECISIONS.md](../DECISIONS.md).
- **The samples leave out their imports**, to stay short. A block with only signatures says what is new.

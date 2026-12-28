# 0033: Generated tests

- **Version**: later
- **Status**: outline
- **Needs**: nothing

## Why

A test written by hand tries the values its author thought of. Mistakes hide in the others.

## The idea

A test states a rule, like "the opposite of a longitude is still on the globe". The program that runs the tests tries it on many values it makes up.

- The values are valid ones, built from the type of the parameters, through `new`.
- The extremes are always tried, like the smallest and largest `Integer`, or an empty list. Every value is tried when there are few, like a `Boolean`.
- A failure shows the simplest value that breaks the rule, and a seed to run the same values again.
- They run with the other tests, never while compiling, so builds stay fast.

"Every value" is only possible for small types: an `Integer` alone has more than anyone can try. So this finds mistakes, and proves nothing.

## Questions

1. **How is it written?** Perhaps `Test.for_all(name = ..., run = function (longitude: Longitude) ...)`.
2. **How many values?** Suggestion: 100, and an argument to change it.
3. **A type with a very strict `new`** refuses most values made up. How does it say what to try?

# keydojo

Practise Neovim's keys the way you would learn a language: a short lesson,
then exercises in a real buffer, your keystrokes against the shortest way,
and spaced repetition so what you learn stays.

- **13 topics, 62 exercises**: counts and lines, words, start and end of the
  line, find on the line, new lines and changes, operators, text objects,
  search, paragraphs and brackets, the dot, visual mode, registers and
  macros, undo / numbers / substitute.
- **A lesson card** before each topic the first time: what the keys do, in a
  few lines, and a table of them.
- **Exercises in a real buffer**: get the cursor to a highlighted spot, or
  make the text look like the goal. The result is checked, not the keys:
  any way that gets there counts. Your keys are counted against the par
  (the shortest way); after each exercise you see the shortest way and why.
  ★★★ at par, ★★☆ close to it, ★☆☆ done.
- **Progression**: topics in order; the next one opens when you have learned
  80% of the current one. Any topic can be practised at any time.
- **Spaced repetition**: each exercise sits in a box (Leitner); perfect moves
  it up two, good one, a slow or skipped one goes back. It comes back after
  1, 2, 4, 8, 16 days.
- **Stats**: streak, this week, keys against the shortest way, what is due,
  each topic with a bar.

## Use

| Command | |
|---|---|
| `:KeyDojo` | today's session: reviews due, then new exercises of the topic you are on (10) |
| `:KeyDojoTopic [id]` | one topic (a menu without an id) |
| `:KeyDojoReview` | everything due |
| `:KeyDojoStats` | your progress |

While practising (with your leader key): **Space h** hint (the best you can
then get is ★★☆), **Space r** start the exercise again, **Space n** skip,
**Space q** stop; **Enter** for the next one when an exercise is done, or to
start after a lesson card. F1, F2, F3 and F10 do the same where the keyboard
sends them (on a Mac they are brightness and media keys unless fn is held).
These keys are not counted. The target has its own colour and a ▲ under it,
so it never looks like the cursor; edit exercises show the text you want.

```lua
-- lazy.nvim
{
  "dgrbrnl/keydojo",
  cmd = { "KeyDojo", "KeyDojoTopic", "KeyDojoReview", "KeyDojoStats" },
  keys = { { "<Leader>zk", "<Cmd>KeyDojo<CR>", desc = "Practise vim keys" } },
  opts = {}, -- file = path to the progress file, daily_size = 10
}
```

Progress is kept in `stdpath("data")/keydojo.json`.

## Exercises

Each exercise in `lua/keydojo/lessons.lua` has its text with markers (`{c}`
where you start, `{t}` the target), the goal, the shortest solution, why it
works and a hint. The tests play every solution in the real practice window
and check that it reaches the goal in exactly its par (`tests/run.sh`, also
run by GitHub Actions on Neovim stable and nightly).

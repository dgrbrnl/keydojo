# keydojo

Practise Neovim's keys the way you would learn a language: a short lesson,
then exercises in a real buffer, your keystrokes against the shortest way,
and spaced repetition so what you learn stays.

- **19 topics, 98 exercises**: counts and lines, words, start and end of the
  line, find on the line, new lines and changes, operators, text objects,
  search, paragraphs and brackets, the dot, visual mode, registers and
  macros, undo / numbers / substitute — then **on real code** (Lua, Python,
  JavaScript, Go, Java, highlighted with treesitter): arguments and strings,
  blocks and methods (`[{` `]}` `]m` `di{` `>i{`), moving and indenting lines,
  rename and refactor (`*` `cgn` `:%s//new/g` `gUiw`), comments (`gcc` `gcip`),
  typing in code (`ea` `S` `ct;` `gi`).
- **A lesson card** before each topic the first time: what the keys do, in a
  few lines, and a table of them.
- **Exercises in a real buffer**: get the cursor to a highlighted spot, or
  make the text look like the goal. The result is checked, not the keys:
  any way that gets there counts. Your keys are counted against the par
  (the shortest way); after each exercise you see the shortest way and why.
  ★★★ at par, ★★☆ close to it, ★☆☆ done. The card shows the keys you type
  as you type them and says when you are over the par.
- **Too far off, it shows you**: well past the par (par 3: at 11 keys) the
  exercise stops, counts as missed (it comes back tomorrow) and the shortest
  way is played on the text from the start, one key at a time; the same when
  you skip. Then Space r to do it yourself. Move exercises can't be typed
  into: a change is put back and the card says why.
- **Hints in three steps**: a nudge, the first keys, the answer (★★☆ at best
  after a hint, ★☆☆ after the answer).
- **Your own keys out of the way**: in the practice window, keys your config
  remaps (a jump plugin on `s`/`S`, a yank ring on `y`/`p`, …) are Neovim's
  own, and the buffer gets no language server, completion or auto-pairs.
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
| `:KeyDojoDrill [code]` | more practice: the exercises you know least (`code`: only the code topics) |
| `:KeyDojoStats` | your progress |

While practising (with your leader key): **Space h** hint (again for the next
step), **Space r** start the exercise again, **Space n** skip,
**Space q** stop; **Enter** for the next one when an exercise is done, or to
start after a lesson card. F1, F2, F3 and F10 do the same where the keyboard
sends them (on a Mac they are brightness and media keys unless fn is held).
These keys are not counted. The target has its own colour and a ▲ under it,
so it never looks like the cursor; edit exercises show the text you want.

```lua
-- lazy.nvim
{
  "dgrbrnl/keydojo",
  cmd = { "KeyDojo", "KeyDojoTopic", "KeyDojoReview", "KeyDojoDrill", "KeyDojoStats" },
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

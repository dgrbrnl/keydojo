# keydojo

Practise Neovim's keys the way you would learn a language: a short lesson,
then exercises in a real buffer, your keystrokes against the shortest way,
and spaced repetition so what you learn stays.

![keydojo: a lesson card, the shortest way played first, your turn, your keys read back in words, a replay step by step, a hint whose ghost cursor hops to where the keys land, the end of the session](assets/demo.gif)

<sub>A text object seen for the first time (watched, then done a longer way,
read back and replayed), then a word move with a hint. Recorded with
[vhs](https://github.com/charmbracelet/vhs): `vhs assets/demo/demo.tape`.</sub>

- **29 topics, 138 exercises**: counts and lines, words, start and end of the
  line, find on the line, new lines and changes, operators, text objects,
  search, paragraphs and brackets, the dot, visual mode, registers and
  macros, undo / numbers / substitute — then **on real code** (Lua, Python,
  JavaScript, Go, Java, highlighted with treesitter): arguments and strings,
  blocks and methods (`[{` `]}` `]m` `di{` `>i{`), moving and indenting lines,
  rename and refactor (`*` `cgn` `:%s//new/g` `gUiw`), comments (`gcc` `gcip`),
  typing in code (`ea` `S` `ct;` `gi`); then marks and jumps (`Ctrl-o` `` `a ``
  `'.` `gv`) and power edits (`:g/pat/d` `:%norm A;` `g Ctrl-a` `:sort`);
  then an **advanced track**: insert-mode keys (`Ctrl-w` `Ctrl-r "` `Ctrl-t`
  `Ctrl-n`), Ex ranges (`:2t4` `:5m0` `:2,4s` `:g/…/norm`), search patterns
  (`\v(\w+)` `\1` `&` `\zs`), registers in depth (`"A` `"0` `Ctrl-r =`),
  repeating (`&` `g&` `@:`), more text objects (`d2i(` `ci[` `di'` `ci<`
  `da(`) and visual power (`Ctrl-v $A` `V:sort` `3>`); and **katas**: small
  real jobs that chain several commands.
- **A placement test** (`:KeyDojoPlace`): one exercise per topic; the ones
  you do well count as learned, so you start where you are.
- **Keys you miss**: after a longer way the card names the keys the shortest
  way used and yours didn't ("missed  counts: 4j"); Stats shows your weakest
  key families, `:KeyDojoDrill keys` drills them.
- **A clock that follows you**: 5 s (more for longer ways), then 1.6 × your
  best time; Space p pauses it. `:KeyDojo 5|10|15` picks the session length.
- **A 60-second sprint** (`:KeyDojoSprint`): fresh exercises back to back,
  your best kept.
- **Your real editing** (`track = true`): how much you use each key family in
  your own files, this week against the last, and your j/k runs.
- **Your own mappings** (`:KeyDojoMaps`): the description of one of your
  leader mappings, you type its keys.
- **Your plugins**: lessons for nvim-surround (`ysiw"` `ds"` `cs"'` `yss)`),
  shown only when it is installed; its keys are its own while they run.
- **Progress on several machines**: saving merges with what is in the file;
  `:KeyDojoMerge {file}` brings in another machine's (newest exercise wins).
- **Windows lab** (`:KeyDojoLab`): splits, files, the alternate file,
  `:vimgrep`, `:cn`, `:cdo`, in a real tab with three scratch files.
- **Fresh exercises**: made on the spot so a session isn't always the same
  text — a random spot to get to, or a word, line, parentheses or line end to
  change, on code snippets or **on the file you are in** (`:KeyDojoHere`).
  Their par comes from a solver that tries Neovim's own motions and keeps the
  shortest natural way (`7jf*`, `4jw`); each is played once before you see it.
- **Speed**: each exercise is timed; ★★★ and quick is ⚡ fluent.
- **Habits from real editing**: `require("keydojo").flag("counts")` (or
  `"find"`, `"words"`) brings those exercises back today — a key coach that
  sees `jjjjjjj` can call it.
- **A daily reminder** (`remind = true`): once a day, what is due.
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
- **How you did it**: after each exercise your keys are read back in words
  (`b` back a word · `cw` change to the next word · `'slow'` typed …) above
  the shortest way, explained the same way; Space p replays yours on the
  text from the start, Space s the shortest. The editor behind is dimmed.
- **What next** when a session ends: the next lesson, this one again, a
  topic, a drill.
- **Hints in three steps**: a nudge, the first step (its keys and what they
  do), the whole way — from where your cursor is now. A blue ghost cursor
  shows where the keys take you, hop by hop (3w: three hops), until you
  move. ★★☆ at best after a hint, ★☆☆ after the answer.
- **Replays step by step**: each step lit with what it does under it, a
  trail of where the cursor has been; ← → to go at your own pace.
- **Your own keys out of the way**: in the practice window, keys your config
  remaps (a jump plugin on `s`/`S`, a yank ring on `y`/`p`, …) are Neovim's
  own, and the buffer gets no language server, completion or auto-pairs.
- **Progression**: topics in order; the next one opens when you have learned
  80% of the current one. Any topic can be practised at any time.
- **Spaced repetition**: each exercise sits in a box (Leitner); perfect moves
  it up two, good one, a slow or skipped one goes back. It comes back after
  1, 2, 4, 8, 16 days.
- **Stats**: streak, this week against the last, keys against the shortest
  way, what is fluent, the last 12 weeks, each topic with a bar, the weakest.

## How it teaches

Each exercise goes **see → do → recall**:

1. **See** — the first time, the shortest way is played step by step, each
   key lit with what it does. Then the text resets: your turn.
2. **Do** — a clock runs (5 s; longer ways get more, 0.8 s a key). Your keys
   are counted against the par. Stuck: Space h shows the next step (a blue
   ghost cursor hops to where it lands), again for the whole way.
3. **If it doesn't come** — time's up or far past the par: the way is played
   again and you try once more right away (that try isn't graded).
4. **Recall** — the exercise comes back after 1, 2, 4, 8, 16 days; ★★★ and
   quick (⚡) means it's in your fingers.

Ten minutes a day: `:KeyDojo` (reviews, then new exercises, then two fresh
ones), then `:KeyDojoHere` on the file you work on. Topics open in order:
counts and words first, then find, operators and text objects, search and
the dot, then code, marks and power edits.

## Use

| Command | |
|---|---|
| `:KeyDojo` | today's session: reviews due, then new exercises of the topic you are on (10) |
| `:KeyDojoTopic [id]` | one topic (a menu without an id) |
| `:KeyDojoReview` | everything due |
| `:KeyDojoDrill [code]` | more practice: the exercises you know least, and fresh ones (`code`: only the code topics) |
| `:KeyDojoHere` | practise on the file you are in |
| `:KeyDojoPlace` | placement test |
| `:KeyDojoSprint` | 60 seconds of fresh exercises |
| `:KeyDojoMaps` | quiz on your own leader mappings |
| `:KeyDojoLab` | windows, files and quickfix in a real tab |
| `:KeyDojoStats` | your progress |

While practising (with your leader key): **Space h** hint (again for the
whole way), **Space r** start the exercise again, **Space n** skip,
**Space q** stop; **Enter** for the next one when an exercise is done, or to
start after a lesson card. F1, F2, F3 and F10 do the same where the keyboard
sends them (on a Mac they are brightness and media keys unless fn is held).
After an exercise and in menus the keys are plain letters (no leader, so no
leader menu of another plugin gets in the way): Enter next, r again, p
replay yours, s watch the shortest, ← → step, q stop; at the end n next
lesson, r again, t a topic, d a drill.
These keys are not counted. The target has its own colour and a ▲ under it,
so it never looks like the cursor; edit exercises show the text you want.

```lua
-- lazy.nvim
{
  "dgrbrnl/keydojo",
  cmd = { "KeyDojo", "KeyDojoTopic", "KeyDojoReview", "KeyDojoDrill", "KeyDojoHere", "KeyDojoStats" },
  keys = { { "<Leader>zk", "<Cmd>KeyDojo<CR>", desc = "Practise vim keys" } },
  opts = {}, -- file, daily_size = 10, remind = false, track = false, dim = 60,
             -- breathe = 1.6, timer = true, watch_first = true, animate = true
}
```

Progress is kept in `stdpath("data")/keydojo.json`. `:help keydojo` for the rest.

## Exercises

Each exercise in `lua/keydojo/lessons.lua` has its text with markers (`{c}`
where you start, `{t}` the target), the goal, the shortest solution, why it
works and a hint. The tests play every solution in the real practice window
and check that it reaches the goal in exactly its par (`tests/run.sh`, also
run by GitHub Actions on Neovim stable and nightly).

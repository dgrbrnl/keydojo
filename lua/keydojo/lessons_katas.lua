-- Katas: small real tasks that take several commands, on code. Same format
-- as lessons.lua; the par is the whole way.
local function L(...)
  return table.concat({ ... }, "\n")
end

return {
  {
    id = "katas",
    title = "Katas",
    intro = {
      "Real little jobs that take several commands in a row: find the shortest",
      "chain. Think before you type: where do I have to be, which operator, which",
      "object. The replay shows each step and what it did.",
    },
    keys = {
      { "plan", "where to go, then what to change" },
      { "chain", "move · operate · move · operate" },
      { "replay", "p yours · s the shortest" },
    },
    exercises = {
      {
        id = "katas.debug",
        kind = "edit",
        lang = "lua",
        goal = "Delete the debug print, and return r instead of printing it",
        text = L("{c}local function f(a)", '  print("debug")', "  local r = a * 2", "  print(r)", "end"),
        expected = L("local function f(a)", "  local r = a * 2", "  return r", "end"),
        solution = "jddjSreturn r<Esc>",
        why = "j dd deletes the debug line; j S retypes the print line, keeping its indent.",
        hint = "dd the debug line, then S on the print",
      },
      {
        id = "katas.pcall",
        kind = "edit",
        lang = "lua",
        goal = "Wrap the call: pcall(run,arg)",
        text = "local ok = {c}run(arg)",
        expected = "local ok = pcall(run,arg)",
        solution = "ipcall(<Esc>f(r,",
        why = "Type pcall( before, then f( to the call's parenthesis and r, makes it a comma.",
        hint = "insert before, then find the ( and replace it",
      },
      {
        id = "katas.constant",
        kind = "edit",
        lang = "python",
        goal = "Pull the number out into a constant PI at the top",
        text = L("{c}def area(r):", "    return 3.14159 * r * r"),
        expected = L("PI = 3.14159", "def area(r):", "    return PI * r * r"),
        solution = 'jf3ciWPI<Esc>ggOPI = <C-r>"<Esc>',
        why = 'ciW swaps the number for PI and keeps it; on a new top line Ctrl-r " types it back.',
        hint = "change the WORD, then paste it with Ctrl-r in a new first line",
      },
      {
        id = "katas.testcase",
        kind = "edit",
        lang = "javascript",
        goal = "Add a test line: add(2, 2) is 4",
        text = L('test("adds", () => {', "  {c}expect(add(1, 2)).toBe(3);", "});"),
        expected = L('test("adds", () => {', "  expect(add(1, 2)).toBe(3);", "  expect(add(2, 2)).toBe(4);", "});"),
        solution = "yypf1r2f3r4",
        why = "yyp copies the line below; f1 r2 and f3 r4 change just the two digits.",
        hint = "duplicate the line, then find and replace each digit",
      },
      {
        id = "katas.guard",
        kind = "edit",
        lang = "lua",
        goal = "Add a guard as the first line of the function: if not x then return end",
        text = L("{c}local function use(x)", "  print(x.name)", "end"),
        expected = L("local function use(x)", "  if not x then return end", "  print(x.name)", "end"),
        solution = "o<C-t>if not x then return end<Esc>",
        why = "o opens a line under the signature; Ctrl-t indents it as you type.",
        hint = "a new line below, indented with Ctrl-t",
      },
    },
  },
}

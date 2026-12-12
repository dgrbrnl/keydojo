-- Exercises made on the spot, so a session isn't always the same text: a
-- random spot to get to, or an edit at a marked place, on code snippets or
-- on the file you are working on (:KeyDojoHere). The solver finds the
-- shortest way there; each one is played once before it is used, so its
-- answer is known to work.
local engine = require("keydojo.engine")
local solver = require("keydojo.solver")
local M = {}

M.topic = {
  id = "fresh",
  title = "Fresh practice",
  intro = { "New text each time: get to the marked spot, or change what is marked." },
  keys = {},
  exercises = {},
}
M.here_topic = vim.tbl_extend("force", M.topic, { id = "here", title = "On your code" })

-- snippets to practise on (with the lessons' own longer texts)
M.snippets = {
  {
    lang = "lua",
    lines = {
      "local M = {}",
      "",
      "function M.setup(opts)",
      "  opts = opts or {}",
      "  for name, value in pairs(opts) do",
      '    if type(value) == "table" then',
      "      M[name] = vim.deepcopy(value)",
      "    else",
      "      M[name] = value",
      "    end",
      "  end",
      "end",
    },
  },
  {
    lang = "python",
    lines = {
      "def load_users(path, limit=10):",
      '    """Read users from a CSV file."""',
      "    users = []",
      "    with open(path) as f:",
      "        for row in csv.reader(f):",
      "            if len(users) >= limit:",
      "                break",
      "            users.append(User(row[0], row[1]))",
      "    return users",
    },
  },
  {
    lang = "javascript",
    lines = {
      "export async function fetchItems(url, page = 1) {",
      "  const res = await fetch(`${url}?page=${page}`);",
      "  if (!res.ok) {",
      '    throw new Error("request failed: " + res.status);',
      "  }",
      "  const data = await res.json();",
      "  return data.items.map((item) => ({",
      "    id: item.id,",
      "    title: item.title.trim(),",
      "  }));",
      "}",
    },
  },
  {
    lang = "go",
    lines = {
      "func Sum(values []int) (total int, err error) {",
      "\tif len(values) == 0 {",
      '\t\treturn 0, errors.New("empty")',
      "\t}",
      "\tfor _, v := range values {",
      "\t\ttotal += v",
      "\t}",
      "\treturn total, nil",
      "}",
    },
  },
  {
    lang = "java",
    lines = {
      "public class Cart {",
      "  private final List<Item> items = new ArrayList<>();",
      "",
      "  public void add(Item item, int qty) {",
      "    for (int i = 0; i < qty; i++) {",
      "      items.add(item);",
      "    }",
      "  }",
      "",
      "  public int total() {",
      "    return items.stream().mapToInt(Item::price).sum();",
      "  }",
      "}",
    },
  },
}

function M.corpus(only_code)
  local out = vim.deepcopy(M.snippets)
  for _, t in ipairs(require("keydojo.lessons")) do
    if not only_code or t.id:match("^code_") then
      for _, ex in ipairs(t.exercises) do
        local p = engine.parse(ex)
        local lines = p.expected and #p.expected >= #p.lines and p.expected or p.lines
        if #lines >= 4 and not ex.setup then
          out[#out + 1] = { lines = lines, lang = ex.lang }
        end
      end
    end
  end
  return out
end

local function rand(n)
  return math.random(n)
end

-- positions with a visible character (not past the practice window)
local function positions(lines, maxcol)
  local out = {}
  for r, l in ipairs(lines) do
    for c = 0, math.min(#l, maxcol) - 1 do
      if l:sub(c + 1, c + 1):match("%S") then
        out[#out + 1] = { r, c }
      end
    end
  end
  return out
end

local function word_at(line, col)
  local s, e = col + 1, col + 1
  if not line:sub(s, s):match("[%w_]") then
    return nil
  end
  while s > 1 and line:sub(s - 1, s - 1):match("[%w_]") do
    s = s - 1
  end
  while e < #line and line:sub(e + 1, e + 1):match("[%w_]") do
    e = e + 1
  end
  return line:sub(s, e), s - 1, e - 1
end

local function describe(lines, t)
  local line = lines[t[1]]
  local ch = line:sub(t[2] + 1, t[2] + 1)
  local w, s, e = word_at(line, t[2])
  if w and #w > 1 then
    if t[2] == s then
      return ("Go to the start of '%s'"):format(w)
    elseif t[2] == e then
      return ("Go to the end of '%s'"):format(w)
    end
    return ("Go to the '%s' in '%s'"):format(ch, w)
  end
  return ("Go to the marked '%s'"):format(ch)
end

local function hint(keys)
  if keys:match("^%d*[jkG]") or keys:match("^gg") or keys:match("^[{}]") then
    return "first the line (the number on its left), then along it"
  elseif keys:match("[fFtT]") then
    return "find the character on the line: f and the character"
  end
  return "word moves, or the line's start and end"
end

-- Run keys on lines from a start; the lines and cursor after.
function M.play(lines, start, keys)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  local win = vim.api.nvim_open_win(buf, false, {
    relative = "editor",
    row = 0,
    col = 0,
    width = 300,
    height = #lines + 2,
    hide = true,
    noautocmd = true,
  })
  local pos
  vim.api.nvim_win_call(win, function()
    vim.api.nvim_win_set_cursor(win, start)
    pcall(vim.cmd, "silent! keepjumps normal! " .. vim.keycode(keys))
    pos = vim.api.nvim_win_get_cursor(win)
  end)
  local out = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  vim.api.nvim_win_close(win, true)
  return out, pos
end

local function pick_start(lines, maxcol)
  local all = positions(lines, maxcol)
  return all[rand(#all)]
end

-- A move: a random target a few keys away.
function M.move(src, maxcol)
  maxcol = maxcol or 80
  local lines = src.lines
  local all = positions(lines, maxcol)
  if #all < 4 then
    return nil
  end
  for _ = 1, 25 do
    local start, target = all[rand(#all)], all[rand(#all)]
    local far = start[1] ~= target[1] or math.abs(start[2] - target[2]) > 3
    if far then
      local keys = solver.solve(lines, start, { target })
      local n = keys and engine.keycount(keys) or 0
      if n >= 2 and n <= 7 then
        local _, pos = M.play(lines, start, keys)
        if pos[1] == target[1] and pos[2] == target[2] then
          return {
            id = "gen:move",
            kind = "move",
            lang = src.lang,
            goal = describe(lines, target),
            parsed = { lines = lines, start = start, target = target },
            solution = keys,
            why = solver.explain(keys),
            hint = hint(keys),
          }
        end
      end
    end
  end
end

local new_names = { "total", "value", "count", "result", "items", "index", "label", "limit", "store", "entry" }

-- Edits at a marked place: change a word, delete a line, empty the
-- parentheses, delete to the end of the line.
local edits = {
  function(lines, maxcol) -- ciw
    local words = {}
    for r, l in ipairs(lines) do
      for s, w in l:gmatch("()([%a_][%w_]+)") do
        if #w >= 3 and s - 1 < maxcol then
          words[#words + 1] = { r, s - 1, w }
        end
      end
    end
    if #words == 0 then
      return nil
    end
    local pick = words[rand(#words)]
    local new = new_names[rand(#new_names)]
    if new == pick[3] then
      return nil
    end
    local r, c0, w = pick[1], pick[2], pick[3]
    local targets = {}
    for c = c0, c0 + #w - 1 do
      targets[#targets + 1] = { r, c }
    end
    local expected = vim.deepcopy(lines)
    expected[r] = lines[r]:sub(1, c0) .. new .. lines[r]:sub(c0 + #w + 1)
    return {
      targets = targets,
      tail = "ciw" .. new .. "<Esc>",
      expected = expected,
      goal = ("Change the marked '%s' to '%s'"):format(w, new),
      mark = { r, c0, c0 + #w },
      why_tail = "ciw changes the whole word from anywhere in it",
      hint = "get onto the word, then change it whole",
    }
  end,
  function(lines) -- dd
    local rows = {}
    for r, l in ipairs(lines) do
      if l:match("%S") then
        rows[#rows + 1] = r
      end
    end
    local r = rows[rand(#rows)]
    local targets = {}
    for c = 0, math.max(0, #lines[r] - 1) do
      targets[#targets + 1] = { r, c }
    end
    local expected = vim.deepcopy(lines)
    table.remove(expected, r)
    return {
      targets = targets,
      tail = "dd",
      expected = expected,
      goal = "Delete the marked line",
      mark = { r },
      why_tail = "dd deletes the line from anywhere on it",
      hint = "get to the line (a count and j/k), then dd",
    }
  end,
  function(lines, maxcol) -- di(
    local found = {}
    for r, l in ipairs(lines) do
      for s, inner in l:gmatch("()%(([^()]+)%)") do
        if s < maxcol then
          found[#found + 1] = { r, s - 1, inner }
        end
      end
    end
    if #found == 0 then
      return nil
    end
    local f = found[rand(#found)]
    local r, open, inner = f[1], f[2], f[3]
    local targets = {}
    for c = open, open + #inner + 1 do
      targets[#targets + 1] = { r, c }
    end
    local expected = vim.deepcopy(lines)
    expected[r] = lines[r]:sub(1, open + 1) .. lines[r]:sub(open + #inner + 2)
    return {
      targets = targets,
      tail = "di(",
      expected = expected,
      goal = "Empty the marked parentheses",
      mark = { r, open + 1, open + 1 + #inner },
      why_tail = "di( empties the parentheses from anywhere in them",
      hint = "get inside the parentheses, then di(",
    }
  end,
  function(lines, maxcol) -- ci": a string's text
    local found = {}
    for r, l in ipairs(lines) do
      for q, inner in l:gmatch('()"([^"]+)"') do
        if q < maxcol and #inner >= 2 then
          found[#found + 1] = { r, q - 1, inner }
        end
      end
    end
    if #found == 0 then
      return nil
    end
    local f = found[rand(#found)]
    local r, open, inner = f[1], f[2], f[3]
    local new = new_names[rand(#new_names)]
    local targets = {}
    for c = open, open + #inner + 1 do
      targets[#targets + 1] = { r, c }
    end
    local expected = vim.deepcopy(lines)
    expected[r] = lines[r]:sub(1, open + 1) .. new .. lines[r]:sub(open + #inner + 2)
    return {
      targets = targets,
      tail = 'ci"' .. new .. "<Esc>",
      expected = expected,
      goal = ("Make the marked string '%s'"):format(new),
      mark = { r, open + 1, open + 1 + #inner },
      why_tail = 'ci" changes what is inside the quotes',
      hint = 'get into the string, then ci"',
    }
  end,
  function(lines) -- yyp: duplicate a line
    local rows = {}
    for r, l in ipairs(lines) do
      if l:match("%S") then
        rows[#rows + 1] = r
      end
    end
    local r = rows[rand(#rows)]
    local targets = {}
    for c = 0, math.max(0, #lines[r] - 1) do
      targets[#targets + 1] = { r, c }
    end
    local expected = vim.deepcopy(lines)
    table.insert(expected, r + 1, lines[r])
    return {
      targets = targets,
      tail = "yyp",
      expected = expected,
      goal = "Duplicate the marked line",
      mark = { r },
      why_tail = "yy copies the line, p puts it below",
      hint = "get to the line, then yyp",
    }
  end,
  function(lines, maxcol) -- swap two arguments
    local found = {}
    for r, l in ipairs(lines) do
      for s0, a, b in l:gmatch("()%(([%w_%.]+), ([%w_%.]+)%)") do
        if s0 < maxcol and a ~= b then
          found[#found + 1] = { r, s0 - 1, a, b }
        end
      end
    end
    if #found == 0 then
      return nil
    end
    local f = found[rand(#found)]
    local r, open, a, b = f[1], f[2], f[3], f[4]
    local inner = a .. ", " .. b
    local targets = {}
    for c = open, open + #inner + 1 do
      targets[#targets + 1] = { r, c }
    end
    local expected = vim.deepcopy(lines)
    expected[r] = lines[r]:sub(1, open + 1) .. b .. ", " .. a .. lines[r]:sub(open + #inner + 2)
    return {
      targets = targets,
      tail = "ci(" .. b .. ", " .. a .. "<Esc>",
      expected = expected,
      goal = ("Swap the marked arguments: (%s, %s)"):format(b, a),
      mark = { r, open + 1, open + 1 + #inner },
      why_tail = "ci( retypes what is inside the parentheses",
      hint = "get inside the parentheses, then ci(",
    }
  end,
  function(lines, maxcol) -- D
    local all = positions(lines, maxcol)
    local t = all[rand(#all)]
    local line = lines[t[1]]
    if t[2] == 0 or #line - t[2] < 3 then
      return nil
    end
    local expected = vim.deepcopy(lines)
    expected[t[1]] = line:sub(1, t[2])
    return {
      targets = { t },
      tail = "D",
      expected = expected,
      goal = "Delete from the marked spot to the end of the line",
      mark = { t[1], t[2], #line },
      why_tail = "D deletes to the end of the line",
      hint = "get to the spot, then D",
    }
  end,
}

function M.edit(src, maxcol)
  maxcol = maxcol or 80
  local lines = src.lines
  if #positions(lines, maxcol) < 4 then
    return nil
  end
  for _ = 1, 25 do
    local e = edits[rand(#edits)](lines, maxcol)
    if e then
      local start = pick_start(lines, maxcol)
      local move = solver.solve(lines, start, e.targets)
      if move and engine.keycount(move) >= 1 and engine.keycount(move) <= 7 then
        local solution = move .. e.tail
        local out = M.play(lines, start, solution)
        if vim.deep_equal(out, e.expected) then
          return {
            id = "gen:edit",
            kind = "edit",
            lang = src.lang,
            goal = e.goal,
            parsed = { lines = lines, start = start, expected = e.expected },
            mark = e.mark,
            solution = solution,
            why = solver.explain(move) .. " · then " .. e.why_tail .. ".",
            hint = e.hint,
          }
        end
      end
    end
  end
end

-- Session items made when they are reached (a few milliseconds each).
local function item(topic, make)
  return { topic = topic, nocard = true, make = make }
end

-- n fresh exercises on snippets and lesson texts (code only: code ones)
function M.fresh(n, only_code)
  local corpus = M.corpus(only_code)
  local items = {}
  for i = 1, n do
    items[#items + 1] = item(M.topic, function()
      local src = corpus[rand(#corpus)]
      return (i % 3 == 0 and M.edit(src) or M.move(src)) or M.move(src)
    end)
  end
  return items
end

-- Practice on the file you are in: the lines around the cursor.
function M.here(buf, win, n)
  buf, win = buf or 0, win or 0
  local h = engine.practice_height() - 2
  local row = vim.api.nvim_win_get_cursor(win)[1]
  local total = vim.api.nvim_buf_line_count(buf)
  local first = math.max(1, math.min(row - math.floor(h / 2), total - h + 1))
  local lines = vim.api.nvim_buf_get_lines(buf, first - 1, first - 1 + h, false)
  local ft = vim.bo[buf].filetype
  local lang = ft ~= "" and (vim.treesitter.language.get_lang(ft) or ft) or nil
  if lang and not engine.langs[lang] then
    engine.langs[lang] =
      { cs = vim.bo[buf].commentstring ~= "" and vim.bo[buf].commentstring or "# %s", sw = vim.bo[buf].shiftwidth }
  end
  local src = { lines = lines, lang = lang }
  local items = {}
  for i = 1, n or 10 do
    items[#items + 1] = item(M.here_topic, function()
      return (i % 2 == 0 and M.edit(src) or M.move(src)) or M.move(src)
    end)
  end
  return items, src
end

return M

-- The parts of running an exercise that need no window: grades, keys,
-- the text of an exercise, whether its goal is reached, languages, loading
-- it into a buffer. engine.lua has these too (it copies them in).
local M = {}

M.stars = { perfect = "★★★", good = "★★☆", done = "★☆☆", missed = "☆☆☆" }

-- Grades: keys against the par (the shortest way). Hints cap them: the
-- next step shown at ★★☆, the whole way at ★☆☆. (hint: 0-2; true = 1)
function M.grade(keys, par, hint)
  hint = hint == true and 1 or hint or 0
  local g
  if keys <= par then
    g = "perfect"
  elseif keys <= par + math.max(2, math.ceil(par * 0.5)) then
    g = "good"
  else
    g = "done"
  end
  if hint >= 2 then
    g = "done"
  elseif hint >= 1 and g == "perfect" then
    g = "good"
  end
  return g
end

-- The keys in a key string: <Esc>, <CR>, <C-v> are one each.
function M.tokens(s)
  local out, i = {}, 1
  while i <= #s do
    local t = s:match("^<[^<>]+>", i) or s:sub(i, i)
    out[#out + 1] = t
    i = i + #t
  end
  return out
end

-- A key event to leave out of the count: which-key's trigger, which takes
-- the key and types it again (the second event is the one that counts).
function M.relayed(key, typed)
  if not vim.fn.keytrans(key):match("^<t_") then
    return false
  end
  local m = vim.fn.maparg(typed, vim.api.nvim_get_mode().mode:sub(1, 1), false, true)
  return (m.desc or ""):match("which%-key") ~= nil
end

function M.keycount(s)
  return #M.tokens(s)
end

-- The text of an exercise without its markers: lines, where you start
-- ({ row 1-based, col 0-based }), the target, the expected lines.
function M.parse(ex)
  if ex.parsed then -- (made on the spot: already plain)
    return ex.parsed
  end
  local lines, start, target = {}, nil, nil
  for row, raw in ipairs(vim.split(ex.text, "\n", { plain = true })) do
    local line = raw
    for _ = 1, 2 do
      local s, e, m = line:find("{([ct])}")
      if s then
        line = line:sub(1, s - 1) .. line:sub(e + 1)
        if m == "c" then
          start = { row, s - 1 }
        else
          target = { row, s - 1 }
        end
      end
    end
    lines[row] = line
  end
  local expected = ex.expected and vim.split(ex.expected, "\n", { plain = true }) or nil
  return { lines = lines, start = start or { 1, 0 }, target = target, expected = expected }
end

function M.par(ex)
  return M.keycount(ex.solution)
end

-- Is the goal reached in buf / win?
function M.reached(ex, parsed, buf, win)
  if ex.kind == "move" then
    local pos = vim.api.nvim_win_get_cursor(win)
    local t = parsed.target
    if ex.check == "row" then
      return pos[1] == t[1]
    end
    return pos[1] == t[1] and pos[2] == t[2]
  end
  local now = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  return vim.deep_equal(now, parsed.expected)
end

-- Languages: indent and comment string as their files have them.
M.langs = {
  lua = { cs = "-- %s", sw = 2 },
  python = { cs = "# %s", sw = 4 },
  javascript = { cs = "// %s", sw = 2 },
  typescript = { cs = "// %s", sw = 2 },
  java = { cs = "// %s", sw = 2 },
  go = { cs = "// %s", sw = 4, tabs = true },
  html = { cs = "<!-- %s -->", sw = 2 },
  yaml = { cs = "# %s", sw = 2 },
}

-- Highlight the buffer as `lang` (treesitter, or the old syntax files when
-- there is no parser) without giving it that filetype: no language server,
-- linter or formatter attaches to a practice buffer.
function M.set_lang(buf, lang)
  local o = M.langs[lang] or { cs = "# %s", sw = 2 }
  local bo = vim.bo[buf]
  bo.commentstring, bo.shiftwidth, bo.tabstop = o.cs, o.sw, o.sw
  bo.expandtab = not o.tabs
  bo.autoindent, bo.smartindent, bo.cindent, bo.indentexpr = true, false, false, ""
  if vim.b[buf].keydojo_lang == (lang or "") then
    return
  end
  vim.b[buf].keydojo_lang = lang or ""
  pcall(vim.treesitter.stop, buf)
  bo.syntax = ""
  if lang then
    if not pcall(vim.treesitter.start, buf, lang) then
      bo.syntax = lang
    end
  end
end

-- Put the exercise in the buffer (no undo history: u can't take the text
-- back to before it) and run its setup keys.
function M.load(ex, parsed, buf, win)
  vim.bo[buf].modifiable = true
  M.set_lang(buf, ex.lang)
  local ul = vim.bo[buf].undolevels
  vim.bo[buf].undolevels = -1
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, parsed.lines)
  vim.bo[buf].undolevels = ul
  vim.api.nvim_win_set_cursor(win, parsed.start)
  vim.fn.setreg("/", "")
  if ex.setup then
    vim.api.nvim_win_call(win, function()
      vim.cmd("normal " .. vim.keycode(ex.setup))
    end)
    if not ex.keep_cursor then -- (a jump exercise starts where the setup left you)
      vim.api.nvim_win_set_cursor(win, { math.min(parsed.start[1], vim.api.nvim_buf_line_count(buf)), parsed.start[2] })
    end
  end
end

return M

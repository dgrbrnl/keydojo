-- Running exercises: a lesson card, then each exercise in a real buffer.
-- Two windows: the card on top (the goal, your keys against the par, after
-- it the shortest way and why) and the practice buffer under it, where you
-- use Neovim as always. The result is checked, not the keys: any way that
-- gets there counts. Keys while practising:
--   <Leader>h hint · <Leader>r start the exercise again · <Leader>n skip ·
--   <Leader>q stop (F1 F2 F3 F10 too, where the keyboard sends them: on a
--   Mac they are brightness and media keys unless fn is held)
--   after one is done: Enter next
local store = require("keydojo.store")
local M = {}

-- grades: keys against the par (the shortest way)
function M.grade(keys, par, hinted)
  local g
  if keys <= par then
    g = "perfect"
  elseif keys <= par + math.max(2, math.ceil(par * 0.5)) then
    g = "good"
  else
    g = "done"
  end
  if hinted and g == "perfect" then
    g = "good"
  end
  return g
end

M.stars = { perfect = "★★★", good = "★★☆", done = "★☆☆", missed = "☆☆☆" }

-- Keystrokes in a key string: <Esc>, <CR>, <C-v> count as one.
function M.keycount(s)
  local n, i = 0, 1
  while i <= #s do
    local special = s:match("^<[^<>]+>", i)
    if special then
      i = i + #special
    else
      i = i + 1
    end
    n = n + 1
  end
  return n
end

-- The text of an exercise without its markers: lines, where you start
-- ({ row 1-based, col 0-based }), the target, the expected lines.
function M.parse(ex)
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

-- Put the exercise in the buffer (no undo history: u can't take the text
-- back to before it) and run its setup keys.
function M.load(ex, parsed, buf, win)
  vim.bo[buf].modifiable = true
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
    vim.api.nvim_win_set_cursor(win, { math.min(parsed.start[1], vim.api.nvim_buf_line_count(buf)), parsed.start[2] })
  end
end

-- UI ------------------------------------------------------------------------

local ns = vim.api.nvim_create_namespace("keydojo")
local keys_ns = vim.api.nvim_create_namespace("keydojo_keys")
local ui -- { info_buf, info_win, buf, win, session, i, ex, parsed, keys, hinted, done, card }

-- The target in its own colour (warning orange, from the colour scheme), not
-- one a cursor may have: IncSearch is often the cursor's colour.
local function color(group, attr)
  local h = vim.api.nvim_get_hl(0, { name = group, link = false })
  return h[attr]
end
local function hl()
  local orange = color("DiagnosticWarn", "fg") or 0xff9e3b
  local bg = color("Normal", "bg") or 0x000000
  vim.api.nvim_set_hl(0, "KeyDojoTarget", { default = true, bg = orange, fg = bg, bold = true })
  vim.api.nvim_set_hl(0, "KeyDojoTargetLine", { default = true, underline = true, sp = orange, bold = true })
  vim.api.nvim_set_hl(0, "KeyDojoMark", { default = true, fg = orange, bold = true })
  vim.api.nvim_set_hl(0, "KeyDojoKey", { default = true, link = "Special" })
end

local function set_info(rows)
  if not (ui and vim.api.nvim_buf_is_valid(ui.info_buf)) then
    return
  end
  local lines, hls = {}, {}
  for i, segs in ipairs(rows) do
    local text, col = "", 0
    for _, s in ipairs(segs) do
      text = text .. s[1]
      if s[2] then
        hls[#hls + 1] = { i - 1, col, col + #s[1], s[2] }
      end
      col = col + #s[1]
    end
    lines[i] = text
  end
  vim.bo[ui.info_buf].modifiable = true
  vim.api.nvim_buf_set_lines(ui.info_buf, 0, -1, false, lines)
  vim.bo[ui.info_buf].modifiable = false
  vim.api.nvim_buf_clear_namespace(ui.info_buf, ns, 0, -1)
  for _, h in ipairs(hls) do
    vim.api.nvim_buf_set_extmark(ui.info_buf, ns, h[1], h[2], { end_col = h[3], hl_group = h[4] })
  end
  if vim.api.nvim_win_is_valid(ui.info_win) then
    local h = math.max(3, vim.api.nvim_win_text_height(ui.info_win, {}).all)
    vim.api.nvim_win_set_height(ui.info_win, h)
    local c = vim.api.nvim_win_get_config(ui.info_win)
    if vim.api.nvim_win_is_valid(ui.win) then
      vim.api.nvim_win_set_config(ui.win, { relative = "editor", row = c.row + h + 2, col = c.col })
    end
  end
end

local function header()
  local item = ui.session.items[ui.i]
  local tag = item.review and "  ↻ review" or ""
  return {
    { ("  %s"):format(item.topic.title), "Title" },
    { ("   %d/%d"):format(ui.i, #ui.session.items), "Comment" },
    { tag, "DiagnosticWarn" },
  }
end

-- how the leader key reads: "Space h", "\\h", ",h"
local function lead(k)
  local l = vim.g.mapleader or "\\"
  return (l == " " and "Space " or l) .. k
end
M.lead = lead

local function show_task()
  local ex = ui.ex
  local rows = { header(), { { "  " .. ex.goal, "Normal" } } }
  if ex.kind == "edit" then
    for i, l in ipairs(ui.parsed.expected) do
      rows[#rows + 1] = { { i == 1 and "  want  " or "        ", "Comment" }, { l, "KeyDojoMark" } }
    end
  else
    rows[#rows + 1] = {
      { "  you: ", "Comment" },
      { "the cursor", "Cursor" },
      { "   go to: ", "Comment" },
      { " target ", "KeyDojoTarget" },
    }
  end
  vim.list_extend(rows, {
    {
      { "  keys ", "Comment" },
      { tostring(ui.keys), ui.keys > M.par(ex) and "DiagnosticWarn" or "DiagnosticOk" },
      { ("   par %d"):format(M.par(ex)), "Comment" },
      { ui.hint_shown and ("   hint: " .. (ex.hint or "")) or "", "DiagnosticInfo" },
    },
    {
      {
        ("  %s hint · %s again · %s skip · %s stop"):format(lead("h"), lead("r"), lead("n"), lead("q")),
        "Comment",
      },
    },
  })
  set_info(rows)
end

local function lesson_card(topic)
  local rows = { { { "  " .. topic.title, "Title" } }, { { "" } } }
  for _, l in ipairs(topic.intro) do
    rows[#rows + 1] = { { "  " .. l } }
  end
  rows[#rows + 1] = { { "" } }
  for _, k in ipairs(topic.keys) do
    rows[#rows + 1] = { { ("  %-16s"):format(k[1]), "KeyDojoKey" }, { k[2], "Comment" } }
  end
  rows[#rows + 1] = { { "" } }
  rows[#rows + 1] = { { "  Enter start · " .. lead("q") .. " stop", "Comment" } }
  return rows
end

local start_item -- (forward)

local function finish_session()
  local s = ui.session
  local n, perfect, keys, par = 0, 0, 0, 0
  for _, r in ipairs(s.results) do
    n = n + 1
    perfect = perfect + (r.grade == "perfect" and 1 or 0)
    if r.keys then
      keys, par = keys + r.keys, par + r.par
    end
  end
  ui.card = "end"
  vim.bo[ui.buf].modifiable = true
  vim.api.nvim_buf_set_lines(ui.buf, 0, -1, false, { "" })
  vim.bo[ui.buf].modifiable = false
  local eff = keys > 0 and math.floor(par / keys * 100 + 0.5) or 0
  set_info({
    { { "  Session done", "Title" } },
    { { ("  %d exercises · %d perfect · keys at %d%% of the shortest"):format(n, perfect, eff) } },
    { { ("  streak %d day%s"):format(store.streak(), store.streak() == 1 and "" or "s"), "DiagnosticOk" } },
    { { "  Enter close · :KeyDojoStats for your progress", "Comment" } },
  })
  if s.on_done then
    s.on_done(s.results)
  end
end

local function next_item()
  ui.i = ui.i + 1
  if ui.i > #ui.session.items then
    return finish_session()
  end
  start_item()
end

local function complete(skipped)
  if ui.done then
    return
  end
  ui.done = true
  local ex, par = ui.ex, M.par(ui.ex)
  local grade = skipped and "missed" or M.grade(ui.keys, par, ui.hint_shown)
  store.record(ex.id, grade, not skipped and ui.keys or nil, par)
  table.insert(ui.session.results, { id = ex.id, grade = grade, keys = not skipped and ui.keys or nil, par = par })
  vim.bo[ui.buf].modifiable = false
  local result = skipped and { { "  skipped", "DiagnosticWarn" } }
    or {
      { "  " .. M.stars[grade] .. "  ", grade == "perfect" and "DiagnosticOk" or "DiagnosticWarn" },
      { ("%d keys"):format(ui.keys) },
      { ("   par %d"):format(par), "Comment" },
    }
  set_info({
    header(),
    result,
    { { "  shortest: ", "Comment" }, { ex.solution, "KeyDojoKey" } },
    { { "  " .. ex.why } },
    { { "  Enter next · " .. lead("r") .. " try again", "Comment" } },
  })
end

local function check()
  if not ui or ui.done or ui.card or not ui.ex then
    return
  end
  local mode = vim.api.nvim_get_mode().mode
  if mode ~= "n" then
    return
  end
  if M.reached(ui.ex, ui.parsed, ui.buf, ui.win) then
    vim.schedule(function()
      complete(false)
    end)
  end
end

start_item = function()
  local item = ui.session.items[ui.i]
  local d = store.load()
  -- a topic's lesson card the first time
  if not d.intro[item.topic.id] and not item.review then
    d.intro[item.topic.id] = true
    store.save()
    ui.card = "lesson"
    vim.bo[ui.buf].modifiable = true
    vim.api.nvim_buf_set_lines(ui.buf, 0, -1, false, { "" })
    vim.bo[ui.buf].modifiable = false
    set_info(lesson_card(item.topic))
    return
  end
  ui.card = nil
  ui.ex, ui.parsed = item.ex, M.parse(item.ex)
  ui.keys, ui.hint_shown, ui.done = 0, false, false
  ui.counting = false
  M.load(ui.ex, ui.parsed, ui.buf, ui.win)
  vim.api.nvim_buf_clear_namespace(ui.buf, ns, 0, -1)
  if ui.ex.kind == "move" and ui.parsed.target then
    local t = ui.parsed.target
    local line = vim.api.nvim_buf_get_lines(ui.buf, t[1] - 1, t[1], false)[1] or ""
    if ui.ex.check == "row" or #line == 0 then
      -- a whole line: underlined, marked at the end
      vim.api.nvim_buf_set_extmark(ui.buf, ns, t[1] - 1, 0, {
        line_hl_group = "KeyDojoTargetLine",
        virt_text = { { "  ◀ target line", "KeyDojoMark" } },
        virt_text_pos = "eol",
      })
    else
      -- one character: its own colour, an arrow under it
      vim.api.nvim_buf_set_extmark(ui.buf, ns, t[1] - 1, t[2], {
        end_col = t[2] + 1,
        hl_group = "KeyDojoTarget",
        priority = 200,
        virt_lines = {
          { { string.rep(" ", vim.fn.strdisplaywidth(line:sub(1, t[2]))) .. "▲ target", "KeyDojoMark" } },
        },
      })
    end
  end
  show_task()
  ui.counting = true
end

-- Every key you type in the practice buffer counts (not F1-F3, F10, Enter
-- between exercises).
local control = { ["<F1>"] = true, ["<F2>"] = true, ["<F3>"] = true, ["<F10>"] = true }
local function on_key(key, typed)
  if not ui or not ui.counting or ui.done or ui.card then
    return
  end
  if vim.api.nvim_get_current_buf() ~= ui.buf then
    return
  end
  -- only keys you typed: . and @a replay keys, % and others feed some, and
  -- those come here without a typed key
  if not typed or typed == "" then
    return
  end
  local k = vim.fn.keytrans(typed)
  if k == "" or control[k] or k:match("^<.*Mouse") or k:match("^<Scroll") then
    return
  end
  -- (a mapping arrives as one event with all its keys typed: <Space>h, gcc)
  ui.keys = ui.keys + M.keycount(k)
  -- (after the key has done its work: the count, and whether that did it)
  vim.schedule(function()
    if ui and not ui.done and not ui.card then
      show_task()
      check()
    end
  end)
end

function M.close()
  if not ui then
    return
  end
  vim.on_key(nil, keys_ns)
  for _, w in ipairs({ ui.win, ui.info_win }) do
    if w and vim.api.nvim_win_is_valid(w) then
      vim.api.nvim_win_close(w, true)
    end
  end
  ui = nil
end

-- session: { items = { { topic, ex, review } }, results = {}, on_done }
function M.run(session)
  M.close()
  hl()
  session.results = session.results or {}
  ui = { session = session, i = 1 }
  local width = math.min(84, vim.o.columns - 4)
  local col = math.floor((vim.o.columns - width) / 2)
  local row = math.max(1, math.floor(vim.o.lines / 2) - 10)
  ui.info_buf = vim.api.nvim_create_buf(false, true)
  vim.bo[ui.info_buf].bufhidden = "wipe"
  vim.bo[ui.info_buf].filetype = "keydojo_info"
  ui.info_win = vim.api.nvim_open_win(ui.info_buf, false, {
    relative = "editor",
    row = row,
    col = col,
    width = width,
    height = 4,
    style = "minimal",
    border = "rounded",
    title = " keydojo ",
    title_pos = "center",
    focusable = false,
    zindex = 150,
  })
  vim.wo[ui.info_win].wrap = true
  ui.buf = vim.api.nvim_create_buf(false, true)
  vim.bo[ui.buf].bufhidden = "wipe"
  vim.bo[ui.buf].filetype = "keydojo"
  vim.b[ui.buf].completion = false
  vim.b[ui.buf].copilot_disabled = true
  vim.b[ui.buf].minipairs_disable = true
  vim.b[ui.buf].autoformat = false
  vim.bo[ui.buf].textwidth = 0
  vim.bo[ui.buf].shiftwidth = 2
  vim.bo[ui.buf].expandtab = true
  ui.win = vim.api.nvim_open_win(ui.buf, true, {
    relative = "editor",
    row = row + 6,
    col = col,
    width = width,
    height = 10,
    style = "minimal",
    border = "rounded",
    zindex = 150,
  })
  vim.wo[ui.win].number = true
  vim.wo[ui.win].relativenumber = true
  vim.wo[ui.win].wrap = false
  vim.wo[ui.win].spell = false
  vim.wo[ui.win].cursorline = true
  local buf = ui.buf
  local function map(lhs, fn)
    vim.keymap.set("n", lhs, fn, { buffer = buf, nowait = true })
  end
  local function hint()
    if ui and ui.ex and not ui.done and not ui.card then
      ui.keys = math.max(0, ui.keys - (ui.uncount or 0))
      ui.hint_shown = true
      show_task()
    end
  end
  local function again()
    if ui and ui.ex and ui.card ~= "end" then
      ui.card = nil
      start_item()
    end
  end
  local function skip()
    if ui and ui.ex and not ui.done and not ui.card then
      complete(true)
    end
  end
  -- the leader keys (not counted: the hint takes its two keys back)
  for k, fn in pairs({ h = hint, r = again, n = skip, q = M.close }) do
    map("<Leader>" .. k, function()
      if ui then
        ui.uncount = 2
      end
      fn()
      if ui then
        ui.uncount = nil
      end
    end)
  end
  map("<F1>", hint)
  map("<F2>", again)
  map("<F3>", skip)
  map("<F10>", M.close)
  -- Enter: start after a lesson card, next after a finished exercise; while
  -- practising it is a normal Enter (a search, a :command)
  vim.keymap.set("n", "<CR>", function()
    if ui and ui.card == "lesson" then
      ui.card = nil
      local item = ui.session.items[ui.i]
      item.review = item.review -- (the card is not shown again)
      return start_item()
    elseif ui and ui.card == "end" then
      return M.close()
    elseif ui and ui.done then
      return next_item()
    end
    return vim.api.nvim_feedkeys(vim.keycode("<CR>"), "n", false)
  end, { buffer = buf, nowait = true })
  vim.api.nvim_create_autocmd({ "CursorMoved", "TextChanged", "InsertLeave", "ModeChanged" }, {
    buffer = buf,
    callback = function()
      vim.schedule(check)
    end,
  })
  local mine = ui
  vim.api.nvim_create_autocmd("BufWipeout", {
    buffer = buf,
    once = true,
    callback = function()
      vim.schedule(function()
        if ui == mine then -- (not a session started since)
          M.close()
        end
      end)
    end,
  })
  vim.on_key(on_key, keys_ns)
  start_item()
  return ui
end

function M.state()
  return ui
end

return M

-- Running exercises: a lesson card, then each exercise in a real buffer.
-- Two windows, centred together:
--   the card     the goal, the session's dots, your keys against the par as
--                you type, the hints; after an exercise the stars, your keys
--                next to the shortest way, and why it works
--   practice     the exercise, highlighted as code when it has a language,
--                with the keys you can use in its border
-- The result is checked, not the keys: any way that gets there counts.
-- Keys while practising (with your leader; F1 F2 F3 F10 too where the
-- keyboard sends them — on a Mac they are media keys unless fn is held):
--   <Leader>h hint (three steps: a nudge, the first keys, the answer)
--   <Leader>r again · <Leader>n skip · <Leader>q stop · Enter next when done
local store = require("keydojo.store")
local M = {}

-- (grades, keys, parse, reached, languages, load: core.lua)
for k, v in pairs(require("keydojo.core")) do
  M[k] = v
end

-- UI ------------------------------------------------------------------------

local ns = vim.api.nvim_create_namespace("keydojo")
local keys_ns = vim.api.nvim_create_namespace("keydojo_keys")
local ui

local function color(group, attr)
  return vim.api.nvim_get_hl(0, { name = group, link = false })[attr]
end

-- a colour f of the way from b to a
local function mix(a, b, f)
  local function ch(x, sh)
    return math.floor(x / 2 ^ sh) % 256
  end
  local out = 0
  for _, sh in ipairs({ 16, 8, 0 }) do
    out = out + math.floor(ch(a, sh) * f + ch(b, sh) * (1 - f) + 0.5) * 2 ^ sh
  end
  return out
end

-- Ghosts: where the cursor will be (a hint) or has been (a replay). A
-- path is the cursor positions a key string goes through, a count of a
-- simple motion one hop at a time (3w: three hops).
local ghost_ns = vim.api.nvim_create_namespace("keydojo_ghost")
local ghost_timer
M.ghost_ms = 260

local function ghost_stop()
  if ghost_timer then
    ghost_timer:stop()
    ghost_timer:close()
    ghost_timer = nil
  end
end

local function ghost_clear()
  ghost_stop()
  if ui and ui.buf and vim.api.nvim_buf_is_valid(ui.buf) then
    vim.api.nvim_buf_clear_namespace(ui.buf, ghost_ns, 0, -1)
  end
end
M.ghost_clear = ghost_clear

local function ghost_at(pos, group, label)
  local line = vim.api.nvim_buf_get_lines(ui.buf, pos[1] - 1, pos[1], false)[1]
  if not line then
    return
  end
  local col = math.min(pos[2], #line)
  if pos[2] < #line then
    vim.api.nvim_buf_set_extmark(
      ui.buf,
      ghost_ns,
      pos[1] - 1,
      col,
      { end_col = col + 1, hl_group = group, priority = 250 }
    )
  else -- (an empty line, or past its end)
    vim.api.nvim_buf_set_extmark(ui.buf, ghost_ns, pos[1] - 1, col, {
      virt_text = { { " ", group } },
      virt_text_pos = "overlay",
      priority = 250,
    })
  end
  if label then
    vim.api.nvim_buf_set_extmark(ui.buf, ghost_ns, pos[1] - 1, 0, {
      virt_text = { { "  " .. label, "KeyDojoGhostText" } },
      virt_text_pos = "eol",
    })
  end
end

function M.path(lines, start, keys)
  local gen = require("keydojo.gen")
  local out, done = {}, ""
  for _, st in ipairs(require("keydojo.explain").steps(keys, { merge = false })) do
    local n, m = st[1]:match("^(%d+)([hjklwbeWBE{}])$")
    local hops = n and tonumber(n) or 1
    for _ = 1, hops do
      done = done .. (n and m or st[1])
      local _, pos = gen.play(lines, start, done)
      local last = out[#out]
      if not last or last[1] ~= pos[1] or last[2] ~= pos[2] then
        out[#out + 1] = pos
      end
    end
  end
  return out
end

-- The path drawn hop by hop: the hops so far faint, the newest bright;
-- after a pause it starts again, until you type a key.
local function ghost_show(path, label)
  ghost_clear()
  if #path == 0 then
    return
  end
  if not M.ghost_ms then -- (no animation: the whole path at once)
    for j = 1, #path - 1 do
      ghost_at(path[j], "KeyDojoTrail")
    end
    return ghost_at(path[#path], "KeyDojoGhost", label)
  end
  local i = 0
  local from = vim.api.nvim_win_get_cursor(ui.win)
  local tick = vim.b[ui.buf].changedtick
  ghost_timer = vim.uv.new_timer()
  ghost_timer:start(
    0,
    M.ghost_ms,
    vim.schedule_wrap(function()
      if not ghost_timer or not ui or ui.done or not vim.api.nvim_buf_is_valid(ui.buf) then
        return ghost_stop()
      end
      -- you moved or changed something: the ghost has done its job
      local now = vim.api.nvim_win_get_cursor(ui.win)
      if now[1] ~= from[1] or now[2] ~= from[2] or vim.b[ui.buf].changedtick ~= tick then
        return ghost_clear()
      end
      i = i + 1
      if i > #path + 5 then -- (a pause at the end, then again)
        i = 1
      end
      vim.api.nvim_buf_clear_namespace(ui.buf, ghost_ns, 0, -1)
      local k = math.min(i, #path)
      for j = 1, k - 1 do
        ghost_at(path[j], "KeyDojoTrail")
      end
      ghost_at(path[k], "KeyDojoGhost", k == #path and label or nil)
    end)
  )
end

-- The target breathes: its amber fades in and out (M.breathe seconds a
-- breath; false: still), so the eye stays on it.
M.breathe = 1.6
local pulse
local function pulse_stop()
  if pulse then
    pulse:stop()
    pulse:close()
    pulse = nil
  end
  if M.colors then -- (back to solid)
    vim.api.nvim_set_hl(
      0,
      "KeyDojoTarget",
      { bg = M.colors.orange, fg = M.colors.bg, bold = true, underline = true, sp = M.colors.bg }
    )
  end
end
M.pulse_stop = pulse_stop

local function pulse_start()
  pulse_stop()
  if not M.breathe or not M.colors then
    return
  end
  local t0 = vim.uv.hrtime()
  pulse = vim.uv.new_timer()
  pulse:start(
    0,
    50,
    vim.schedule_wrap(function()
      if not pulse then
        return
      end
      if not ui or ui.done or ui.card then
        return pulse_stop()
      end
      local phase = ((vim.uv.hrtime() - t0) / 1e9 % M.breathe) / M.breathe
      local f = 0.2 + 0.8 * (0.5 - 0.5 * math.cos(2 * math.pi * phase))
      local c = M.colors
      vim.api.nvim_set_hl(0, "KeyDojoTarget", {
        bg = mix(c.orange, c.bg, f),
        fg = f > 0.55 and c.bg or c.orange, -- (readable on dark and on bright)
        bold = true,
        underline = true,
        sp = f > 0.55 and c.bg or c.orange,
      })
    end)
  )
end

-- The target in its own colour (warning orange from the colour scheme), not
-- one a cursor may have: IncSearch is often the cursor's colour.
local function hl()
  local orange = color("DiagnosticWarn", "fg") or 0xff9e3b
  local bg = color("Normal", "bg") or 0x000000
  local set = function(name, val)
    val.default = true
    vim.api.nvim_set_hl(0, name, val)
  end
  -- (underlined too: the shape tells it apart, not only the colour)
  set("KeyDojoTarget", { bg = orange, fg = bg, bold = true, underline = true, sp = bg })
  -- a line: amber mixed into the background, the text still readable
  M.colors = { orange = orange, bg = bg }
  set("KeyDojoTargetLine", { bg = mix(orange, bg, 0.28) })
  set("KeyDojoTargetRow", { bg = mix(orange, bg, 0.1) })
  set("KeyDojoTargetNr", { fg = orange, bold = true })
  set("KeyDojoMark", { fg = orange, bold = true })
  set("KeyDojoWant", { fg = orange })
  set("KeyDojoCursorTag", color("Cursor", "bg") and { link = "Cursor" } or { link = "Visual" })
  set("KeyDojoKey", { link = "Special" })
  set("KeyDojoGoal", { link = "Title" })
  set("KeyDojoDim", { link = "Comment" })
  set("KeyDojoGood", { link = "DiagnosticOk" })
  set("KeyDojoMeh", { link = "DiagnosticWarn" })
  set("KeyDojoBad", { link = "DiagnosticError" })
  set("KeyDojoHint", { link = "DiagnosticInfo" })
  set("KeyDojoBackdrop", { bg = 0x000000 })
  -- the hint's ghost cursor and its trail: blue, apart from the amber target
  local blue = color("DiagnosticInfo", "fg") or 0x7aa2f7
  set("KeyDojoGhost", { bg = blue, fg = bg, bold = true })
  set("KeyDojoTrail", { bg = mix(blue, bg, 0.3) })
  set("KeyDojoGhostText", { fg = blue, italic = true })
  set("KeyDojoNow", { fg = bg, bg = blue, bold = true })
end

-- how the leader key reads: "Space h", "\h", ",h"
local function lead(k)
  local l = vim.g.mapleader or "\\"
  return (l == " " and "Space " or l) .. k
end
M.lead = lead

local function width()
  return math.min(88, vim.o.columns - 4)
end

local function seg_width(segs)
  local w = 0
  for _, s in ipairs(segs) do
    w = w + vim.fn.strdisplaywidth(s[1])
  end
  return w
end

-- a row with `right` pushed to the right edge
local function spread(left, right)
  local pad = width() - 2 - seg_width(left) - seg_width(right)
  local row = vim.list_extend({}, left)
  row[#row + 1] = { string.rep(" ", math.max(2, pad)) }
  return vim.list_extend(row, right)
end

-- rows of { text, hl } segments into a buffer
local function draw(buf, rows)
  local lines, hls = {}, {}
  for i, segs in ipairs(rows) do
    local text, col = " ", 1
    for _, s in ipairs(segs) do
      text = text .. s[1]
      if s[2] then
        hls[#hls + 1] = { i - 1, col, col + #s[1], s[2] }
      end
      col = col + #s[1]
    end
    lines[i] = text
  end
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  for _, h in ipairs(hls) do
    vim.api.nvim_buf_set_extmark(buf, ns, h[1], h[2], { end_col = h[3], hl_group = h[4] })
  end
end

-- Both windows, centred together; the card as tall as its text, the
-- practice window as tall as the exercise.
-- The windows keep one size the whole session: the card tall enough for a
-- goal, the wanted text (up to 6 lines), the keys, a note and a hint; the
-- practice window for the longest exercise, while you work on it and after.
M.card_height = 10

function M.practice_height()
  local most = 0
  for _, t in ipairs(require("keydojo.lessons")) do
    for _, ex in ipairs(t.exercises) do
      local p = M.parse(ex)
      most = math.max(most, #p.lines + (ex.kind == "move" and 1 or 0), p.expected and #p.expected or 0, #t.keys)
    end
  end
  return most + 2 -- (room for a line or two more while you work)
end

local function sizes()
  local room = vim.o.lines - vim.o.cmdheight - 6 -- (borders, a status line)
  local card, prac = M.card_height, M.practice_height()
  if card + prac > room then
    prac = math.max(5, room - card)
    card = math.max(5, math.min(card, room - prac))
  end
  return card, prac
end

-- Both windows, centred together, at their fixed sizes.
local function layout()
  if not (ui and vim.api.nvim_win_is_valid(ui.info_win) and vim.api.nvim_win_is_valid(ui.win)) then
    return
  end
  local w = width()
  local card_h, prac_h = sizes()
  ui.card_h, ui.prac_h = card_h, prac_h
  local row = math.max(0, math.floor((vim.o.lines - card_h - prac_h - 4) / 2) - 1)
  local col = math.floor((vim.o.columns - w - 2) / 2)
  vim.api.nvim_win_set_config(ui.info_win, { relative = "editor", row = row, col = col, width = w, height = card_h })
  vim.api.nvim_win_set_config(ui.win, {
    relative = "editor",
    row = row + card_h + 2,
    col = col,
    width = w,
    height = prac_h,
  })
end

local function titles(card, practice, footer)
  local function chunks(s, group)
    return s and { { " " .. s .. " ", group } } or nil
  end
  vim.api.nvim_win_set_config(ui.info_win, { title = chunks(card, "FloatTitle"), title_pos = "center" })
  vim.api.nvim_win_set_config(ui.win, {
    title = chunks(practice, "KeyDojoDim") or "",
    title_pos = "left",
    footer = chunks(footer, "KeyDojoDim") or "",
    footer_pos = "right",
  })
end

local function set_card(rows)
  if ui and vim.api.nvim_buf_is_valid(ui.info_buf) then
    draw(ui.info_buf, rows)
    layout()
  end
end

-- the session as dots: ● ★★★, ◐ ★★☆, ○ ★☆☆, ✕ skipped, ◉ now, · to come
local dot = {
  perfect = { "●", "KeyDojoGood" },
  good = { "◐", "KeyDojoGood" },
  done = { "○", "KeyDojoMeh" },
  missed = { "✕", "KeyDojoBad" },
}
local function dots()
  local items = ui.session.items
  local count = { (" %d/%d"):format(math.min(ui.i, #items), #items), "KeyDojoDim" }
  if #items > 24 then
    return { count }
  end
  local segs = {}
  for i = 1, #items do
    local g = ui.session.grades[i]
    segs[#segs + 1] = g and dot[g] or i == ui.i and { "◉", "KeyDojoKey" } or { "·", "KeyDojoDim" }
  end
  segs[#segs + 1] = count
  return segs
end

-- what you typed, the latest part when it is long
local function typed()
  local s = table.concat(ui.typed)
  if vim.fn.strchars(s) > 34 then
    s = "…" .. vim.fn.strcharpart(s, vim.fn.strchars(s) - 33)
  end
  return s
end

local function hint_text(ex, level)
  local g = ui.guide
  if level == 1 then
    if g then
      return "next  ", ("%s  %s"):format(g.first[1], g.first[2])
    end
    return "hint  ", ex.hint or ""
  end
  if g and g.keys ~= ex.solution then
    return "from here  ", g.keys
  end
  return "answer  ", ex.solution
end

-- What the hint shows on the text: from where the cursor is now, the way
-- there (the solver's, for a move; the solution, while an edit's text and
-- cursor are as they started); the first step, or all of it with the
-- answer, played by a ghost cursor.
local function guide()
  local ex = ui.ex
  local lines = vim.api.nvim_buf_get_lines(ui.buf, 0, -1, false)
  local cur = vim.api.nvim_win_get_cursor(ui.win)
  local keys
  local untouched = ui.base
    and vim.deep_equal(lines, ui.base)
    and cur[1] == ui.parsed.start[1]
    and cur[2] == ui.parsed.start[2]
  if untouched then -- (as it started: the lesson's own way)
    keys = ex.solution
  elseif ex.kind == "move" and ui.parsed.target then -- (moved: the way from here)
    keys = require("keydojo.solver").solve(lines, cur, { ui.parsed.target })
  end
  ui.guide = nil
  if not keys or keys == "" then
    return ghost_clear()
  end
  local steps = require("keydojo.explain").steps(keys, { merge = false })
  ui.guide = { first = steps[1], keys = keys }
  local show = ui.hint_level >= 2 and keys or steps[1][1]
  local path = M.path(lines, cur, show)
  ghost_show(path, ui.hint_level >= 2 and "← the way" or ("← " .. steps[1][1]))
end

local FOOT_TASK = function()
  return ("%s hint · %s pause · %s again · %s skip · %s stop"):format(
    lead("h"),
    lead("p"),
    lead("r"),
    lead("n"),
    lead("q")
  )
end

local function show_task()
  local ex, par = ui.ex, M.par(ui.ex)
  local item = ui.session.items[ui.i]
  local goal = { { ex.goal, "KeyDojoGoal" } }
  if item.weak then
    goal[#goal + 1] = { "  ◆ keys you miss", "KeyDojoMeh" }
  elseif item.review then
    goal[#goal + 1] = { "  ↻ review", "KeyDojoMeh" }
  end
  local rows = { spread(goal, dots()) }
  if ex.kind == "edit" then
    local start = ui.parsed.lines
    for i, l in ipairs(ui.parsed.expected) do
      if i > 6 then
        rows[#rows + 1] = { { "      …", "KeyDojoDim" } }
        break
      end
      rows[#rows + 1] = {
        { i == 1 and "want  " or "      ", "KeyDojoDim" },
        { l, start[i] == l and "KeyDojoDim" or "KeyDojoWant" },
      }
    end
  else
    rows[#rows + 1] = {
      { "you ", "KeyDojoDim" },
      { " cursor ", "KeyDojoCursorTag" },
      { "  →  go to ", "KeyDojoDim" },
      { " target ", "KeyDojoTarget" },
      { ex.check == "row" and "  (the line)" or "", "KeyDojoDim" },
    }
  end
  local over = ui.keys > par
  local keys = {
    { "keys ", "KeyDojoDim" },
    { tostring(ui.keys), over and "KeyDojoMeh" or "KeyDojoGood" },
    { (" · par %d"):format(par), "KeyDojoDim" },
  }
  if #ui.typed > 0 then
    keys[#keys + 1] = { "    " .. typed(), "KeyDojoKey" }
  end
  if over then
    keys[#keys + 1] = {
      ("    over par — %s to start again"):format(lead("r")),
      "KeyDojoMeh",
    }
  end
  rows[#rows + 1] = keys
  if ui.note then
    rows[#rows + 1] = { { ui.note, "KeyDojoMeh" } }
  end
  if ui.hint_level > 0 then
    local label, text = hint_text(ex, ui.hint_level)
    rows[#rows + 1] = {
      { label, "KeyDojoDim" },
      { text, ui.hint_level == 2 and "KeyDojoKey" or "KeyDojoHint" },
      {
        ui.hint_level < 2 and ("   · blue: where it takes you · %s the whole way"):format(lead("h"))
          or "   · blue: the way",
        "KeyDojoDim",
      },
    }
  end
  -- the time left, as a bar: when it runs out the answer is shown
  if ui.deadline and ui.session.kind == "sprint" then
    local left = math.max(0, (ui.deadline - vim.uv.hrtime()) / 1e9)
    local n = 0
    for _, r in ipairs(ui.session.results) do
      n = n + (r.grade == "perfect" and 1 or 0)
    end
    rows[#rows + 1] = {
      { "sprint  ", "KeyDojoDim" },
      { ("%d s left"):format(math.ceil(left)), left > 15 and "KeyDojoGood" or "KeyDojoBad" },
      { ("   ★★★ %d"):format(n), "KeyDojoGood" },
      { ("   best %d"):format(((store.load().sprint or {}).best or 0)), "KeyDojoDim" },
    }
  elseif ui.paused then
    rows[#rows + 1] = { { "time  ⏸ paused", "KeyDojoHint" }, { ("   %s to go on"):format(lead("p")), "KeyDojoDim" } }
  elseif ui.deadline then
    local limit = M.time_limit(par, ex)
    local left = math.max(0, (ui.deadline - vim.uv.hrtime()) / 1e9)
    local n = math.floor(left / limit * 20 + 0.5)
    local group = left > limit * 0.5 and "KeyDojoGood" or left > limit * 0.25 and "KeyDojoMeh" or "KeyDojoBad"
    rows[#rows + 1] = {
      { "time  ", "KeyDojoDim" },
      { string.rep("▰", n), group },
      { string.rep("▱", 20 - n), "KeyDojoDim" },
      { ("  %.1f s"):format(left), group },
      {
        (store.get(ex.id) or {}).best_ms and ("   your best %.1f s"):format(store.get(ex.id).best_ms / 1000)
          or "   then the answer is shown",
        "KeyDojoDim",
      },
    }
  end
  if ui.retry then
    rows[#rows + 1] = { { "your turn: do it the way you just saw", "KeyDojoHint" } }
  end
  set_card(rows)
end

local function topic_number(topic)
  local all = require("keydojo.lessons")
  for i, t in ipairs(all) do
    if t == topic then
      return i, #all
    end
  end
  return 0, #all
end

local function lesson_card(topic)
  local i, n = topic_number(topic)
  local rows = {
    spread({ { topic.title, "KeyDojoGoal" } }, { { ("topic %d of %d"):format(i, n), "KeyDojoDim" } }),
    {},
  }
  for _, l in ipairs(topic.intro) do
    rows[#rows + 1] = { { l } }
  end
  rows[#rows + 1] = {}
  rows[#rows + 1] = { { "Enter ▸ start", "KeyDojoKey" }, { "    q stop", "KeyDojoDim" } }
  return rows
end

local function key_table(topic)
  local rows = {}
  for _, k in ipairs(topic.keys) do
    rows[#rows + 1] = { { ("%-16s"):format(k[1]), "KeyDojoKey" }, { k[2], "KeyDojoDim" } }
  end
  return rows
end

-- the practice window shows rows of its own between exercises
local function practice_rows(rows, lang_title)
  M.set_lang(ui.buf, nil)
  vim.wo[ui.win].number, vim.wo[ui.win].relativenumber, vim.wo[ui.win].cursorline = false, false, false
  vim.api.nvim_buf_clear_namespace(ui.buf, ns, 0, -1)
  draw(ui.buf, rows)
  ui.title = lang_title
end

local start_item -- (forward)

-- The clock: each exercise has a few seconds (5, more for longer ways);
-- when they run out the answer is shown, then you try once more.
M.timer = true
M.sprint_pause = 350 -- ms between sprint exercises
function M.time_limit(par, ex)
  local base = math.max(5, math.floor((2 + 0.8 * par) * 2 + 0.5) / 2)
  -- once you have a best time, the clock follows you: 1.6 × it + 1 s
  local e = ex and store.get(ex.id)
  if e and e.best_ms then
    return math.max(3, math.min(base, math.floor((e.best_ms / 1000 * 1.6 + 1) * 2 + 0.5) / 2))
  end
  return base
end
local clock
local function clock_stop()
  if clock then
    clock:stop()
    clock:close()
    clock = nil
  end
end
local complete -- (forward)
local function clock_start()
  clock_stop()
  ui.deadline = nil
  local sprint = ui.session.kind == "sprint"
  if not M.timer and not sprint then -- (a sprint always has its clock)
    return
  end
  if sprint then
    ui.deadline = ui.session.deadline
  else
    ui.deadline = vim.uv.hrtime() + M.time_limit(M.par(ui.ex), ui.ex) * 1e9
  end
  local last
  clock = vim.uv.new_timer()
  clock:start(
    100,
    100,
    vim.schedule_wrap(function()
      if not clock then
        return
      end
      if not ui or ui.card or not ui.deadline or (ui.done and not sprint) then
        return clock_stop()
      end
      if ui.paused then
        return
      end
      local left = (ui.deadline - vim.uv.hrtime()) / 1e9
      if left <= 0 then
        clock_stop()
        if sprint then -- (the sprint is over)
          ui.done = true
          return M.finish()
        end
        return complete("time")
      end
      local shown = math.floor(left * 10)
      if shown ~= last then
        last = shown
        show_task()
      end
    end)
  )
end
M.clock_stop = clock_stop

-- Space p while practising: the clock stops, and goes on from there.
function M.pause()
  if not ui or ui.done or ui.card or not ui.deadline or ui.session.kind == "sprint" then
    return
  end
  if ui.paused then
    ui.deadline = vim.uv.hrtime() + ui.paused
    ui.paused = nil
  else
    ui.paused = ui.deadline - vim.uv.hrtime()
  end
  show_task()
end

-- Keys between exercises (a result, a menu): plain keys, no leader, so no
-- other plugin (a which-key menu on your leader) gets in the way. While
-- you practise they are the keys they always are.
local menu_maps = {}
local function menu(keys)
  if not (ui and vim.api.nvim_buf_is_valid(ui.buf)) then
    return
  end
  for lhs in pairs(menu_maps) do
    pcall(vim.keymap.del, "n", lhs, { buffer = ui.buf })
    if ui.own_maps and ui.own_maps[lhs] then -- (your config remaps it: Neovim's own)
      vim.keymap.set("n", lhs, lhs, { buffer = ui.buf, nowait = true })
    end
  end
  menu_maps = {}
  for lhs, fn in pairs(keys or {}) do
    vim.keymap.set("n", lhs, fn, { buffer = ui.buf, nowait = true })
    menu_maps[lhs] = true
  end
end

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
  ui.card, ui.ex = "end", nil
  local list = {}
  for i, item in ipairs(s.items) do
    if not item.ex then -- (not reached: a sprint's unplayed ones)
      break
    end
    local g = s.grades[i] or "missed"
    list[#list + 1] = {
      { M.stars[g] .. "  ", g == "perfect" and "KeyDojoGood" or g == "missed" and "KeyDojoBad" or "KeyDojoMeh" },
      { item.ex.goal },
      { "   " .. item.topic.title, "KeyDojoDim" },
    }
  end
  practice_rows(list)
  local eff = keys > 0 and math.floor(par / keys * 100 + 0.5) or 0
  local streak = store.streak()
  -- what the session itself has to say (a placement, a sprint's score)
  local said = s.on_done and s.on_done(s.results, s) or nil
  local nxt = M.next_topic()
  ui.next_topic = nxt
  clock_stop()
  vim.fn.setreg("/", "")
  pcall(vim.cmd.nohlsearch)
  titles("keydojo · session done", "results", "n next lesson · r again · t topics · d drill · q close")
  local function act(k, what)
    return { { k, "KeyDojoKey" }, { "  " .. what, "KeyDojoDim" } }
  end
  set_card({
    spread({ { "Session done", "KeyDojoGoal" } }, dots()),
    {
      { ("%d exercises · "):format(n) },
      { ("%d perfect"):format(perfect), "KeyDojoGood" },
      { (" · your keys at %d%% of the shortest"):format(eff) },
      { ("    streak %d day%s"):format(streak, streak == 1 and "" or "s"), "KeyDojoGood" },
    },
    {},
    said and { { said, "KeyDojoHint" } } or {},
    { { "What next?", "KeyDojoGoal" } },
    act("n      ", "next lesson: " .. (nxt and nxt.title or "a drill")),
    act("r      ", "this lesson again"),
    act("t      ", "pick a topic"),
    act("d      ", "a drill: what you know least, and fresh ones"),
    act("q Enter", "close  ·  :KeyDojoStats for your progress"),
  })
  menu({
    n = function()
      M.next_lesson()
    end,
    r = function()
      M.again()
    end,
    t = function()
      M.close()
      require("keydojo").topic()
    end,
    d = function()
      require("keydojo").drill()
    end,
    q = function()
      M.close()
    end,
  })
end

-- After a session: the lesson after the last one practised (or the one
-- you are on, after a day's mix).
function M.next_topic()
  local lessons = require("keydojo.lessons")
  local last
  for _, it in ipairs(ui.session.items) do
    if not it.make and it.topic then
      last = it.topic
    end
  end
  local i = last and topic_number(last) or 0
  if ui.session.kind == "topic" and lessons[i + 1] then
    return lessons[i + 1]
  end
  local cur = require("keydojo.session").current()
  if cur == last and lessons[i + 1] then
    return lessons[i + 1]
  end
  return cur or lessons[i + 1]
end

local function repeat_session()
  local items = {}
  for _, it in ipairs(ui.session.items) do
    items[#items + 1] = {
      topic = it.topic,
      ex = not it.make and it.ex or nil,
      make = it.make,
      review = it.review,
      nocard = true,
    }
  end
  M.run({ items = items, kind = ui.session.kind })
end

-- r: the exercise again (after one), the lesson again (at the end).
function M.again()
  if not ui then
    return
  end
  if ui.card == "end" then
    return repeat_session()
  end
  if ui.ex and ui.card ~= "watch" then
    ui.card = nil
    start_item()
  end
end

-- n at the end: the next lesson (or a drill when there is none).
function M.next_lesson()
  if ui and ui.next_topic then
    return M.run({ items = require("keydojo.session").topic(ui.next_topic), kind = "topic" })
  end
  require("keydojo").drill()
end

local function next_item()
  ui.i = ui.i + 1
  if ui.i > #ui.session.items then
    return finish_session()
  end
  start_item()
end
M.next, M.finish = next_item, finish_session

-- Too far over the par: the exercise stops and the shortest way is shown
-- instead (from par 3: at 11 keys).
function M.limit(par)
  return par + math.max(8, par * 2)
end
M.demo_ms = 1000 -- between the steps of a way being shown
M.dim = 60 -- how much the editor behind is dimmed (0: not at all)

local demo -- (forward)

-- keys explained, step by step: ciw change inside word · 'slow' typed …
local function steps_row(label, keys, limit)
  local segs = { { label, "KeyDojoDim" } }
  for i, st in ipairs(require("keydojo.explain").steps(keys)) do
    if i > (limit or 6) then
      segs[#segs + 1] = { "  …", "KeyDojoDim" }
      break
    end
    if i > 1 then
      segs[#segs + 1] = { "  ·  ", "KeyDojoDim" }
    end
    if st[2]:match("^typed '") then
      segs[#segs + 1] = { st[2]:sub(7), "KeyDojoKey" }
      segs[#segs + 1] = { " typed", "KeyDojoDim" }
    elseif st[3] then
      -- an operator and what it acts on, each with its meaning: gU uppercase + iw inside word
      for j, part in ipairs(st[3]) do
        if j > 1 then
          segs[#segs + 1] = { " + ", "KeyDojoDim" }
        end
        segs[#segs + 1] = { part[1], "KeyDojoKey" }
        if part[2] ~= "" then
          segs[#segs + 1] = { " " .. part[2], "KeyDojoDim" }
        end
      end
    else
      segs[#segs + 1] = { st[1], "KeyDojoKey" }
      if st[2] ~= "" then
        segs[#segs + 1] = { " " .. st[2], "KeyDojoDim" }
      end
    end
  end
  return segs
end

-- the prefix keys used (g, [, ]): what they are, one row each
local function note_rows(...)
  local rows, seen = {}, {}
  for _, keys in ipairs({ ... }) do
    for _, n in ipairs(require("keydojo.explain").notes(keys)) do
      if not seen[n[1]] then
        seen[n[1]] = true
        rows[#rows + 1] = { { "keys      ", "KeyDojoDim" }, { n[2], "KeyDojoHint" } }
      end
    end
  end
  return rows
end

local function result_card(reason, grade, played)
  local ex, par = ui.ex, M.par(ui.ex)
  local text = ({
    skip = "  skipped",
    over = ("  stopped at %d keys · par %d"):format(ui.keys, par),
    time = ("  time's up (%g s) · here is the way"):format(M.time_limit(par)),
  })[reason] or ("  %d keys · par %d"):format(ui.keys, par)
  if ui.retry and not reason then
    text = text .. "  · second try"
  end
  local head = {
    { M.stars[grade], grade == "perfect" and "KeyDojoGood" or grade == "missed" and "KeyDojoBad" or "KeyDojoMeh" },
    { text },
  }
  if not reason and ui.ms then
    head[#head + 1] = { ("  · %.1f s"):format(ui.ms / 1000), "KeyDojoDim" }
    if grade == "perfect" and ui.ms <= store.fluent_ms(par) then
      head[#head + 1] = { "  ⚡ fluent", "KeyDojoGood" }
    end
  end
  if not reason and ui.hint_level > 0 then
    head[#head + 1] = { ui.hint_level == 3 and "  (answer shown)" or "  (with a hint)", "KeyDojoDim" }
  end
  local rows = { spread(head, dots()) }
  -- how you did it, then the shortest way, each step in words
  if reason ~= "skip" and #ui.typed > 0 then
    rows[#rows + 1] = steps_row("you       ", table.concat(ui.typed))
  end
  if played then
    -- a way being played, step by step: the steps done, the one now (lit),
    -- those to come; under it what the step does
    local st = ui.demo_steps
    local yours = ui.demo_who == "yours"
    local row = { { yours and "replay    " or "watch     ", "KeyDojoDim" } }
    for j, x in ipairs(st) do
      local shown = x[2]:match("^typed '") and x[2]:sub(7) or x[1]
      row[#row + 1] =
        { " " .. shown .. " ", j == played and "KeyDojoNow" or j < played and "KeyDojoKey" or "KeyDojoDim" }
    end
    local finished = played >= #st
    row[#row + 1] = {
      played == 0 and "   ▶ from the start"
        or finished and (yours and "   ✓ that's how you did it" or "   ✓ that's the shortest way")
        or ("   step %d of %d"):format(played, #st),
      finished and "KeyDojoGood" or "KeyDojoHint",
    }
    rows[#rows + 1] = row
    local now = st[played]
    rows[#rows + 1] = now
        and {
          { "          " },
          { now[2]:match("^typed '") and now[2]:sub(7) or now[1], "KeyDojoNow" },
          { "  " .. (now[2]:match("^typed '") and "typed" or require("keydojo.explain").say(now)), "KeyDojoHint" },
          { ui.demo and "" or ("      ← → step  ·  %s replay"):format(lead(yours and "p" or "s")), "KeyDojoDim" },
        }
      or { { "          the text as it started", "KeyDojoDim" } }
  end
  rows[#rows + 1] = steps_row("shortest  ", ex.solution)
  if ex.also then -- (other ways just as short)
    rows[#rows + 1] = { { "also      ", "KeyDojoDim" }, { table.concat(ex.also, "   "), "KeyDojoKey" } }
  end
  rows[#rows + 1] = { { "why       ", "KeyDojoDim" }, { ex.why } }
  -- the keys of the shortest way you left out
  local fam = require("keydojo.keys").families
  local shown = 0
  for f, step in pairs(ui.missed or {}) do
    if shown < 2 and reason ~= "skip" then
      shown = shown + 1
      rows[#rows + 1] = {
        { "missed    ", "KeyDojoDim" },
        { fam[f][1], "KeyDojoMeh" },
        { ": " .. step, "KeyDojoKey" },
        { "  — " .. fam[f][2], "KeyDojoDim" },
      }
    end
  end
  vim.list_extend(
    rows,
    note_rows(reason ~= "skip" and table.concat(ui.typed) or "", ex.solution, table.concat(ex.also or {}))
  )
  rows[#rows + 1] = {}
  local acts = {}
  local function act(k, what, main)
    acts[#acts + 1] = { k, main and "KeyDojoKey" or "KeyDojoHint" }
    acts[#acts + 1] = { " " .. what .. "   ", "KeyDojoDim" }
  end
  if ui.demo and ui.retry_next then
    act("", "then your turn", true)
  else
    act("Enter", "next", true)
    act("r", "again")
    if #ui.typed > 0 and reason ~= "skip" then
      act("p", "replay yours")
    end
    act("s", "watch the shortest")
    act("← →", "step")
    act("q", "stop")
  end
  rows[#rows + 1] = acts
  set_card(rows)
end

-- reason: nil (reached), "skip", "over" (too many keys). Skipped or
-- stopped: it counts as missed (back to box 1) and the shortest way is
-- played on the text from the start.
-- reason: nil (reached), "skip", "over" (too many keys), "time" (the
-- clock ran out). Not reached: missed (back to box 1); the shortest way is
-- played on the text from the start — and after "over" or "time" you try
-- once more right away (a second try isn't recorded).
complete = function(reason)
  if ui.done then
    return
  end
  ui.done = true
  pulse_stop()
  clock_stop()
  ghost_clear()
  local ex, par = ui.ex, M.par(ui.ex)
  local grade = reason and "missed" or M.grade(ui.keys, par, ui.hint_level)
  local keys = not reason and ui.keys or nil
  ui.ms = not reason and ui.t0 and (vim.uv.hrtime() - ui.t0) / 1e6 or nil
  -- which keys of the shortest way yours left out (counted per family)
  ui.missed = require("keydojo.keys").note(ex.solution, table.concat(ui.typed), reason ~= nil or ui.keys > par)
  if not ui.retry then
    store.record(ex.id, grade, keys, par, ui.ms)
    table.insert(ui.session.results, { id = ex.id, grade = grade, keys = keys, par = par })
    ui.session.grades[ui.i] = grade
  end
  ui.grade, ui.reason = grade, reason
  if vim.api.nvim_get_mode().mode ~= "n" then
    vim.cmd.stopinsert()
    vim.api.nvim_feedkeys(vim.keycode("<C-\\><C-n>"), "n", false)
  end
  vim.bo[ui.buf].modifiable = false
  titles(
    "keydojo · " .. ui.session.items[ui.i].topic.title,
    ex.lang or "text",
    "Enter next · r again · p yours · s shortest · ← → step · q stop"
  )
  menu({
    r = function()
      M.again()
    end,
    p = function()
      M.watch("yours")
    end,
    s = function()
      M.watch("shortest")
    end,
    q = function()
      M.close()
    end,
  })
  if ui.session.kind == "sprint" then -- (no stopping: the next one)
    set_card({ spread({ { M.stars[grade], grade == "perfect" and "KeyDojoGood" or "KeyDojoMeh" } }, dots()) })
    return vim.defer_fn(function()
      if ui and ui.done and ui.session.kind == "sprint" then
        M.next()
      end
    end, M.sprint_pause)
  end
  if reason then
    -- the way, played; then (too slow or too long) your second try
    ui.retry_next = (reason == "time" or reason == "over") and not ui.retry
    demo(nil, "shortest", false, ui.retry_next and function()
      ui.retry_next = nil
      start_item(true)
    end or nil)
  else
    result_card(nil, grade)
  end
end

local function check()
  if not ui or ui.done or ui.card or not ui.ex then
    return
  end
  -- normal mode, or a "press Enter" moment after a message
  local mode = vim.api.nvim_get_mode().mode
  if mode ~= "n" and not mode:match("^r") then
    return
  end
  if M.reached(ui.ex, ui.parsed, ui.buf, ui.win) then
    vim.schedule(function()
      complete()
    end)
  end
end

-- The target, in place (no line added): the character in solid amber; a
-- whole line tinted amber; its line number amber too.
local function mark_target()
  local t = ui.parsed.target
  local line = vim.api.nvim_buf_get_lines(ui.buf, t[1] - 1, t[1], false)[1] or ""
  if ui.ex.check == "row" or #line == 0 then
    vim.api.nvim_buf_set_extmark(ui.buf, ns, t[1] - 1, 0, {
      line_hl_group = "KeyDojoTargetLine",
      number_hl_group = "KeyDojoTargetNr",
      priority = 200,
    })
    return
  end
  -- the row faintly, to find it first (under the target: its own mark)
  vim.api.nvim_buf_set_extmark(ui.buf, ns, t[1] - 1, 0, {
    end_row = t[1],
    end_col = 0,
    hl_group = "KeyDojoTargetRow",
    hl_eol = true,
    priority = 10,
  })
  vim.api.nvim_buf_set_extmark(ui.buf, ns, t[1] - 1, t[2], {
    end_col = t[2] + 1,
    hl_group = "KeyDojoTarget",
    number_hl_group = "KeyDojoTargetNr",
    priority = 200,
  })
end

-- The marks of an exercise: a move's target, an edit's marked place (a
-- word, a range, a line) when it has one.
local function mark()
  if ui.ex.kind == "move" and ui.parsed.target then
    return mark_target()
  end
  local m = ui.ex.mark
  if not m then
    return
  end
  local line = vim.api.nvim_buf_get_lines(ui.buf, m[1] - 1, m[1], false)[1] or ""
  if not m[2] then
    vim.api.nvim_buf_set_extmark(ui.buf, ns, m[1] - 1, 0, {
      line_hl_group = "KeyDojoTargetLine",
      number_hl_group = "KeyDojoTargetNr",
      priority = 200,
    })
    return
  end
  vim.api.nvim_buf_set_extmark(ui.buf, ns, m[1] - 1, math.min(m[2], #line), {
    end_col = math.min(m[3], #line),
    hl_group = "KeyDojoTarget",
    number_hl_group = "KeyDojoTargetNr",
    priority = 200,
  })
end

-- Play the shortest way: the exercise from the start, then its keys one at
-- a time (each step runs the keys so far on the fresh text: a key that only
-- starts a command shows nothing until the command is whole).
-- Show a way after `i` of its steps: the text from the start with those
-- steps run, the cursor where they leave it, a trail of where it was.
local function demo_show(i)
  local ex, st = ui.ex, ui.demo_steps
  ui.demo_i = i
  ghost_clear()
  vim.api.nvim_buf_clear_namespace(ui.buf, ns, 0, -1)
  local trail = {}
  for j = 0, i do
    M.load(ex, ui.parsed, ui.buf, ui.win)
    if j > 0 then
      vim.fn.setreg("a", "")
      local keys = {}
      for x = 1, j do
        keys[#keys + 1] = st[x][1]
      end
      vim.api.nvim_win_call(ui.win, function()
        pcall(vim.cmd, "silent! normal! " .. vim.keycode(table.concat(keys)))
      end)
    end
    trail[#trail + 1] = vim.api.nvim_win_get_cursor(ui.win)
  end
  mark()
  for j = 1, #trail - 1 do
    ghost_at(trail[j], "KeyDojoTrail")
  end
  vim.bo[ui.buf].modifiable = false
  if ui.card == "watch" then
    M.watch_card(i)
  else
    result_card(ui.reason, ui.grade, i)
  end
end

demo = function(keys, who, by_hand, on_end)
  local mine = {}
  ui.demo = not by_hand and mine or nil
  ui.demo_keys, ui.demo_who = keys or ui.ex.solution, who or "shortest"
  ui.demo_steps = require("keydojo.explain").steps(ui.demo_keys, { merge = false })
  local function step(i)
    if not ui or ui.demo ~= mine or not vim.api.nvim_buf_is_valid(ui.buf) then
      return
    end
    demo_show(i)
    if i < #ui.demo_steps then
      vim.defer_fn(function()
        step(i + 1)
      end, i == 0 and M.demo_ms * 1.2 or M.demo_ms)
    elseif on_end then
      vim.defer_fn(function()
        if ui and ui.demo == mine then
          ui.demo = nil
          on_end()
        end
      end, M.demo_ms * 1.5)
    else
      ui.demo = nil
      result_card(ui.reason, ui.grade, i)
    end
  end
  if by_hand then
    demo_show(1)
  else
    step(0)
  end
end
M.watch = function(who) -- (Space p / Space s after an exercise)
  if ui and ui.done and ui.ex and not ui.card then
    demo(who == "yours" and table.concat(ui.typed) or nil, who)
  end
end

-- ← / → after an exercise: a step back / on (the shortest way, or the
-- one being shown); a playing replay stops for it.
function M.step(d)
  if not (ui and ui.done and ui.ex and not ui.card) then
    return false
  end
  if not ui.demo_steps then
    demo(nil, "shortest", true)
    return true
  end
  ui.demo = nil
  demo_show(math.max(0, math.min(#ui.demo_steps, (ui.demo_i or 0) + d)))
  return true
end

-- New to you: watch the shortest way first (each step lit, what it does),
-- then it's your turn on the same text.
M.watch_first = true
function M.watch_card(i)
  local st = ui.demo_steps
  local rows = {
    spread({ { "Watch first: ", "KeyDojoDim" }, { ui.ex.goal, "KeyDojoGoal" } }, dots()),
  }
  local row = { { "watch     ", "KeyDojoDim" } }
  for j, x in ipairs(st) do
    local shown = x[2]:match("^typed '") and x[2]:sub(7) or x[1]
    row[#row + 1] = { " " .. shown .. " ", j == i and "KeyDojoNow" or j < i and "KeyDojoKey" or "KeyDojoDim" }
  end
  rows[#rows + 1] = row
  local now = st[i]
  rows[#rows + 1] = now
      and {
        { "          " },
        { now[2]:match("^typed '") and now[2]:sub(7) or now[1], "KeyDojoNow" },
        { "  " .. (now[2]:match("^typed '") and "typed" or require("keydojo.explain").say(now)), "KeyDojoHint" },
      }
    or { { "          the text as it starts", "KeyDojoDim" } }
  rows[#rows + 1] = { { "why       ", "KeyDojoDim" }, { ui.ex.why } }
  rows[#rows + 1] = {}
  rows[#rows + 1] = {
    { i >= #st and "your turn next" or "then it's your turn", "KeyDojoHint" },
    { "    Enter skip ahead · q stop", "KeyDojoDim" },
  }
  set_card(rows)
end

start_item = function(retry)
  local item = ui.session.items[ui.i]
  local d = store.load()
  if not item.ex and item.make then -- (made when reached)
    item.ex = item.make()
    if not item.ex then -- (nothing fitting in that text: on to the next)
      table.remove(ui.session.items, ui.i)
      if ui.i > #ui.session.items then
        return finish_session()
      end
      return start_item()
    end
  end
  ui.ex = item.ex
  -- a topic's lesson card the first time
  if not d.intro[item.topic.id] and not item.review and not item.nocard then
    d.intro[item.topic.id] = true
    store.save()
    ui.card = "lesson"
    practice_rows(key_table(item.topic))
    titles("keydojo · new topic", "the keys", "Enter start · q stop")
    set_card(lesson_card(item.topic))
    menu({
      q = function()
        M.close()
      end,
    })
    return
  end
  ui.card = nil
  ui.retry = retry or nil
  ui.parsed = M.parse(item.ex)
  ui.keys, ui.typed, ui.hint_level, ui.done, ui.t0, ui.ms = 0, {}, 0, false, nil, nil
  ui.counting = false
  vim.api.nvim_buf_clear_namespace(ui.buf, ns, 0, -1)
  vim.wo[ui.win].number, vim.wo[ui.win].relativenumber, vim.wo[ui.win].cursorline = true, true, true
  -- a plugin's lesson: its keys are its own (the remapped-key fix off for
  -- them), the plugin loaded; any other lesson: Neovim's own keys again
  for _, m in ipairs(ui.own or {}) do
    vim.keymap.set(m[1], m[2], m[2], { buffer = ui.buf, nowait = true })
  end
  if item.ex.requires or item.topic.requires then
    pcall(require, item.ex.requires or item.topic.requires)
    for _, k in ipairs(item.ex.free_keys or item.topic.free_keys or {}) do
      for _, mode in ipairs({ "n", "x", "o" }) do
        pcall(vim.keymap.del, mode, k, { buffer = ui.buf })
      end
    end
  end
  ui.demo, ui.note, ui.demo_steps, ui.demo_i, ui.guide = nil, nil, nil, nil, nil
  ui.deadline = nil
  ghost_clear()
  clock_stop()
  menu(nil)
  vim.fn.setreg("/", "")
  pcall(vim.cmd.nohlsearch)
  M.load(ui.ex, ui.parsed, ui.buf, ui.win)
  ui.base = vim.api.nvim_buf_get_lines(ui.buf, 0, -1, false) -- (after its setup keys)
  mark()
  if (ui.ex.kind == "move" and ui.parsed.target) or ui.ex.mark then
    pulse_start()
  end
  -- new to you (and not made on the spot): watch it first
  ui.watched = ui.watched or {}
  if
    M.watch_first
    and not retry
    and ui.session.kind ~= "placement"
    and ui.session.kind ~= "sprint"
    and not ui.watched[ui.ex.id]
    and not ui.ex.id:match("^gen:")
    and not store.get(ui.ex.id)
  then
    ui.watched[ui.ex.id] = true
    ui.card = "watch"
    titles("keydojo · " .. item.topic.title, ui.ex.lang or "text", "Enter skip ahead · q stop")
    menu({
      q = function()
        M.close()
      end,
    })
    demo(nil, "first", false, function()
      start_item()
    end)
    return
  end
  titles("keydojo · " .. item.topic.title, ui.ex.lang or "text", FOOT_TASK())
  clock_start()
  show_task()
  ui.counting = true
end

-- Every key you type in the practice buffer counts: not the keys run by
-- . or @a, not the F-keys, not a leader key of keydojo's own.
local control = { ["<F1>"] = true, ["<F2>"] = true, ["<F3>"] = true, ["<F10>"] = true }
local function on_key(key_, typed_key)
  if not ui or not ui.counting or ui.done or ui.card then
    return
  end
  if vim.api.nvim_get_current_buf() ~= ui.buf then
    return
  end
  -- only keys you typed: . and @a replay keys, % and others feed some, and
  -- those come here without a typed key
  if not typed_key or typed_key == "" then
    return
  end
  if M.relayed(key_, typed_key) then -- (which-key passing a key on)
    return
  end
  local k = vim.fn.keytrans(typed_key)
  if k == "" or control[k] or k:match("^<.*Mouse") or k:match("^<Scroll") then
    return
  end
  -- (a mapping arrives as one event with all its keys typed: <Space>h, gcc)
  ui.keys = ui.keys + M.keycount(k)
  ui.t0 = ui.t0 or vim.uv.hrtime()

  ui.typed[#ui.typed + 1] = k
  -- (after the key has done its work: the count, and whether that did it)
  vim.schedule(function()
    if ui and not ui.done and not ui.card then
      show_task()
      check()
      if ui and not ui.done and ui.keys >= M.limit(M.par(ui.ex)) then
        complete("over")
      end
    end
  end)
end

function M.close()
  if not ui then
    return
  end
  vim.on_key(nil, keys_ns)
  pulse_stop()
  ghost_clear()
  clock_stop()
  if ui.report then -- ('report' back as it was)
    vim.o.report = ui.report
  end
  for _, w in ipairs({ ui.win, ui.info_win, ui.backdrop }) do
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
  session.grades = session.grades or {}
  ui = { session = session, i = 1, typed = {}, keys = 0, hint_level = 0 }
  -- no "3 fewer lines" messages while practising: they stop for Enter
  ui.report, vim.o.report = vim.o.report, 9999
  -- the editor behind, dimmed: less to look at
  if M.dim and M.dim > 0 then
    local bbuf = vim.api.nvim_create_buf(false, true)
    vim.bo[bbuf].bufhidden = "wipe"
    ui.backdrop = vim.api.nvim_open_win(bbuf, false, {
      relative = "editor",
      row = 0,
      col = 0,
      width = vim.o.columns,
      height = vim.o.lines,
      style = "minimal",
      focusable = false,
      zindex = 140,
      border = "none", -- (not the config's 'winborder')
      noautocmd = true,
    })
    vim.wo[ui.backdrop].winhighlight = "Normal:KeyDojoBackdrop,EndOfBuffer:KeyDojoBackdrop"
    vim.wo[ui.backdrop].winblend = 100 - M.dim
  end
  ui.info_buf = vim.api.nvim_create_buf(false, true)
  vim.bo[ui.info_buf].bufhidden = "wipe"
  vim.bo[ui.info_buf].filetype = "keydojo_info"
  local base = { relative = "editor", row = 0, col = 0, width = width(), height = 1, border = "rounded", zindex = 150 }
  ui.info_win =
    vim.api.nvim_open_win(ui.info_buf, false, vim.tbl_extend("force", base, { style = "minimal", focusable = false }))
  vim.wo[ui.info_win].wrap = true
  vim.wo[ui.info_win].linebreak = true
  -- a wrapped line goes on under its text, past the labels (you, shortest …)
  vim.wo[ui.info_win].showbreak = "NONE"
  vim.wo[ui.info_win].breakindent = true
  vim.wo[ui.info_win].breakindentopt = "shift:11"
  vim.wo[ui.info_win].winhighlight = "NormalFloat:NormalFloat"
  ui.buf = vim.api.nvim_create_buf(false, true)
  local bo = vim.bo[ui.buf]
  bo.bufhidden = "wipe"
  bo.filetype = "keydojo"
  bo.textwidth = 0
  -- Ctrl-n as Neovim has it: the first match goes in (a config's noselect
  -- would leave it to a second Ctrl-n); 'completeopt' is buffer-local in 0.11+
  pcall(function()
    bo.completeopt = "menu,menuone"
  end)
  -- no completion, Copilot, auto-pairs or formatting in the way
  for k, v in pairs({
    completion = false,
    copilot_disabled = true,
    minipairs_disable = true,
    autoformat = false,
    autopairs_enabled = false,
    snacks_indent = false,
  }) do
    vim.b[ui.buf][k] = v
  end
  ui.win = vim.api.nvim_open_win(ui.buf, true, vim.tbl_extend("force", base, { style = "minimal" }))
  local wo = vim.wo[ui.win]
  wo.number, wo.relativenumber, wo.wrap, wo.spell, wo.cursorline = true, true, false, false, true
  wo.signcolumn, wo.foldcolumn, wo.list = "no", "0", false
  wo.numberwidth = 3
  local buf = ui.buf
  local function map(lhs, fn)
    vim.keymap.set("n", lhs, fn, { buffer = buf, nowait = true })
  end
  -- Your config may remap keys the lessons teach (a jump plugin on s and S,
  -- a yank ring on y and p, a smarter i): in the practice buffer they are
  -- Neovim's own again (Neovim's default mappings, like Y, stay).
  local own = "aAbBcCdDeEfFgGhHiIjJkKlLmMnNoOpPqQrRsStTuUvVwWxXyYzZ.,;*#%$^0~{}[]<>/?:\"'@&=+-_|"
  for _, mode in ipairs({ "n", "x", "o" }) do
    for k in own:gmatch(".") do
      local d = vim.fn.maparg(k, mode, false, true)
      if d.lhs and not (d.desc or ""):match("%-default") then
        local lhs = ({ ["<"] = "<lt>", ["|"] = "<Bar>" })[k] or k
        vim.keymap.set(mode, lhs, lhs, { buffer = buf, nowait = true })
        ui.own = ui.own or {}
        ui.own[#ui.own + 1] = { mode, lhs }
        if mode == "n" then
          ui.own_maps = ui.own_maps or {}
          ui.own_maps[lhs] = true
        end
      end
    end
  end
  -- the hint goes a step further each time; its own keys are not counted
  local function hint()
    if ui and ui.ex and not ui.done and not ui.card then
      if ui.uncount then
        ui.keys = math.max(0, ui.keys - ui.uncount)
        table.remove(ui.typed)
      end
      ui.hint_level = math.min(2, ui.hint_level + 1)
      guide()
      show_task()
    end
  end
  local function again()
    M.again()
  end
  local function skip()
    if ui and ui.ex and not ui.done and not ui.card then
      complete("skip")
    end
  end
  -- while practising (your leader): hint, again, skip, stop
  for k, fn in pairs({ h = hint, r = again, n = skip, q = M.close, p = M.pause }) do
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
  -- ← / → step through a way once an exercise is done; else as always
  for _, k in ipairs({ { "<Left>", -1 }, { "<Right>", 1 } }) do
    map(k[1], function()
      if not M.step(k[2]) then
        vim.api.nvim_feedkeys(vim.keycode(k[1]), "n", false)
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
      return start_item()
    elseif ui and ui.card == "watch" then -- (skip ahead: your turn)
      ui.demo = nil
      return start_item()
    elseif ui and ui.done and ui.retry_next then -- (straight to the second try)
      ui.demo, ui.retry_next = nil, nil
      return start_item(true)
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
  -- a move exercise is not typed into: insert mode is left at once, and a
  -- change (x, dd …) is put back; the card says why
  local function moving()
    return ui and ui.ex and not ui.card and not ui.done and ui.ex.kind == "move"
  end
  local function say()
    ui.note = "no typing or changes here: this one is about moving the cursor"
    show_task()
  end
  vim.api.nvim_create_autocmd("InsertEnter", {
    buffer = buf,
    callback = function()
      if moving() then
        vim.schedule(function()
          vim.cmd.stopinsert()
        end)
      end
    end,
  })
  vim.api.nvim_create_autocmd({ "TextChanged", "InsertLeave" }, {
    buffer = buf,
    callback = function()
      if moving() and ui.base and not vim.deep_equal(vim.api.nvim_buf_get_lines(buf, 0, -1, false), ui.base) then
        vim.schedule(function()
          if not moving() then
            return
          end
          local pos = vim.api.nvim_win_get_cursor(ui.win)
          local ul = vim.bo[buf].undolevels
          vim.bo[buf].undolevels = -1
          vim.api.nvim_buf_set_lines(buf, 0, -1, false, ui.base)
          vim.bo[buf].undolevels = ul
          vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
          mark_target()
          local row = math.min(pos[1], #ui.base)
          vim.api.nvim_win_set_cursor(ui.win, { row, math.min(pos[2], math.max(0, #ui.base[row] - 1)) })
          say()
        end)
      end
    end,
  })
  vim.api.nvim_create_autocmd("VimResized", {
    buffer = buf,
    callback = function()
      layout()
      if ui and ui.backdrop and vim.api.nvim_win_is_valid(ui.backdrop) then
        vim.api.nvim_win_set_config(ui.backdrop, {
          relative = "editor",
          row = 0,
          col = 0,
          width = vim.o.columns,
          height = vim.o.lines,
        })
      end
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

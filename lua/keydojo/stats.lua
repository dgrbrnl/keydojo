-- :KeyDojoStats — the streak, this week, what is due, and each topic: a bar
-- of the exercises learned, how close to the shortest way you are, the one
-- you are on.
local store = require("keydojo.store")
local session = require("keydojo.session")
local M = {}

local function bar(n, total, width)
  local full = total > 0 and math.floor(n / total * width + 0.5) or 0
  return string.rep("█", full) .. string.rep("░", width - full)
end

function M.lines()
  local rows = {}
  local function add(segs)
    rows[#rows + 1] = segs
  end
  local streak = store.streak()
  local today, week = store.window(1), store.window(7)
  local eff = week.keys > 0 and math.floor(week.par / week.keys * 100 + 0.5) or nil
  add({ { "  Vim keys", "Title" } })
  add({ { "" } })
  add({
    { "  Streak ", "Comment" },
    { ("%d day%s"):format(streak, streak == 1 and "" or "s"), streak > 0 and "DiagnosticOk" or "Normal" },
    { "    Today ", "Comment" },
    { tostring(today.n) },
    { "    This week ", "Comment" },
    { ("%d exercises, %d perfect"):format(week.n, week.perfect) },
  })
  add({
    { "  Keys vs the shortest way (week) ", "Comment" },
    { eff and (eff .. "%") or "–", eff and eff >= 80 and "DiagnosticOk" or "DiagnosticWarn" },
    { "    Due for review ", "Comment" },
    { tostring(#session.due()), #session.due() > 0 and "DiagnosticWarn" or "Normal" },
  })
  -- this week against the one before: keys to the shortest way
  local last = store.window(7, 7)
  local last_eff = last.keys > 0 and math.floor(last.par / last.keys * 100 + 0.5) or nil
  local fluent, kept = 0, 0
  for _, e in pairs(store.load().exercises) do
    kept = kept + 1
    fluent = fluent + (e.fluent and 1 or 0)
  end
  add({
    { "  Last week ", "Comment" },
    { last_eff and (last_eff .. "%") or "–" },
    {
      eff and last_eff and (eff >= last_eff and ("  ▲ %d"):format(eff - last_eff) or ("  ▼ %d"):format(
        last_eff - eff
      )) or "",
      eff and last_eff and eff >= last_eff and "DiagnosticOk" or "DiagnosticWarn",
    },
    { "    Fluent ", "Comment" },
    { ("%d of %d"):format(fluent, kept), fluent > 0 and "DiagnosticOk" or "Normal" },
    { "  (★★★ and quick)", "Comment" },
  })
  add({ { "" } })
  -- the last 12 weeks, a column a week, Monday on top
  add({ { "  Last 12 weeks", "Comment" } })
  local days = store.load().days
  local now = os.time()
  local wday = (tonumber(os.date("%w", now)) + 6) % 7 -- Monday 0
  local names = { "Mon", "   ", "Wed", "   ", "Fri", "   ", "Sun" }
  for d = 0, 6 do
    local row = { { "  " .. names[d + 1] .. " ", "Comment" } }
    for w = 11, 0, -1 do
      local ago = w * 7 + (wday - d)
      local cell, hl = " ", "Comment"
      if ago >= 0 then
        local day = days[os.date("%Y-%m-%d", now - ago * 86400)]
        local n = day and day.n or 0
        cell = n == 0 and "·" or n < 5 and "▪" or n < 10 and "■" or "█"
        hl = n == 0 and "Comment" or "DiagnosticOk"
      end
      row[#row + 1] = { cell .. " ", hl }
    end
    add(row)
  end
  add({ { "      · none  ▪ 1-4  ■ 5-9  █ 10+", "Comment" } })
  add({ { "" } })
  add({ { "  Topic                        Learned                  Keys", "Comment" } })
  local current = session.current()
  for _, t in ipairs(session.topics()) do
    local learned, seen, total = session.progress(t)
    local keys, par = 0, 0
    for _, ex in ipairs(t.exercises) do
      local e = store.get(ex.id)
      if e and e.best then
        keys, par = keys + e.best, par + require("keydojo.engine").par(ex)
      end
    end
    local mark = t == current and "▶ " or (session.learned(t) and "✓ " or "  ")
    add({
      { "  " .. mark, t == current and "DiagnosticInfo" or "DiagnosticOk" },
      { ("%-27s"):format(t.title) },
      { bar(learned, total, 12), learned == total and "DiagnosticOk" or "DiagnosticInfo" },
      { (" %d/%d"):format(learned, total) },
      { seen < total and ("  (%d new)"):format(total - seen) or "         ", "Comment" },
      { keys > 0 and ("  %3d%%"):format(math.floor(par / keys * 100 + 0.5)) or "     –", "Comment" },
    })
  end
  -- the key families you leave out most when you take a longer way
  local kf = require("keydojo.keys")
  local weakest = kf.weakest(3)
  if #weakest > 0 then
    local segs = { { "  Weakest keys  ", "Comment" } }
    for i, w in ipairs(weakest) do
      segs[#segs + 1] = { ("%s %d%%"):format(kf.families[w[1]][1], math.floor(w[2] * 100 + 0.5)), "DiagnosticWarn" }
      segs[#segs + 1] = { i < #weakest and " · " or "", "Comment" }
    end
    segs[#segs + 1] = { "   missed · :KeyDojoDrill keys", "Comment" }
    add({ { "" } })
    add(segs)
  end
  -- in your real editing: this week against the one before
  local now_u, before_u = require("keydojo.usage").window(7), require("keydojo.usage").window(7, 7)
  if next(now_u) then
    local rows_u = {}
    for f, c in pairs(now_u) do
      if f ~= "runs" then
        rows_u[#rows_u + 1] = { f, c }
      end
    end
    table.sort(rows_u, function(a, b)
      return a[2] > b[2]
    end)
    local segs = { { "  In your editing (week)  ", "Comment" } }
    for i = 1, math.min(5, #rows_u) do
      local f, c = rows_u[i][1], rows_u[i][2]
      local diff = c - (before_u[f] or 0)
      segs[#segs + 1] = { ("%s %d"):format(kf.families[f][1], c) }
      segs[#segs + 1] = {
        diff ~= 0 and (" (%+d)"):format(diff) or "",
        diff > 0 and "DiagnosticOk" or "DiagnosticWarn",
      }
      segs[#segs + 1] = { " · ", "Comment" }
    end
    local runs, runs_before = now_u.runs or 0, before_u.runs or 0
    segs[#segs + 1] = { ("j/k/h/l runs %d"):format(runs), runs <= runs_before and "DiagnosticOk" or "DiagnosticWarn" }
    add(segs)
  end

  -- the topics furthest from the shortest way: practise those
  local weak = {}
  for _, t in ipairs(session.topics()) do
    local keys, par = 0, 0
    for _, ex in ipairs(t.exercises) do
      local e = store.get(ex.id)
      if e and e.best then
        keys, par = keys + e.best, par + require("keydojo.engine").par(ex)
      end
    end
    if keys > 0 and par / keys < 0.95 then
      weak[#weak + 1] = { t.title, par / keys }
    end
  end
  table.sort(weak, function(a, b)
    return a[2] < b[2]
  end)
  if #weak > 0 then
    local segs = { { "  Weakest  ", "Comment" } }
    for i = 1, math.min(3, #weak) do
      segs[#segs + 1] = { ("%s %d%%"):format(weak[i][1], math.floor(weak[i][2] * 100 + 0.5)), "DiagnosticWarn" }
      segs[#segs + 1] = { i < math.min(3, #weak) and " · " or "" }
    end
    add({ { "" } })
    add(segs)
  end
  add({ { "" } })
  add({ { "  ▶ the topic you are on · ✓ learned · Keys: the shortest way ÷ your best", "Comment" } })
  add({ { "  q close · :KeyDojo today · :KeyDojoTopic a topic · :KeyDojoDrill more", "Comment" } })
  return rows
end

function M.open()
  local rows = M.lines()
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
  local width = 0
  for _, l in ipairs(lines) do
    width = math.max(width, vim.api.nvim_strwidth(l))
  end
  width = width + 2
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  local ns = vim.api.nvim_create_namespace("keydojo_stats")
  for _, h in ipairs(hls) do
    vim.api.nvim_buf_set_extmark(buf, ns, h[1], h[2], { end_col = h[3], hl_group = h[4] })
  end
  vim.bo[buf].modifiable = false
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].filetype = "keydojo_stats"
  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = math.min(#lines, vim.o.lines - 4), -- (taller than the screen: it scrolls)
    row = math.max(0, math.floor((vim.o.lines - math.min(#lines, vim.o.lines - 4)) / 2) - 1),
    col = math.floor((vim.o.columns - width) / 2),
    style = "minimal",
    border = "rounded",
    title = " keydojo ",
    title_pos = "center",
    zindex = 150,
  })
  for _, k in ipairs({ "q", "<Esc>" }) do
    vim.keymap.set("n", k, function()
      vim.api.nvim_win_close(win, true)
    end, { buffer = buf, nowait = true })
  end
  return buf, win
end

return M

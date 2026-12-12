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
  add({ { "" } })
  add({ { "  ▶ the topic you are on · ✓ learned · Keys: the shortest way ÷ your best", "Comment" } })
  add({ { "  q close · :KeyDojo practise · :KeyDojoTopic a topic · :KeyDojoReview what is due", "Comment" } })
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
    height = #lines,
    row = math.floor((vim.o.lines - #lines) / 2) - 1,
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

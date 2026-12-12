-- :KeyDojoMaps — learn your own key bindings: the description of one of
-- your leader mappings ("Find files"), you type its keys. Nothing runs:
-- the keys are only read. Right or not, it comes back on the usual days.
local store = require("keydojo.store")
local M = {}

local function show(k) -- "<Space>ff" → "Space f f"
  local t = require("keydojo.engine").tokens(k)
  return table.concat(
    vim.tbl_map(function(x)
      return x == "<Space>" and "Space" or x
    end, t),
    " "
  )
end
M.show = show

-- Your leader mappings with a description (normal mode), 2-4 keys long.
function M.bindings()
  local leader = vim.fn.keytrans(vim.g.mapleader or "\\")
  local out, seen = {}, {}
  for _, m in ipairs(vim.api.nvim_get_keymap("n")) do
    local lhs = vim.fn.keytrans(m.lhs)
    local n = #require("keydojo.engine").tokens(lhs)
    if
      m.desc
      and m.desc ~= ""
      and not m.desc:match("%-default")
      and not m.desc:match("keydojo")
      and lhs:sub(1, #leader) == leader
      and n >= 2
      and n <= 4
      and not seen[lhs]
    then
      seen[lhs] = true
      out[#out + 1] = { lhs = lhs, desc = m.desc, id = "map:" .. lhs }
    end
  end
  table.sort(out, function(a, b)
    return a.lhs < b.lhs
  end)
  return out
end

-- n of them: due ones first, then the ones never asked, then the rest.
function M.pick(n, list)
  list = list or M.bindings()
  local today = store.today()
  for _, b in ipairs(list) do
    local e = store.get(b.id)
    b.order = not e and 1 or (e.due or "") <= today and 0 or 2
    b.r = math.random()
  end
  table.sort(list, function(a, b)
    if a.order ~= b.order then
      return a.order < b.order
    end
    return a.r < b.r
  end)
  return vim.list_slice(list, 1, n or 10)
end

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
  local ns = vim.api.nvim_create_namespace("keydojo_maps")
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  for _, h in ipairs(hls) do
    vim.api.nvim_buf_set_extmark(buf, ns, h[1], h[2], { end_col = h[3], hl_group = h[4] })
  end
  vim.cmd.redraw()
end

-- The quiz. items: { { lhs, desc, id } } (default: 10 picked). Returns
-- right, asked.
function M.quiz(items)
  items = items or M.pick(10)
  if #items == 0 then
    vim.notify("keydojo: no leader mappings with a description found", vim.log.levels.INFO)
    return 0, 0
  end
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].filetype = "keydojo_info"
  local width = math.min(76, vim.o.columns - 4)
  local win = vim.api.nvim_open_win(buf, false, {
    relative = "editor",
    row = math.floor(vim.o.lines / 2) - 5,
    col = math.floor((vim.o.columns - width) / 2),
    width = width,
    height = 7,
    style = "minimal",
    border = "rounded",
    title = " keydojo · your keys ",
    title_pos = "center",
    zindex = 160,
  })
  local right, asked = 0, 0
  for i, it in ipairs(items) do
    local typed = {}
    local function ask(extra)
      draw(buf, {
        { { ("%d/%d"):format(i, #items), "Comment" }, { "   what keys do this?", "Comment" } },
        {},
        { { it.desc, "Title" } },
        {},
        { { "you  ", "Comment" }, { show(table.concat(typed)), "Special" } },
        {},
        { { extra or "type the keys (nothing runs) · Esc: show me", "Comment" } },
      })
    end
    ask()
    local ok
    while true do
      local k = vim.fn.keytrans(vim.fn.getcharstr())
      if k == "<Esc>" then
        ok = false
        break
      end
      typed[#typed + 1] = k
      local t = table.concat(typed)
      if t == it.lhs then
        ok = true
        break
      elseif it.lhs:sub(1, #t) ~= t then
        ok = false
        break
      end
      ask()
    end
    asked = asked + 1
    right = right + (ok and 1 or 0)
    store.record(it.id, ok and "perfect" or "missed", nil, #require("keydojo.engine").tokens(it.lhs))
    draw(buf, {
      { { ("%d/%d"):format(i, #items), "Comment" } },
      {},
      { { it.desc, "Title" } },
      {},
      ok and { { "✓  ", "DiagnosticOk" }, { show(it.lhs), "Special" } } or {
        { "✗  it's ", "DiagnosticWarn" },
        { show(it.lhs), "Special" },
        { #typed > 0 and ("   (you: " .. show(table.concat(typed)) .. ")") or "", "Comment" },
      },
      {},
      { { "Enter next · q stop", "Comment" } },
    })
    local k = vim.fn.keytrans(vim.fn.getcharstr())
    if k == "q" or k == "<Esc>" then
      break
    end
  end
  store.save()
  if vim.api.nvim_win_is_valid(win) then
    vim.api.nvim_win_close(win, true)
  end
  vim.notify(("Your keys: %d of %d right"):format(right, asked), vim.log.levels.INFO, { title = "keydojo" })
  return right, asked
end

return M

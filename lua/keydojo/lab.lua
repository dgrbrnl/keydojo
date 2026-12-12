-- :KeyDojoLab — windows, files and the quickfix list, in a real tab: three
-- small files in a temp folder, a card in the corner, one task at a time,
-- your keys against the par as everywhere else. In the lab: q quits, ?
-- shows the answer; once a task is done Enter goes on, r does it again.
local engine = require("keydojo.engine")
local store = require("keydojo.store")
local M = {}

M.files = {
  ["a.txt"] = { "a: the first file", "TODO rename this", "end of a" },
  ["b.txt"] = { "b: the second file", "nothing here", "TODO test this", "end of b" },
  ["c.txt"] = { "c: the third file", "TODO and this" },
}

local function wins()
  local out = {}
  for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_get_config(w).relative == "" then
      out[#out + 1] = w
    end
  end
  return out
end

local function tail(w)
  return vim.fn.fnamemodify(vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(w or 0)), ":t")
end

local function layout()
  return vim.fn.winlayout()[1]
end

M.tasks = {
  {
    id = "lab.vsplit",
    goal = "Split the window side by side",
    solution = "<C-w>v",
    why = "Ctrl-w v: two windows side by side (Ctrl-w s: one above the other).",
    check = function()
      return #wins() == 2 and layout() == "row"
    end,
  },
  {
    id = "lab.split",
    goal = "Split the window: one above the other",
    solution = "<C-w>s",
    why = "Ctrl-w s splits it horizontally.",
    check = function()
      return #wins() == 2 and layout() == "col"
    end,
  },
  {
    id = "lab.right",
    goal = "Go to the window on the right",
    setup = function()
      vim.cmd("vsplit")
      vim.cmd("wincmd h")
    end,
    solution = "<C-w>l",
    why = "Ctrl-w and h j k l: the window in that direction.",
    check = function()
      return #wins() == 2 and vim.fn.winnr() == 2
    end,
  },
  {
    id = "lab.only",
    goal = "Close all the other windows",
    setup = function()
      vim.cmd("vsplit")
      vim.cmd("split")
    end,
    solution = "<C-w>o",
    why = "Ctrl-w o keeps only this window (o: only).",
    check = function()
      return #wins() == 1
    end,
  },
  {
    id = "lab.close",
    goal = "Close this window",
    setup = function()
      vim.cmd("split")
    end,
    solution = "<C-w>c",
    why = "Ctrl-w c closes the window; the file stays open as a buffer.",
    check = function()
      return #wins() == 1
    end,
  },
  {
    id = "lab.edit",
    goal = "Open b.txt",
    solution = ":e b.txt<CR>",
    why = ":e opens a file in this window (Tab completes the name).",
    check = function()
      return tail() == "b.txt"
    end,
  },
  {
    id = "lab.alt",
    goal = "Back to the file you were in before (b.txt)",
    setup = function()
      vim.cmd("edit b.txt")
      vim.cmd("edit a.txt")
    end,
    solution = "<C-^>",
    why = "Ctrl-^ switches to the alternate file: the one you were in before.",
    check = function()
      return tail() == "b.txt"
    end,
  },
  {
    id = "lab.sp",
    goal = "Open c.txt in a split",
    solution = ":sp c.txt<CR>",
    why = ":sp opens a file in a new window above (:vs beside).",
    check = function()
      if #wins() ~= 2 then
        return false
      end
      for _, w in ipairs(wins()) do
        if tail(w) == "c.txt" then
          return true
        end
      end
      return false
    end,
  },
  {
    id = "lab.grep",
    goal = "Find every TODO in the files: the quickfix list",
    solution = ":vimgrep TODO *<CR>",
    why = ":vimgrep puts every match in the quickfix list; :cn and :cp walk through it.",
    check = function()
      return #vim.fn.getqflist() >= 3
    end,
  },
  {
    id = "lab.cnext",
    goal = "Go to the next TODO in the list (in b.txt)",
    setup = function()
      vim.cmd("silent vimgrep TODO *")
      vim.cmd("silent cfirst")
    end,
    solution = ":cn<CR>",
    why = ":cn goes to the next match in the quickfix list, in whatever file it is.",
    check = function()
      return vim.fn.getqflist({ idx = 0 }).idx == 2 and tail() == "b.txt"
    end,
  },
  {
    id = "lab.cdo",
    goal = "Make every TODO a DONE, in all three files",
    setup = function()
      vim.cmd("silent vimgrep TODO *")
    end,
    solution = ":cdo s/TODO/DONE/<CR>",
    why = ":cdo runs a command on every quickfix match: one edit across files.",
    check = function()
      for name in pairs(M.files) do
        local b = vim.fn.bufnr(M.dir .. "/" .. name)
        local text = table.concat(vim.api.nvim_buf_get_lines(b, 0, -1, false), "\n")
        if text:find("TODO", 1, true) or not text:find("DONE", 1, true) then
          return false
        end
      end
      return true
    end,
  },
}

local lab -- { tab, card, card_buf, i, keys, typed, done, hint, t0, poll }
local ns = vim.api.nvim_create_namespace("keydojo_lab")

-- The card in the top right corner; opened again when it was closed (your
-- Ctrl-w o closes floating windows too).
function M.card()
  if lab.card and vim.api.nvim_win_is_valid(lab.card) then
    return
  end
  if not (lab.card_buf and vim.api.nvim_buf_is_valid(lab.card_buf)) then
    lab.card_buf = vim.api.nvim_create_buf(false, true)
    vim.bo[lab.card_buf].bufhidden = "hide"
    vim.bo[lab.card_buf].filetype = "keydojo_info"
  end
  local width = math.min(64, vim.o.columns - 4)
  lab.card = vim.api.nvim_open_win(lab.card_buf, false, {
    relative = "editor",
    anchor = "NE",
    row = 1,
    col = vim.o.columns - 1,
    width = width,
    height = 5,
    style = "minimal",
    border = "rounded",
    title = " keydojo · windows lab ",
    title_pos = "center",
    focusable = false,
    zindex = 160,
  })
  vim.wo[lab.card].wrap = true
  vim.wo[lab.card].linebreak = true
  vim.wo[lab.card].showbreak = "NONE"
  vim.wo[lab.card].breakindent = true
end

local function draw(rows)
  if not lab then
    return
  end
  lab.rows = rows
  M.card()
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
  vim.bo[lab.card_buf].modifiable = true
  vim.api.nvim_buf_set_lines(lab.card_buf, 0, -1, false, lines)
  vim.bo[lab.card_buf].modifiable = false
  vim.api.nvim_buf_clear_namespace(lab.card_buf, ns, 0, -1)
  for _, h in ipairs(hls) do
    vim.api.nvim_buf_set_extmark(lab.card_buf, ns, h[1], h[2], { end_col = h[3], hl_group = h[4] })
  end
end

local function task()
  return M.tasks[lab.i]
end

local function show_task()
  local t = task()
  draw({
    { { ("%d/%d  "):format(lab.i, #M.tasks), "Comment" }, { t.goal, "Title" } },
    {
      { "keys ", "Comment" },
      { tostring(lab.keys), lab.keys > engine.par(t) and "DiagnosticWarn" or "DiagnosticOk" },
      { (" · par %d   "):format(engine.par(t)), "Comment" },
      { table.concat(lab.typed), "Special" },
    },
    lab.hint and { { "answer  ", "Comment" }, { t.solution, "Special" } } or {},
    {},
    { { "? answer · q quit", "Comment" } },
  })
end

local function reset()
  -- one window again (not :only: it would close the card, a float, too)
  local keep = vim.api.nvim_get_current_win()
  if vim.api.nvim_win_get_config(keep).relative ~= "" then
    keep = wins()[1]
    vim.api.nvim_set_current_win(keep)
  end
  for _, w in ipairs(wins()) do
    if w ~= keep then
      pcall(vim.api.nvim_win_close, w, true)
    end
  end
  for name, lines in pairs(M.files) do
    local b = vim.fn.bufadd(M.dir .. "/" .. name)
    vim.fn.bufload(b)
    vim.bo[b].modifiable = true
    vim.api.nvim_buf_set_lines(b, 0, -1, false, lines)
    vim.bo[b].modified = false
  end
  vim.cmd("silent edit " .. vim.fn.fnameescape(M.dir .. "/a.txt"))
  vim.fn.setqflist({}, "r")
  vim.cmd("silent! cclose")
end

local function start_task()
  lab.keys, lab.typed, lab.done, lab.hint, lab.t0 = 0, {}, false, false, nil
  reset()
  if task().setup then
    task().setup()
  end
  show_task()
end

local function complete()
  local t = task()
  lab.done = true
  local par = engine.par(t)
  local grade = engine.grade(lab.keys, par, lab.hint and 2 or 0)
  local ms = lab.t0 and (vim.uv.hrtime() - lab.t0) / 1e6 or nil
  store.record(t.id, grade, lab.keys, par, ms)
  lab.grades[lab.i] = grade
  draw({
    {
      { engine.stars[grade] .. "  ", grade == "perfect" and "DiagnosticOk" or "DiagnosticWarn" },
      { ("%d keys · par %d"):format(lab.keys, par) },
    },
    { { "you       ", "Comment" }, { table.concat(lab.typed), "Special" } },
    { { "shortest  ", "Comment" }, { t.solution, "Special" } },
    { { t.why } },
    { { lab.i < #M.tasks and "Enter next · r again · q quit" or "Enter finish · r again · q quit", "Comment" } },
  })
end

function M.close()
  if not lab then
    return
  end
  local l = lab
  lab = nil
  vim.on_key(nil, ns)
  if l.poll then
    l.poll:stop()
    l.poll:close()
  end
  if l.card and vim.api.nvim_win_is_valid(l.card) then
    vim.api.nvim_win_close(l.card, true)
  end
  if l.card_buf and vim.api.nvim_buf_is_valid(l.card_buf) then
    vim.api.nvim_buf_delete(l.card_buf, { force = true })
  end
  if vim.api.nvim_tabpage_is_valid(l.tab) then
    vim.api.nvim_set_current_tabpage(l.tab)
    vim.cmd("silent! tabclose!")
  end
  for name in pairs(M.files) do
    local b = vim.fn.bufnr(M.dir .. "/" .. name)
    if b > 0 then
      pcall(vim.api.nvim_buf_delete, b, { force = true })
    end
  end
  vim.fn.setqflist({}, "r")
  vim.fn.delete(M.dir, "rf")
  store.save()
end

local function finish()
  local n = 0
  for _, g in pairs(lab.grades) do
    n = n + (g == "perfect" and 1 or 0)
  end
  vim.notify(("Windows lab: %d of %d with ★★★"):format(n, #M.tasks), vim.log.levels.INFO, { title = "keydojo" })
  M.close()
end

local function next_task()
  if lab.i >= #M.tasks then
    return finish()
  end
  lab.i = lab.i + 1
  start_task()
end

-- the lab's own keys, on every buffer you are in while in the lab
local function maps(buf)
  local o = { buffer = buf, nowait = true }
  vim.keymap.set("n", "q", M.close, o)
  vim.keymap.set("n", "?", function()
    if lab and not lab.done then
      lab.keys = math.max(0, lab.keys - 1)
      table.remove(lab.typed)
      lab.hint = true
      show_task()
    end
  end, o)
  vim.keymap.set("n", "<CR>", function()
    if lab and lab.done then
      return next_task()
    end
    vim.api.nvim_feedkeys(vim.keycode("<CR>"), "n", false)
  end, o)
  vim.keymap.set("n", "r", function()
    if lab and lab.done then
      return start_task()
    end
    vim.api.nvim_feedkeys("r", "n", false)
  end, o)
end

local function on_key(key, typed)
  if not lab or lab.done or not typed or typed == "" then
    return
  end
  if engine.relayed(key, typed) then
    return
  end
  if vim.api.nvim_get_current_tabpage() ~= lab.tab then
    return
  end
  local k = vim.fn.keytrans(typed)
  lab.keys = lab.keys + #engine.tokens(k)
  lab.typed[#lab.typed + 1] = k
  lab.t0 = lab.t0 or vim.uv.hrtime()
  vim.schedule(function()
    if lab and not lab.done then
      show_task()
    end
  end)
end

function M.start(tasks_from)
  M.close()
  M.dir = vim.fn.tempname() .. "_keydojo_lab"
  vim.fn.mkdir(M.dir, "p")
  for name, lines in pairs(M.files) do
    vim.fn.writefile(lines, M.dir .. "/" .. name)
  end
  vim.cmd("tabnew")
  vim.cmd("tcd " .. vim.fn.fnameescape(M.dir))
  lab = { tab = vim.api.nvim_get_current_tabpage(), i = tasks_from or 1, grades = {} }
  M.card()
  local group = vim.api.nvim_create_augroup("keydojo_lab", { clear = true })
  vim.api.nvim_create_autocmd("BufEnter", {
    group = group,
    callback = function(a)
      if lab and vim.api.nvim_get_current_tabpage() == lab.tab then
        if vim.bo[a.buf].buftype == "" then
          vim.bo[a.buf].filetype = "keydojo_lab"
          vim.bo[a.buf].buflisted = false -- (not in buffer lists or sessions)
        end
        maps(a.buf)
      end
    end,
  })
  -- leaving Neovim: the lab goes first, so no session plugin saves it
  vim.api.nvim_create_autocmd({ "ExitPre", "VimLeavePre" }, {
    group = group,
    callback = function()
      M.close()
    end,
  })
  vim.api.nvim_create_autocmd("TabClosed", {
    group = group,
    callback = function()
      if lab and not vim.api.nvim_tabpage_is_valid(lab.tab) then
        lab.tab = -1
        M.close()
      end
    end,
  })
  vim.on_key(on_key, ns)
  -- the check, a few times a second (windows, files, the list change in
  -- many ways)
  lab.poll = vim.uv.new_timer()
  lab.poll:start(
    150,
    150,
    vim.schedule_wrap(function()
      if not lab or vim.api.nvim_get_current_tabpage() ~= lab.tab then
        return
      end
      if not vim.api.nvim_win_is_valid(lab.card) then -- (Ctrl-w o took it: back)
        draw(lab.rows)
      end
      if not lab.done and lab.keys > 0 and task().check() then
        complete()
      end
    end)
  )
  start_task()
  maps(vim.api.nvim_get_current_buf())
  return lab
end

function M.state()
  return lab
end

return M

-- How much you use each key family in your real editing (outside keydojo):
-- counted per day, to see the keys you learn show up in your work. Only
-- normal and visual mode keys are looked at, never what you type in insert
-- mode; nothing leaves your machine (setup{ track = true } turns it on).
local store = require("keydojo.store")
local M = {}

local ns = vim.api.nvim_create_namespace("keydojo_usage")
local pending, timer, last_save = {}, nil, 0
M.idle_ms = 1200

-- the keys typed since the last pause, read as commands and counted
function M.flush()
  if #pending == 0 then
    return
  end
  local keys = table.concat(pending)
  pending = {}
  local d = store.load()
  d.usage = d.usage or vim.empty_dict()
  local day = d.usage[store.today()] or vim.empty_dict()
  local kf = require("keydojo.keys")
  for _, st in ipairs(require("keydojo.explain").steps(keys)) do
    for f in pairs(kf.of_step(st)) do
      day[f] = (day[f] or 0) + 1
    end
    -- a run of the same h/j/k/l: the habit the counts replace
    local k = st[1]:match("^([hjkl])[hjkl]*$")
    if k and #st[1] >= 4 and st[1] == k:rep(#st[1]) then
      day.runs = (day.runs or 0) + 1
    end
  end
  d.usage[store.today()] = day
  if vim.uv.now() - last_save > 20000 then
    last_save = vim.uv.now()
    store.save()
  end
end

local function on_key(_, typed)
  if not typed or typed == "" then
    return
  end
  local mode = vim.api.nvim_get_mode().mode
  if not mode:match("^[nvV\22]") or vim.bo.filetype:match("^keydojo") or vim.bo.buftype ~= "" then
    return
  end
  pending[#pending + 1] = vim.fn.keytrans(typed)
  if timer then
    timer:stop()
  else
    timer = vim.uv.new_timer()
  end
  timer:start(M.idle_ms, 0, vim.schedule_wrap(M.flush))
end

function M.start()
  vim.on_key(on_key, ns)
  vim.api.nvim_create_autocmd("VimLeavePre", {
    group = vim.api.nvim_create_augroup("keydojo_usage", { clear = true }),
    callback = function()
      M.flush()
      store.save()
    end,
  })
end

function M.stop()
  vim.on_key(nil, ns)
end

-- Totals per family over n days, from `from` days ago.
function M.window(n, from)
  local d = store.load()
  local out = {}
  for i = from or 0, (from or 0) + n - 1 do
    for f, c in pairs((d.usage or {})[store.today(-i)] or {}) do
      out[f] = (out[f] or 0) + c
    end
  end
  return out
end

return M

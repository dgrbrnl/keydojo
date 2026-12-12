-- keydojo: practise Neovim's keys. Lessons with exercises in a real buffer,
-- your keys against the shortest way, spaced repetition, a daily session,
-- stats (README).
local M = {}

function M.setup(opts)
  opts = opts or {}
  if opts.file then
    vim.g.keydojo_file = opts.file
  end
  local s = require("keydojo.session")
  s.daily_size = opts.daily_size or s.daily_size
end

-- :KeyDojo — today's session: reviews due, then the topic you are on.
function M.daily()
  local items = require("keydojo.session").daily()
  require("keydojo.engine").run({ items = items })
end

-- :KeyDojoTopic [id] — one topic (a menu without an id).
function M.topic(id)
  local session = require("keydojo.session")
  local function run(t)
    require("keydojo.engine").run({ items = session.topic(t) })
  end
  if id and id ~= "" then
    for _, t in ipairs(session.topics()) do
      if t.id == id then
        return run(t)
      end
    end
    return vim.notify("keydojo: no topic " .. id, vim.log.levels.WARN)
  end
  local current = session.current()
  vim.ui.select(session.topics(), {
    prompt = "Topic",
    format_item = function(t)
      local l, _, n = session.progress(t)
      local mark = t == current and "▶" or (session.learned(t) and "✓" or " ")
      return ("%s %-28s %d/%d"):format(mark, t.title, l, n)
    end,
  }, function(t)
    if t then
      run(t)
    end
  end)
end

-- :KeyDojoDrill [code] — more practice: what you know least.
function M.drill(kind)
  local items = require("keydojo.session").drill(kind ~= "" and kind or nil)
  require("keydojo.engine").run({ items = items })
end

-- :KeyDojoReview — everything due.
function M.review()
  local items = require("keydojo.session").due()
  if #items == 0 then
    return vim.notify("keydojo: nothing due for review", vim.log.levels.INFO)
  end
  require("keydojo.engine").run({ items = items })
end

function M.stats()
  require("keydojo.stats").open()
end

-- How many exercises are due (for a statusline or a reminder).
function M.due_count()
  return #require("keydojo.session").due()
end

return M

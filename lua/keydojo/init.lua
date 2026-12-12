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
  for _, k in ipairs({ "timer", "watch_first" }) do -- (true / false)
    if opts[k] ~= nil then
      require("keydojo.engine")[k] = opts[k]
    end
  end
  if opts.breathe ~= nil then -- (seconds a breath of the target; false: still)
    require("keydojo.engine").breathe = opts.breathe
  end
  if opts.dim ~= nil then -- (0-100: how much the editor behind is dimmed)
    require("keydojo.engine").dim = opts.dim == false and 0 or opts.dim
  end
  if opts.remind then
    -- once a day, a few seconds after start: what is due, if you haven't
    -- practised yet today
    vim.defer_fn(M.remind, type(opts.remind) == "number" and opts.remind or 3000)
  end
end

-- The reminder's text, or nil when there is nothing to say (practised
-- today, or already said today).
function M.reminder()
  local store = require("keydojo.store")
  local d = store.load()
  if d.flags.remind == store.today() or d.days[store.today()] then
    return nil
  end
  local due = #require("keydojo.session").due()
  local streak = store.streak()
  local cur = require("keydojo.session").current()
  local what = due > 0 and ("%d exercise%s due for review"):format(due, due == 1 and "" or "s")
    or ("next: %s"):format(cur and cur.title or "a drill")
  local keep = streak > 0 and (" — keep your %d-day streak"):format(streak) or ""
  return ("Vim keys: %s%s · :KeyDojo (5 min)"):format(what, keep)
end

function M.remind()
  local text = M.reminder()
  if text then
    local store = require("keydojo.store")
    store.load().flags.remind = store.today()
    store.save()
    vim.notify(text, vim.log.levels.INFO, { title = "keydojo" })
  end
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
    require("keydojo.engine").run({ items = session.topic(t), kind = "topic" })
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

-- :KeyDojoHere — practise on the file you are in (the lines around the
-- cursor): get to marked spots, change marked words, lines, parentheses.
function M.here()
  local items = require("keydojo.gen").here(0, 0, 10)
  require("keydojo.engine").run({ items = items })
end

-- The key coach saw a habit (session.flag): its exercises come back today.
function M.flag(kind)
  return require("keydojo.session").flag(kind)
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

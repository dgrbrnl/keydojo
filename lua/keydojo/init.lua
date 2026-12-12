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
  if opts.track then -- (count the key families you use in real editing)
    require("keydojo.usage").start()
  end
  for _, k in ipairs({ "timer", "watch_first" }) do -- (true / false)
    if opts[k] ~= nil then
      require("keydojo.engine")[k] = opts[k]
    end
  end
  if opts.animate == false then -- (no breathing target, no hopping ghost)
    require("keydojo.engine").breathe = false
    require("keydojo.engine").ghost_ms = nil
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

-- :KeyDojo [minutes] — today's session: reviews due, then the topic you
-- are on, then fresh ones; 5, 10 (the default) or 15 minutes.
function M.daily(minutes)
  local size = ({ ["5"] = 6, ["10"] = 10, ["15"] = 15 })[tostring(minutes or "")]
  local items = require("keydojo.session").daily(size)
  require("keydojo.engine").run({ items = items, kind = "daily" })
end

-- :KeyDojoPlace — a placement test: one exercise a topic; the ones you do
-- well count as learned, so you start where you are.
function M.placement()
  local session = require("keydojo.session")
  require("keydojo.engine").run({
    items = session.placement(),
    kind = "placement",
    on_done = function(results)
      local n = session.place(results)
      local cur = session.current()
      return ("Placed: %d topics learned · you go on with %s"):format(n, cur and cur.title or "drills")
    end,
  })
end

-- :KeyDojoSprint — 60 seconds of fresh exercises, one after another; how
-- many ★★★ you get (your best is kept).
M.sprint_seconds = 60
function M.sprint()
  local store = require("keydojo.store")
  require("keydojo.engine").run({
    items = require("keydojo.gen").fresh(80),
    kind = "sprint",
    deadline = vim.uv.hrtime() + M.sprint_seconds * 1e9,
    on_done = function(results)
      local n = 0
      for _, r in ipairs(results) do
        n = n + (r.grade == "perfect" and 1 or 0)
      end
      local d = store.load()
      d.sprint = d.sprint or { best = 0 }
      local best = n > d.sprint.best
      d.sprint.best = math.max(d.sprint.best, n)
      d.sprint.last = n
      store.save()
      return ("Sprint: %d ★★★ in %d s%s"):format(
        n,
        M.sprint_seconds,
        best and " — a new best!" or (" · best " .. d.sprint.best)
      )
    end,
  })
end

-- :KeyDojoTopic [id] — one topic (a menu without an id).
function M.topic(id)
  local session = require("keydojo.session")
  local function run(t)
    require("keydojo.engine").run({ items = session.topic(t), kind = "topic" })
  end
  local all = vim.list_extend(vim.list_slice(session.topics()), session.plugin_topics())
  if id and id ~= "" then
    for _, t in ipairs(all) do
      if t.id == id then
        return run(t)
      end
    end
    return vim.notify("keydojo: no topic " .. id, vim.log.levels.WARN)
  end
  local current = session.current()
  vim.ui.select(all, {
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
  local session = require("keydojo.session")
  if kind == "keys" then -- (the key families you miss most)
    local items = session.drill_keys()
    if #items == 0 then
      return vim.notify("keydojo: no weak keys yet — practise a few days first", vim.log.levels.INFO)
    end
    return require("keydojo.engine").run({ items = items, kind = "drill" })
  end
  local items = session.drill(kind ~= "" and kind or nil)
  require("keydojo.engine").run({ items = items, kind = "drill" })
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

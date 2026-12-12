-- Progress, kept in stdpath("data")/keydojo.json (vim.g.keydojo_file to move
-- it).
--   exercises  per exercise id: box (0 new … 5 mastered), due date, attempts,
--              best keys, the last grade, when it was last done
--   days       per day: exercises done, perfect ones, keys used, par
--   intro      topics whose lesson card was shown
-- Spaced repetition (Leitner boxes): perfect moves an exercise up 2 boxes,
-- good 1, done keeps it near the start, a miss sends it back to 1; the box
-- says how many days until it comes back.
local M = {}

M.intervals = { [0] = 0, 1, 2, 4, 8, 16 } -- days until due, per box
M.mastered = 3 -- box from which an exercise counts as learned

local cache

local function path()
  return vim.g.keydojo_file or (vim.fn.stdpath("data") .. "/keydojo.json")
end

local function read(file)
  local f = io.open(file, "r")
  if not f then
    return nil
  end
  local ok, d = pcall(vim.json.decode, f:read("*a"))
  f:close()
  return ok and type(d) == "table" and d or nil
end

function M.load()
  if cache and cache.path == path() then
    return cache.data
  end
  local data = read(path()) or {}
  data.exercises = data.exercises or vim.empty_dict()
  data.days = data.days or vim.empty_dict()
  data.intro = data.intro or vim.empty_dict()
  data.flags = data.flags or vim.empty_dict()
  cache = { path = path(), data = data }
  return data
end

-- Two records of progress as one (two machines, or this Neovim and the
-- file another one wrote meanwhile): an exercise from whichever practised
-- it last (more attempts on the same day); days, key families and usage
-- the larger of each count; what was seen, seen; the best sprint. On a tie
-- `b` wins (save passes what is in memory as b).
function M.merge(a, b)
  a, b = a or {}, b or {}
  local out = {}
  local function newer(x, y)
    if not x then
      return y
    end
    if not y then
      return x
    end
    if (x.last or "") ~= (y.last or "") then
      return (x.last or "") > (y.last or "") and x or y
    end
    return (x.attempts or 0) > (y.attempts or 0) and x or y -- (a tie: the second, the newer copy)
  end
  local function each(field, fn)
    local t = vim.empty_dict()
    for k in pairs(a[field] or {}) do
      t[k] = true
    end
    for k in pairs(b[field] or {}) do
      t[k] = true
    end
    local r = vim.empty_dict()
    for k in pairs(t) do
      r[k] = fn((a[field] or {})[k], (b[field] or {})[k])
    end
    out[field] = r
  end
  local function max_counts(x, y)
    if not x or not y then
      return x or y
    end
    local r = vim.empty_dict()
    for k, v in pairs(x) do
      r[k] = type(v) == "number" and math.max(v, tonumber(y[k]) or 0) or v
    end
    for k, v in pairs(y) do
      if r[k] == nil then
        r[k] = v
      end
    end
    return r
  end
  each("exercises", newer)
  each("days", max_counts)
  each("keys", max_counts)
  each("usage", max_counts)
  each("intro", function(x, y)
    return x or y
  end)
  each("flags", function(x, y)
    if type(x) == "string" and type(y) == "string" then
      return x > y and x or y
    end
    return x or y
  end)
  out.sprint = max_counts(a.sprint, b.sprint)
  return out
end

-- Write the progress, merged with what is in the file now (another
-- Neovim, or a sync, may have written to it since this one read it).
function M.save()
  local merged = M.merge(read(path()), M.load())
  cache = { path = path(), data = merged }
  local f = io.open(path(), "w")
  if f then
    f:write(vim.json.encode(merged))
    f:close()
  end
end

-- Bring in another machine's progress file (:KeyDojoMerge {file}).
function M.merge_file(file)
  local other = read(vim.fn.expand(file))
  if not other then
    return false
  end
  cache = { path = path(), data = M.merge(M.load(), other) }
  M.save()
  return true
end

function M.today(offset)
  return os.date("%Y-%m-%d", os.time() + (offset or 0) * 86400)
end

function M.get(id)
  return M.load().exercises[id]
end

-- Record one attempt. grade: "perfect" | "good" | "done" | "missed".
-- An exercise made on the spot (id "gen:…") counts in the days, not in the
-- boxes: it won't come again. ms: how long it took (first key to done).
function M.fluent_ms(par)
  return 1200 + 450 * par
end

function M.record(id, grade, keys, par, ms)
  local d = M.load()
  local gen = id:match("^gen:") ~= nil
  local e = (not gen and d.exercises[id]) or { box = 0, attempts = 0 }
  e.box = e.box or 0 -- (an entry written by hand or by an older version)
  e.attempts = (e.attempts or 0) + 1
  if grade == "perfect" then
    e.box = math.min(5, e.box + 2)
  elseif grade == "good" then
    e.box = math.min(5, e.box + 1)
  elseif grade == "done" then
    e.box = math.max(1, math.min(e.box, 2) - 1)
  else
    e.box = 1
  end
  e.due = M.today(M.intervals[e.box])
  e.last_grade = grade
  e.last = M.today()
  if keys and grade ~= "missed" then
    e.best = math.min(e.best or math.huge, keys)
  end
  if ms and grade == "perfect" then
    e.best_ms = math.floor(math.min(e.best_ms or math.huge, ms))
    e.fluent = e.fluent or e.best_ms <= M.fluent_ms(par)
  end
  if not gen then
    d.exercises[id] = e
  end
  local day = d.days[M.today()] or { n = 0, perfect = 0, keys = 0, par = 0 }
  day.n = day.n + 1
  day.perfect = day.perfect + (grade == "perfect" and 1 or 0)
  day.fresh = (day.fresh or 0) + (gen and 1 or 0)
  if keys and grade ~= "missed" then
    day.keys, day.par = day.keys + keys, day.par + par
  end
  d.days[M.today()] = day
  M.save()
  return e
end

-- Is the exercise due for review (seen before and its day has come)?
function M.due(id)
  local e = M.get(id)
  return e ~= nil and e.box > 0 and (e.due or "") <= M.today()
end

function M.learned(id)
  local e = M.get(id)
  return e ~= nil and e.box >= M.mastered
end

-- Days in a row with practice, up to today (or yesterday, before today's).
function M.streak()
  local days = M.load().days
  local n, i = 0, days[M.today()] and 0 or 1
  while days[M.today(-i)] do
    n, i = n + 1, i + 1
  end
  return n
end

-- Totals over the last n days (from `from` days ago): exercises, perfect,
-- keys, par.
function M.window(n, from)
  local t = { n = 0, perfect = 0, keys = 0, par = 0, days = 0 }
  for i = from or 0, (from or 0) + n - 1 do
    local d = M.load().days[M.today(-i)]
    if d then
      t.n, t.perfect, t.keys, t.par, t.days =
        t.n + d.n, t.perfect + d.perfect, t.keys + d.keys, t.par + d.par, t.days + 1
    end
  end
  return t
end

function M.reset_cache()
  cache = nil
end

return M

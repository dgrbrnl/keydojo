-- What to practise.
--   daily    reviews that are due first (up to 6), then the topic you are on:
--            its exercises not yet learned, until 10 in all
--   topic    every exercise of one topic (the lesson card first)
--   review   everything due
--   daily and drill end with fresh ones: made on the spot (gen.lua)
-- Progression: topics are learned in order; the one you are on is the first
-- not yet learned (80% of its exercises in box 3 or higher). You can open
-- any topic, but the daily session follows the order.
local store = require("keydojo.store")
local lessons = require("keydojo.lessons")
local M = {}

M.daily_size, M.daily_reviews, M.daily_fresh, M.daily_weak = 10, 6, 2, 2
M.topic_done = 0.8

function M.topics()
  return lessons
end

-- Topics for plugins you have (their `requires` loads): outside the
-- progression, there to practise.
function M.plugin_topics()
  local out = {}
  for _, t in ipairs(require("keydojo.lessons_plugins")) do
    if pcall(require, t.requires) then
      out[#out + 1] = t
    end
  end
  return out
end

function M.find(id)
  for _, t in ipairs(vim.list_extend(vim.list_slice(lessons), require("keydojo.lessons_plugins"))) do
    for _, ex in ipairs(t.exercises) do
      if ex.id == id then
        return t, ex
      end
    end
  end
end

-- How far a topic is: learned, seen, total.
function M.progress(topic)
  local learned, seen = 0, 0
  for _, ex in ipairs(topic.exercises) do
    local e = store.get(ex.id)
    if e then
      seen = seen + 1
      if e.box >= store.mastered then
        learned = learned + 1
      end
    end
  end
  return learned, seen, #topic.exercises
end

function M.learned(topic)
  local l, _, n = M.progress(topic)
  return l / n >= M.topic_done
end

-- The topic you are on: the first one not learned.
function M.current()
  for i, t in ipairs(lessons) do
    if not M.learned(t) then
      return t, i
    end
  end
  return nil, #lessons + 1
end

function M.due()
  local out = {}
  for _, t in ipairs(lessons) do
    for _, ex in ipairs(t.exercises) do
      if store.due(ex.id) then
        out[#out + 1] = { topic = t, ex = ex, review = true }
      end
    end
  end
  -- the ones you struggle with first (lowest box), then the oldest
  table.sort(out, function(a, b)
    local ea, eb = store.get(a.ex.id), store.get(b.ex.id)
    if ea.box ~= eb.box then
      return ea.box < eb.box
    end
    return (ea.due or "") < (eb.due or "")
  end)
  return out
end

-- size: how many (5 minutes ≈ 6, 10 ≈ 10, 15 ≈ 15)
function M.daily(size)
  size = (size or M.daily_size) - M.daily_fresh
  local items = vim.list_slice(M.due(), 1, M.daily_reviews)
  local taken = {}
  for _, it in ipairs(items) do
    taken[it.ex.id] = true
  end
  -- the key families you miss most: two exercises that use them
  local weak_items = M.drill_keys(true)
  local added = 0
  for _, it in ipairs(weak_items) do
    if added >= M.daily_weak or #items >= size then
      break
    end
    if not taken[it.ex.id] and store.get(it.ex.id) then
      it.review, it.weak = true, true
      items[#items + 1] = it
      taken[it.ex.id] = true
      added = added + 1
    end
  end
  local function add_from(topic)
    for _, ex in ipairs(topic.exercises) do
      if #items >= size then
        return
      end
      local e = store.get(ex.id)
      if not taken[ex.id] and not (e and e.box >= store.mastered) and not store.due(ex.id) then
        items[#items + 1] = { topic = topic, ex = ex }
        taken[ex.id] = true
      end
    end
  end
  -- the topic you are on, then (when it is all done) the next ones
  local _, i = M.current()
  for k = i, #lessons do
    add_from(lessons[k])
    if #items >= size then
      break
    end
  end
  -- everything learned: keep it fresh with the oldest
  if #items == 0 then
    local all = {}
    for _, t in ipairs(lessons) do
      for _, ex in ipairs(t.exercises) do
        all[#all + 1] = { topic = t, ex = ex, review = true, last = (store.get(ex.id) or {}).last or "" }
      end
    end
    table.sort(all, function(a, b)
      return a.last < b.last
    end)
    items = vim.list_slice(all, 1, size)
  end
  return vim.list_extend(items, require("keydojo.gen").fresh(M.daily_fresh))
end

-- More practice (:KeyDojoDrill): the exercises you know least first (lowest
-- box; the ones never seen in lesson order, the others mixed), from the
-- topics you have reached — or, with "code", from the code topics.
function M.drill(kind)
  local pool = {}
  local _, cur = M.current()
  for i, t in ipairs(lessons) do
    local code = t.id:match("^code_") ~= nil
    local _, seen = M.progress(t)
    local take
    if kind == "code" then
      take = code
    else
      take = i <= cur or seen > 0
    end
    if take then
      for j, ex in ipairs(t.exercises) do
        local e = store.get(ex.id)
        pool[#pool + 1] = {
          topic = t,
          ex = ex,
          review = e ~= nil, -- (a lesson card before a topic's first one)
          box = e and e.box or 0,
          order = e and math.random() or (i * 100 + j) / 1e6,
        }
      end
    end
  end
  table.sort(pool, function(a, b)
    if a.box ~= b.box then
      return a.box < b.box
    end
    return a.order < b.order
  end)
  local items = vim.list_slice(pool, 1, M.daily_size - 3)
  return vim.list_extend(items, require("keydojo.gen").fresh(3, kind == "code"))
end

-- The key coach (or anything watching your real editing) says which
-- habit it saw: "counts" (j j j j, dd dd dd), "find" (l l l l), "words",
-- "line" ($a instead of A), "ops" (x x x instead of dw): the
-- exercises for it come back today (up to 3, once a day per habit).
M.coach_topics = {
  counts = { "counts" },
  find = { "find", "line" },
  words = { "words" },
  line = { "line", "insert" },
  ops = { "operators", "objects" },
}

function M.flag(kind)
  local d = store.load()
  if d.flags[kind] == store.today() or not M.coach_topics[kind] then
    return 0
  end
  d.flags[kind] = store.today()
  local n = 0
  for _, t in ipairs(lessons) do
    if vim.tbl_contains(M.coach_topics[kind], t.id) then
      for _, ex in ipairs(t.exercises) do
        local e = store.get(ex.id)
        if e and n < 3 and (e.due or "") > store.today() then
          e.due = store.today()
          n = n + 1
        end
      end
    end
  end
  store.save()
  return n
end

-- A placement test: one exercise from each topic (its last, the hardest);
-- the topics you do with ★★★ or ★★☆ count as learned (never lowered).
function M.placement()
  local items = {}
  for _, t in ipairs(lessons) do
    items[#items + 1] = { topic = t, ex = t.exercises[#t.exercises], review = true, nocard = true }
  end
  return items
end

function M.place(results)
  local placed, topics = 0, {}
  for _, r in ipairs(results) do
    if r.grade == "perfect" or r.grade == "good" then
      local t = M.find(r.id)
      if t and not topics[t.id] then
        topics[t.id] = true
        placed = placed + 1
        store.load().intro[t.id] = true
        for _, ex in ipairs(t.exercises) do
          local e = store.get(ex.id)
          if not (e and e.box >= store.mastered) then
            local d = store.load()
            d.exercises[ex.id] = vim.tbl_extend("force", e or { attempts = 0 }, {
              box = store.mastered,
              due = store.today(store.intervals[store.mastered]),
              last = store.today(),
              placed = true,
            })
          end
        end
      end
    end
  end
  store.save()
  return placed
end

-- Drill the key families you miss most: exercises whose shortest way uses
-- them, the ones you know least first.
-- (seen_only: only exercises you have done before)
function M.drill_keys(seen_only)
  local weak = require("keydojo.keys").weakest(3)
  local want = {}
  for _, w in ipairs(weak) do
    want[w[1]] = true
  end
  local pool = {}
  for _, t in ipairs(lessons) do
    for _, ex in ipairs(t.exercises) do
      local uses = require("keydojo.keys").of(ex.solution)
      local hit = false
      for f in pairs(want) do
        hit = hit or uses[f] == true
      end
      if hit and (not seen_only or store.get(ex.id)) then
        local e = store.get(ex.id)
        pool[#pool + 1] = { topic = t, ex = ex, review = e ~= nil, box = e and e.box or 0, r = math.random() }
      end
    end
  end
  table.sort(pool, function(a, b)
    if a.box ~= b.box then
      return a.box < b.box
    end
    return a.r < b.r
  end)
  return vim.list_slice(pool, 1, M.daily_size), weak
end

function M.topic(topic)
  local items = {}
  for _, ex in ipairs(topic.exercises) do
    items[#items + 1] = { topic = topic, ex = ex }
  end
  return items
end

return M

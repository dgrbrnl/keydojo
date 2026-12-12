-- What to practise.
--   daily    reviews that are due first (up to 6), then the topic you are on:
--            its exercises not yet learned, until 10 in all
--   topic    every exercise of one topic (the lesson card first)
--   review   everything due
-- Progression: topics are learned in order; the one you are on is the first
-- not yet learned (80% of its exercises in box 3 or higher). You can open
-- any topic, but the daily session follows the order.
local store = require("keydojo.store")
local lessons = require("keydojo.lessons")
local M = {}

M.daily_size, M.daily_reviews = 10, 6
M.topic_done = 0.8

function M.topics()
  return lessons
end

function M.find(id)
  for _, t in ipairs(lessons) do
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

function M.daily()
  local items = vim.list_slice(M.due(), 1, M.daily_reviews)
  local taken = {}
  for _, it in ipairs(items) do
    taken[it.ex.id] = true
  end
  local function add_from(topic)
    for _, ex in ipairs(topic.exercises) do
      if #items >= M.daily_size then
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
    if #items >= M.daily_size then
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
    items = vim.list_slice(all, 1, M.daily_size)
  end
  return items
end

function M.topic(topic)
  local items = {}
  for _, ex in ipairs(topic.exercises) do
    items[#items + 1] = { topic = topic, ex = ex }
  end
  return items
end

return M

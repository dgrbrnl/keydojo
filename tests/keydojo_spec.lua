-- keydojo: tests/run.sh, CI. Progress goes to a temp file.
local lib = dofile(vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":h") .. "/lib.lua")

lib.run(function()
  vim.g.keydojo_file = lib.TMP .. "/keydojo.json"
  local store = require("keydojo.store")
  local engine = require("keydojo.engine")
  local session = require("keydojo.session")
  local lessons = require("keydojo.lessons")

  -- the lessons are well formed
  local ids, bad = {}, {}
  local n_ex = 0
  for _, t in ipairs(lessons) do
    if not (t.id and t.title and t.intro and t.keys and #t.exercises >= 3) then
      bad[#bad + 1] = t.id or "?"
    end
    for _, ex in ipairs(t.exercises) do
      n_ex = n_ex + 1
      if ids[ex.id] then
        bad[#bad + 1] = "duplicate " .. ex.id
      end
      ids[ex.id] = true
      local p = engine.parse(ex)
      local ok = ex.goal and ex.solution and ex.why and ex.hint and (ex.kind == "move" or ex.kind == "edit")
      if ex.kind == "move" and not p.target then
        ok = false
      end
      if ex.kind == "edit" and not p.expected then
        ok = false
      end
      if not ok then
        bad[#bad + 1] = ex.id
      end
    end
  end
  lib.check(("%d topics, %d exercises, all well formed"):format(#lessons, n_ex), #bad == 0, vim.inspect(bad))
  lib.check("13 topics, 60+ exercises", #lessons == 13 and n_ex >= 60, n_ex)

  -- keys: <Esc>, <CR>, <C-v> count as one
  lib.check(
    "keycount",
    engine.keycount("ci(x<Esc>") == 5 and engine.keycount("/a<CR>") == 3 and engine.keycount("<C-v>2jd") == 4
  )
  lib.check(
    "grades",
    engine.grade(3, 3) == "perfect"
      and engine.grade(5, 3) == "good"
      and engine.grade(9, 3) == "done"
      and engine.grade(3, 3, true) == "good"
  )

  -- every exercise, played with its solution in the real practice window:
  -- not reached at the start, reached after, perfect at exactly par keys
  for _, t in ipairs(lessons) do
    store.load().intro[t.id] = true -- (no lesson cards here)
  end
  local failed = {}
  for _, t in ipairs(lessons) do
    for _, ex in ipairs(t.exercises) do
      local ui = engine.run({ items = { { topic = t, ex = ex } } })
      vim.wait(20)
      local at_start = engine.reached(ex, ui.parsed, ui.buf, ui.win)
      vim.api.nvim_feedkeys(vim.keycode(ex.solution), "tx", false)
      vim.wait(500, function()
        return ui.done
      end, 10)
      local r = ui.session.results[1]
      if at_start or not ui.done or not r or r.grade ~= "perfect" or r.keys ~= engine.par(ex) then
        failed[#failed + 1] = {
          ex.id,
          at_start = at_start,
          done = ui.done,
          keys = ui.keys,
          par = engine.par(ex),
          lines = vim.api.nvim_buf_get_lines(ui.buf, 0, -1, false),
          cursor = vim.api.nvim_win_get_cursor(ui.win),
          mode = vim.api.nvim_get_mode().mode,
        }
      end
      if vim.api.nvim_get_mode().mode ~= "n" then
        vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "tx", false)
      end
      engine.close()
    end
  end
  lib.check("every solution: perfect at exactly par keys", #failed == 0, vim.inspect(failed))

  -- a slower way still counts, with fewer stars
  local t1, ex1 = session.find("words.forward")
  local ui = engine.run({ items = { { topic = t1, ex = ex1 } } })
  vim.wait(20)
  vim.api.nvim_feedkeys("www", "tx", false)
  vim.wait(500, function()
    return ui.done
  end, 10)
  lib.check(
    "www instead of 3w: done, graded good",
    ui.done and ui.session.results[1].grade == "good",
    vim.inspect(ui.session.results)
  )
  local info = table.concat(vim.api.nvim_buf_get_lines(ui.info_buf, 0, -1, false), "\n")
  lib.check(
    "the result shows the shortest way and why",
    info:find("3w", 1, true) and info:find("three words", 1, true) ~= nil,
    info
  )
  engine.close()

  -- skip (F3) and hint (F1)
  ui = engine.run({ items = { { topic = t1, ex = ex1 } } })
  vim.wait(20)
  vim.api.nvim_feedkeys(vim.keycode("<F1>"), "tx", false)
  vim.wait(20)
  info = table.concat(vim.api.nvim_buf_get_lines(ui.info_buf, 0, -1, false), "\n")
  lib.check("F1 shows the hint", info:find("a count with w", 1, true) ~= nil, info)
  vim.api.nvim_feedkeys("3w", "tx", false)
  vim.wait(500, function()
    return ui.done
  end, 10)
  lib.check("with the hint: good at best", ui.session.results[1].grade == "good" and ui.session.results[1].keys == 2)
  engine.close()
  -- the leader keys: a Mac sends brightness / media for F1-F10 without fn
  vim.g.mapleader = " "
  ui = engine.run({ items = { { topic = t1, ex = ex1 } } })
  vim.wait(20)
  vim.api.nvim_feedkeys("w", "tx", false)
  vim.api.nvim_feedkeys(" h", "tx", false)
  vim.wait(20)
  info = table.concat(vim.api.nvim_buf_get_lines(ui.info_buf, 0, -1, false), "\n")
  lib.check(
    "Space h: the hint, its keys not counted; the card names Space keys",
    ui.hint_shown and ui.keys == 1 and info:find("Space h hint", 1, true) ~= nil,
    vim.inspect({ keys = ui.keys, hint = ui.hint_shown, info = info })
  )
  vim.api.nvim_feedkeys(" r", "tx", false)
  vim.wait(20)
  lib.check(
    "Space r: again from the start",
    ui.keys == 0 and not ui.hint_shown and vim.api.nvim_win_get_cursor(ui.win)[2] == 0
  )
  vim.api.nvim_feedkeys(" n", "tx", false)
  vim.wait(50)
  lib.check("Space n: skipped", ui.done and ui.session.results[#ui.session.results].grade == "missed")
  vim.api.nvim_feedkeys(" q", "tx", false)
  vim.wait(50)
  lib.check("Space q: closed", engine.state() == nil)
  vim.g.mapleader = nil

  -- the target is marked apart from the cursor
  ui = engine.run({ items = { { topic = t1, ex = ex1 } } })
  vim.wait(20)
  local marks = vim.api.nvim_buf_get_extmarks(ui.buf, -1, 0, -1, { details = true })
  local tgt = marks[1] and marks[1][4]
  local thl = vim.api.nvim_get_hl(0, { name = "KeyDojoTarget" })
  lib.check(
    "target: own colour (not a link) and a ▲ under it",
    tgt and tgt.hl_group == "KeyDojoTarget" and thl.bg ~= nil and not thl.link and tgt.virt_lines ~= nil,
    vim.inspect({ tgt, thl })
  )
  engine.close()

  ui = engine.run({ items = { { topic = t1, ex = ex1 } } })
  vim.wait(20)
  vim.api.nvim_feedkeys(vim.keycode("<F3>"), "tx", false)
  vim.wait(100)
  lib.check("F3 skips: missed", ui.done and ui.session.results[1].grade == "missed")
  engine.close()

  -- repetition: boxes and due days
  vim.fn.delete(vim.g.keydojo_file)
  store.reset_cache()
  local e = store.record("x.a", "perfect", 2, 2)
  lib.check("perfect: box 2, due in 2 days", e.box == 2 and e.due == store.today(2), vim.inspect(e))
  e = store.record("x.a", "good", 3, 2)
  lib.check(
    "then good: box 3 (learned), due in 4 days",
    e.box == 3 and e.due == store.today(4) and store.learned("x.a")
  )
  e = store.record("x.a", "missed", nil, 2)
  lib.check("a miss: back to box 1, tomorrow", e.box == 1 and e.due == store.today(1))
  lib.check("not due today", not store.due("x.a"))
  store.load().exercises["x.a"].due = store.today(-1)
  lib.check("due when its day has come", store.due("x.a"))
  lib.check("streak 1, today 3", store.streak() == 1 and store.window(1).n == 3)
  store.load().days[store.today(-1)] = { n = 1, perfect = 0, keys = 0, par = 0 }
  lib.check("streak counts days in a row", store.streak() == 2)

  -- progression and sessions
  vim.fn.delete(vim.g.keydojo_file)
  store.reset_cache()
  local cur = session.current()
  lib.check("you start on the first topic", cur == lessons[1])
  local daily = session.daily()
  lib.check(
    "a new learner's day: 10 new exercises in order",
    #daily == 10 and daily[1].ex.id == lessons[1].exercises[1].id,
    #daily
  )
  for _, ex in ipairs(lessons[1].exercises) do
    store.record(ex.id, "perfect", 1, 1)
    store.record(ex.id, "perfect", 1, 1)
  end
  lib.check("a topic learned → the next one", session.current() == lessons[2] and session.learned(lessons[1]))
  local first_id = lessons[1].exercises[1].id
  store.load().exercises[first_id].due = store.today(-1)
  daily = session.daily()
  lib.check("reviews due come first", daily[1].ex.id == first_id and daily[1].review, vim.inspect(daily[1].ex.id))
  local n_review = 0
  for _, it in ipairs(daily) do
    n_review = n_review + (it.review and 1 or 0)
  end
  lib.check("then new ones from the current topic", n_review == 1 and daily[2].topic == lessons[2])

  -- the lesson card comes first for a new topic, Enter starts
  vim.fn.delete(vim.g.keydojo_file)
  store.reset_cache()
  ui = engine.run({ items = session.topic(lessons[2]) })
  vim.wait(20)
  info = table.concat(vim.api.nvim_buf_get_lines(ui.info_buf, 0, -1, false), "\n")
  lib.check(
    "lesson card first",
    ui.card == "lesson" and info:find(lessons[2].intro[1]:sub(1, 20), 1, true) ~= nil,
    info
  )
  vim.api.nvim_feedkeys(vim.keycode("<CR>"), "tx", false)
  vim.wait(50)
  lib.check("Enter: the first exercise", ui.card == nil and ui.ex == lessons[2].exercises[1])
  vim.api.nvim_feedkeys(vim.keycode(ui.ex.solution), "tx", false)
  vim.wait(500, function()
    return ui.done
  end, 10)
  vim.api.nvim_feedkeys(vim.keycode("<CR>"), "tx", false)
  vim.wait(50)
  lib.check("Enter: the next exercise", ui.ex == lessons[2].exercises[2] and not ui.done)
  engine.close()
  ui = engine.run({ items = session.topic(lessons[2]) })
  vim.wait(20)
  lib.check("the card only once", ui.card == nil)
  engine.close()

  -- stats
  local text = {}
  for _, row in ipairs(require("keydojo.stats").lines()) do
    local s = ""
    for _, seg in ipairs(row) do
      s = s .. seg[1]
    end
    text[#text + 1] = s
  end
  text = table.concat(text, "\n")
  lib.check(
    "stats: streak, week, due, every topic with a bar",
    text:find("Streak", 1, true)
      and text:find("Due for review", 1, true)
      and text:find(lessons[13].title, 1, true)
      and text:find("░", 1, true) ~= nil,
    text
  )
  local ok = pcall(vim.cmd, "KeyDojoStats")
  lib.check(":KeyDojoStats opens", ok and vim.bo.filetype == "keydojo_stats")
  vim.cmd("close")
  lib.check(
    "commands",
    vim.fn.exists(":KeyDojo") == 2 and vim.fn.exists(":KeyDojoTopic") == 2 and vim.fn.exists(":KeyDojoReview") == 2
  )
end)

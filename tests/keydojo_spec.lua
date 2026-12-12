-- keydojo: tests/run.sh, CI. Progress goes to a temp file.
local lib = dofile(vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":h") .. "/lib.lua")

lib.run(function()
  vim.g.keydojo_file = lib.TMP .. "/keydojo.json"
  local store = require("keydojo.store")
  local engine = require("keydojo.engine")
  local session = require("keydojo.session")
  local lessons = require("keydojo.lessons")
  -- (most checks type straight away: no watching first, no clock)
  engine.watch_first, engine.timer = false, false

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
  lib.check("29 topics, 135+ exercises", #lessons == 29 and n_ex >= 135, n_ex)
  local code_n, langs_ok = 0, true
  for _, t in ipairs(lessons) do
    if t.id:match("^code_") then
      for _, ex in ipairs(t.exercises) do
        code_n = code_n + 1
        langs_ok = langs_ok and require("keydojo.engine").langs[ex.lang] ~= nil
      end
    end
  end
  lib.check("30+ code exercises, each with a known language", code_n >= 30 and langs_ok, code_n)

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
      and engine.grade(3, 3, 1) == "good"
      and engine.grade(3, 3, 2) == "done"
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

  -- the other ways shown as just as short: as short, and they work
  local bad_also = {}
  for _, t in ipairs(lessons) do
    for _, ex in ipairs(t.exercises) do
      for _, alt in ipairs(ex.also or {}) do
        local ui = engine.run({ items = { { topic = t, ex = ex } } })
        vim.wait(20)
        vim.api.nvim_feedkeys(vim.keycode(alt), "tx", false)
        vim.wait(500, function()
          return ui.done
        end, 10)
        local r = ui.session.results[1]
        if not (r and r.grade == "perfect" and engine.keycount(alt) == engine.par(ex)) then
          bad_also[#bad_also + 1] = ex.id .. " " .. alt
        end
        if vim.api.nvim_get_mode().mode ~= "n" then
          vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "tx", false)
        end
        engine.close()
      end
    end
  end
  lib.check("other short ways: as short, and they work", #bad_also == 0, vim.inspect(bad_also))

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

  -- code: highlighted as its language (treesitter; lua's parser ships with
  -- Neovim), comment string and indent from it, no filetype of its own
  local tc, exc = session.find("code_comments.gcc")
  ui = engine.run({ items = { { topic = tc, ex = exc } } })
  vim.wait(20)
  lib.check(
    "code: lua highlighting, -- comments, filetype stays keydojo",
    vim.treesitter.highlighter.active[ui.buf] ~= nil
      and vim.bo[ui.buf].commentstring == "-- %s"
      and vim.bo[ui.buf].filetype == "keydojo",
    vim.inspect({ vim.bo[ui.buf].commentstring, vim.bo[ui.buf].syntax })
  )
  local pc = vim.api.nvim_win_get_config(ui.win)
  local function chunk_text(t)
    return type(t) == "table" and (t[1] and t[1][1] or "") or (t or "")
  end
  lib.check(
    "practice window: language title, keys in the footer",
    chunk_text(pc.title):find("lua", 1, true) and chunk_text(pc.footer):find("hint", 1, true) ~= nil,
    vim.inspect({ pc.title, pc.footer })
  )
  engine.close()

  -- hints in three steps, the typed keys shown, over par said
  ui = engine.run({ items = { { topic = t1, ex = ex1 } } })
  vim.wait(20)
  vim.api.nvim_feedkeys("wwb", "tx", false)
  for _ = 1, 3 do
    vim.api.nvim_feedkeys(vim.keycode("<F1>"), "tx", false)
  end
  vim.wait(20)
  info = table.concat(vim.api.nvim_buf_get_lines(ui.info_buf, 0, -1, false), "\n")
  lib.check(
    "second hint: the whole way from here; typed keys on the card",
    ui.hint_level == 2 and info:find("from here  2w", 1, true) and info:find("wwb", 1, true) ~= nil,
    info
  )
  lib.check("over par is said", info:find("over par", 1, true) ~= nil, info)
  engine.close()
  ui = engine.run({ items = { { topic = t1, ex = ex1 } } })
  vim.wait(20)
  vim.api.nvim_feedkeys(vim.keycode("<F1>"), "tx", false)
  vim.wait(20)
  info = table.concat(vim.api.nvim_buf_get_lines(ui.info_buf, 0, -1, false), "\n")
  local ghosts = #vim.api.nvim_buf_get_extmarks(ui.buf, vim.api.nvim_create_namespace("keydojo_ghost"), 0, -1, {})
  lib.check(
    "first hint: the next step, explained, and a ghost cursor shows where it lands",
    info:find("next  3w  3× to the next word", 1, true) and ghosts > 0,
    { info, ghosts }
  )
  vim.api.nvim_feedkeys("3w", "tx", false)
  vim.wait(500, function()
    return ui.done
  end, 10)
  info = table.concat(vim.api.nvim_buf_get_lines(ui.info_buf, 0, -1, false), "\n")
  lib.check(
    "result: you and the shortest side by side",
    info:find("you       3w", 1, true) and info:find("shortest  3w", 1, true) ~= nil,
    info
  )
  engine.close()

  -- the windows keep their size: an O that adds a line shows both lines
  local tO, exO = session.find("insert.O")
  vim.o.lines = 50
  ui = engine.run({ items = { { topic = tO, ex = exO }, { topic = t1, ex = ex1 } } })
  vim.wait(20)
  local h0 = { vim.api.nvim_win_get_height(ui.info_win), vim.api.nvim_win_get_height(ui.win) }
  vim.api.nvim_feedkeys(vim.keycode("Oheader<Esc>"), "tx", false)
  vim.wait(500, function()
    return ui.done
  end, 10)
  local h1 = { vim.api.nvim_win_get_height(ui.info_win), vim.api.nvim_win_get_height(ui.win) }
  vim.api.nvim_feedkeys(vim.keycode("<CR>"), "tx", false)
  vim.wait(50)
  local h2 = { vim.api.nvim_win_get_height(ui.info_win), vim.api.nvim_win_get_height(ui.win) }
  lib.check(
    "fixed sizes; the practice window fits every exercise",
    vim.deep_equal(h0, h1) and vim.deep_equal(h1, h2) and h0[2] >= engine.practice_height(),
    vim.inspect({ h0, h1, h2, engine.practice_height() })
  )
  vim.wait(20)
  engine.close()

  -- too many keys: stopped, counted as missed, the shortest way played
  engine.demo_ms = 10
  ui = engine.run({ items = { { topic = t1, ex = ex1 } } })
  vim.wait(20)
  vim.api.nvim_feedkeys(string.rep("l", engine.limit(2)), "tx", false)
  vim.wait(400, function()
    return ui.done and ui.demo_steps and ui.demo_i == #ui.demo_steps
  end, 5)
  info = table.concat(vim.api.nvim_buf_get_lines(ui.info_buf, 0, -1, false), "\n")
  lib.check(
    "past the limit: stopped, missed, the shortest way played to the target",
    ui.done
      and ui.session.results[1].grade == "missed"
      and vim.deep_equal(vim.api.nvim_win_get_cursor(ui.win), { 1, 16 })
      and info:find("watch      3w", 1, true)
      and info:find("shortest way", 1, true) ~= nil,
    info
  )
  vim.wait(300, function()
    return ui.retry and not ui.done
  end, 10)
  lib.check("… then a second try, not recorded", ui.retry and not ui.done and #ui.session.results == 1)
  local edit_t, edit_ex = session.find("objects.ciw")
  engine.close()
  ui = engine.run({ items = { { topic = edit_t, ex = edit_ex } } })
  vim.wait(20)
  vim.api.nvim_feedkeys(vim.keycode("<F3>"), "tx", false)
  vim.wait(400, function()
    return not ui.demo
  end, 10)
  lib.check(
    "skipped edit: played on the text from the start",
    vim.api.nvim_buf_get_lines(ui.buf, 0, -1, false)[1] == "the slow brown" and vim.api.nvim_get_mode().mode == "n",
    vim.inspect(vim.api.nvim_buf_get_lines(ui.buf, 0, -1, false))
  )
  engine.close()
  engine.demo_ms = 600

  -- a move exercise can't be typed into
  ui = engine.run({ items = { { topic = t1, ex = ex1 } } })
  vim.wait(20)
  vim.api.nvim_feedkeys("ixyz", "tx", false)
  vim.wait(100)
  info = table.concat(vim.api.nvim_buf_get_lines(ui.info_buf, 0, -1, false), "\n")
  lib.check(
    "move: no typing, and the card says why",
    vim.api.nvim_buf_get_lines(ui.buf, 0, -1, false)[1] == "the quick brown fox jumps"
      and vim.api.nvim_get_mode().mode == "n"
      and info:find("no typing or changes here", 1, true) ~= nil,
    vim.inspect({ info, vim.api.nvim_buf_get_lines(ui.buf, 0, -1, false), vim.api.nvim_get_mode().mode })
  )
  engine.close()

  -- skip (F3) and hint (F1)
  ui = engine.run({ items = { { topic = t1, ex = ex1 } } })
  vim.wait(20)
  vim.api.nvim_feedkeys(vim.keycode("<F1>"), "tx", false)
  vim.wait(20)
  info = table.concat(vim.api.nvim_buf_get_lines(ui.info_buf, 0, -1, false), "\n")
  lib.check("F1 shows the hint: the next step", info:find("next  3w", 1, true) ~= nil, info)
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
    ui.hint_level == 1
      and ui.keys == 1
      and vim.inspect(vim.api.nvim_win_get_config(ui.win).footer):find("Space h hint", 1, true) ~= nil,
    vim.inspect({ keys = ui.keys, hint = ui.hint_level, info = info })
  )
  vim.api.nvim_feedkeys(" r", "tx", false)
  vim.wait(20)
  lib.check(
    "Space r: again from the start",
    ui.keys == 0 and ui.hint_level == 0 and vim.api.nvim_win_get_cursor(ui.win)[2] == 0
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
  local tgt
  for _, m in ipairs(marks) do
    if m[4].hl_group == "KeyDojoTarget" then
      tgt = m[4]
    end
  end
  local thl = vim.api.nvim_get_hl(0, { name = "KeyDojoTarget" })
  lib.check(
    "target: in place, its own colour (not a link), the line number marked, no line added",
    tgt
      and tgt.hl_group == "KeyDojoTarget"
      and thl.bg ~= nil
      and not thl.link
      and tgt.number_hl_group == "KeyDojoTargetNr"
      and tgt.virt_lines == nil,
    vim.inspect({ tgt, thl })
  )
  -- … and it breathes: its colour changes over time, still once done
  local seen_bg = {}
  for _ = 1, 8 do
    vim.wait(110)
    seen_bg[vim.api.nvim_get_hl(0, { name = "KeyDojoTarget" }).bg or 0] = true
  end
  local n_bg = vim.tbl_count(seen_bg)
  vim.api.nvim_feedkeys("3w", "tx", false)
  vim.wait(300, function()
    return ui.done
  end, 10)
  local solid = vim.api.nvim_get_hl(0, { name = "KeyDojoTarget" }).bg == engine.colors.orange
  lib.check("the target breathes, then is still", n_bg >= 4 and solid, { n_bg, solid })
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

  -- drill: what you know least; code drill only code topics
  local drill = session.drill("code")
  local all_code = #drill == 10
  for _, it in ipairs(drill) do
    all_code = all_code and (it.topic.id:match("^code_") ~= nil or it.topic.id == "fresh")
  end
  lib.check("code drill: 10 from the code topics", all_code, #drill)
  drill = session.drill()
  lib.check("drill: from the topics reached", #drill > 0 and not drill[1].topic.id:match("^code_"), #drill)
  lib.check(":KeyDojoDrill", vim.fn.exists(":KeyDojoDrill") == 2)

  -- the solver: the natural short ways, and they get there
  local solver, gen = require("keydojo.solver"), require("keydojo.gen")
  local java = gen.snippets[5].lines
  local ok_solver, notes = true, {}
  for _, c in ipairs({
    { { 1, 0 }, { 11, 11 } },
    { { 4, 2 }, { 6, 6 } },
    { { 13, 0 }, { 2, 2 } },
    { { 1, 0 }, { 1, 17 } },
  }) do
    local keys = solver.solve(java, c[1], { c[2] })
    local _, pos = gen.play(java, c[1], keys or "")
    ok_solver = ok_solver and keys ~= nil and pos[1] == c[2][1] and pos[2] == c[2][2] and engine.keycount(keys) <= 5
    notes[#notes + 1] = (keys or "nil") .. " " .. solver.explain(keys or "")
  end
  lib.check("solver: short ways that reach the target", ok_solver, vim.inspect(notes))
  lib.check("solver: explains a way", solver.explain("4jf(") == "4j: 4 lines down · f(: onto the next '('")

  -- made exercises: 40 moves and 30 edits on the snippets, each one played
  math.randomseed(7)
  local bad_gen, n_move, n_edit = {}, 0, 0
  local corpus = gen.corpus()
  for i = 1, 70 do
    local src = corpus[(i % #corpus) + 1]
    local ex = i <= 40 and gen.move(src) or gen.edit(src)
    if ex then
      local p = ex.parsed
      local out, pos = gen.play(p.lines, p.start, ex.solution)
      local good = ex.kind == "move" and (pos[1] == p.target[1] and pos[2] == p.target[2])
        or ex.kind == "edit" and vim.deep_equal(out, p.expected)
      if ex.kind == "move" then
        n_move = n_move + 1
      else
        n_edit = n_edit + 1
      end
      if not good or engine.par(ex) > 12 or not ex.why or not ex.goal then
        bad_gen[#bad_gen + 1] = ex.goal .. " " .. ex.solution
      end
    end
  end
  lib.check(
    ("made exercises: %d moves, %d edits, all reach their goal"):format(n_move, n_edit),
    #bad_gen == 0 and n_move >= 30 and n_edit >= 20,
    vim.inspect(bad_gen)
  )
  -- … and in the practice window: the shortest way is perfect, nothing kept
  local fresh = gen.fresh(4)
  ui = engine.run({ items = fresh })
  vim.wait(20)
  local fresh_ok = ui.ex and ui.ex.id:match("^gen:") and ui.card == nil
  vim.api.nvim_feedkeys(vim.keycode(ui.ex.solution), "tx", false)
  vim.wait(500, function()
    return ui.done
  end, 10)
  lib.check(
    "a fresh one: no lesson card, perfect with its way, not kept in a box",
    fresh_ok and ui.session.results[1].grade == "perfect" and store.get(ui.ex.id) == nil,
    vim.inspect({ ui.ex.goal, ui.ex.solution, ui.session.results })
  )
  engine.close()

  -- practice on your own file
  local src_buf = vim.api.nvim_create_buf(true, false)
  vim.api.nvim_buf_set_lines(src_buf, 0, -1, false, gen.snippets[1].lines)
  vim.api.nvim_set_current_buf(src_buf)
  vim.bo[src_buf].filetype = "lua"
  vim.api.nvim_win_set_cursor(0, { 5, 0 })
  local here, here_src = gen.here(src_buf, 0, 6)
  local here_ok = #here == 6 and here_src.lang == "lua" and #here_src.lines >= 10
  for _, it in ipairs(here) do
    local ex = it.make()
    here_ok = here_ok and ex ~= nil and ex.lang == "lua"
  end
  lib.check("here: exercises from the lines around the cursor", here_ok, vim.inspect(here_src))
  local okh = pcall(vim.cmd, "KeyDojoHere")
  lib.check(":KeyDojoHere opens on this file", okh and engine.state() and engine.state().ex.lang == "lua")
  engine.close()
  vim.api.nvim_buf_delete(src_buf, { force = true })

  -- the key coach's habits bring exercises back today
  vim.fn.delete(vim.g.keydojo_file)
  store.reset_cache()
  for _, ex in ipairs(lessons[1].exercises) do
    store.record(ex.id, "perfect", 1, 1)
  end
  local flagged = session.flag("counts")
  lib.check(
    "flag counts: 3 of them due today, once a day",
    flagged == 3 and #session.due() == 3 and session.flag("counts") == 0,
    { flagged, #session.due() }
  )

  -- fluency: a perfect one's time is kept
  local e2 = store.record("x.t", "perfect", 2, 2, 900)
  lib.check("time kept; fast and perfect = fluent", e2.best_ms == 900 and e2.fluent == true)
  daily = session.daily()
  lib.check(
    "a day ends with 2 fresh ones",
    #daily == 10 and daily[9].make and daily[10].make and daily[10].topic.id == "fresh",
    #daily
  )

  -- a path, hop by hop: 3w is three hops; 2j two
  local hops = engine.path({ "one two three four", "x", "y" }, { 1, 0 }, "3w2j")
  lib.check("path: a count's hops one by one", #hops == 5 and hops[3][2] == 14 and hops[5][1] == 3, vim.inspect(hops))

  -- ← → after an exercise: the shortest way step by step
  local tsx, exsx = session.find("repeat.find")
  store.load().intro[tsx.id] = true
  ui = engine.run({ items = { { topic = tsx, ex = exsx } } })
  vim.wait(20)
  vim.api.nvim_feedkeys(vim.keycode(exsx.solution), "tx", false)
  vim.wait(500, function()
    return ui.done
  end, 10)
  vim.api.nvim_feedkeys(vim.keycode("<Right><Right>"), "tx", false)
  vim.wait(30)
  info = table.concat(vim.api.nvim_buf_get_lines(ui.info_buf, 0, -1, false), "\n")
  local at2 = vim.api.nvim_buf_get_lines(ui.buf, 0, -1, false)[1]
  vim.api.nvim_feedkeys(vim.keycode("<Left>"), "tx", false)
  vim.wait(30)
  local at1 = vim.api.nvim_buf_get_lines(ui.buf, 0, -1, false)[1]
  lib.check(
    "arrows: step 2 of 4 explained (r; replaces), back a step",
    info:find("step 2 of 4", 1, true)
      and info:find("replace the character with ';'", 1, true)
      and at2 == "a;b,c"
      and at1 == "a,b,c",
    { info, at2, at1 }
  )
  engine.close()

  -- the clock: when it runs out the way is shown, then a second try
  engine.timer = true
  local tc2, exc2 = session.find("words.back")
  store.load().intro[tc2.id] = true
  local limit_was = engine.time_limit
  engine.time_limit = function()
    return 0.3
  end
  ui = engine.run({ items = { { topic = tc2, ex = exc2 } } })
  vim.wait(60)
  info = table.concat(vim.api.nvim_buf_get_lines(ui.info_buf, 0, -1, false), "\n")
  local bar = info:find("time  ", 1, true) ~= nil
  vim.wait(1000, function()
    return ui.done
  end, 10)
  lib.check(
    "clock: a bar, then time's up = missed, the way played",
    bar and ui.reason == "time" and ui.session.results[1].grade == "missed",
    info
  )
  engine.close()
  engine.time_limit, engine.timer = limit_was, false
  lib.check("time limits: 5 s, more for long ways", engine.time_limit(2) == 5 and engine.time_limit(15) == 14)

  -- new to you: watch it first, then your turn
  engine.watch_first, engine.demo_ms = true, 10
  vim.fn.delete(vim.g.keydojo_file)
  store.reset_cache()
  local tw1, exw1 = session.find("find.t")
  store.load().intro[tw1.id] = true
  ui = engine.run({ items = { { topic = tw1, ex = exw1 } } })
  vim.wait(20)
  local watching = ui.card == "watch"
  info = table.concat(vim.api.nvim_buf_get_lines(ui.info_buf, 0, -1, false), "\n")
  vim.wait(500, function()
    return ui.card == nil and not ui.done
  end, 10)
  lib.check(
    "watch first: the way played with what it does, then your turn",
    watching and info:find("Watch first", 1, true) and ui.card == nil and ui.counting,
    info
  )
  vim.api.nvim_feedkeys("t,", "tx", false)
  vim.wait(300, function()
    return ui.done
  end, 10)
  lib.check("… and your turn counts", ui.session.results[1] and ui.session.results[1].grade == "perfect")
  engine.close()
  engine.watch_first, engine.demo_ms = false, 1000

  -- your keys in words
  local explain = require("keydojo.explain")
  local function said(keys)
    return table.concat(
      vim.tbl_map(function(st)
        return st[1] .. "=" .. st[2]
      end, explain.steps(keys)),
      " | "
    )
  end
  lib.check(
    "explain: operators, objects, typing, repeats, visual, macros",
    said("ciwslow<Esc>") == "ciw=change inside word | slow=typed 'slow' | <Esc>=back to normal mode"
      and said("jjjj") == "jjjj=down, 4 times"
      and said("viwU") == "v=select characters | iw=select inside word | U=uppercase the selection"
      and said("3@a"):find("play macro a", 1, true)
      and said("dt,") == "dt,=delete up to the next ','",
    said("ciwslow<Esc>") .. "\n" .. said("viwU")
  )

  -- an operator's parts, and what a prefix key is
  local gs = explain.steps("gUiw")[1]
  local gnotes = explain.notes("gUiw")
  lib.check(
    "gUiw: gU uppercase + iw inside word; g explained",
    explain.say(gs) == "gU uppercase + iw inside word"
      and gnotes[1]
      and gnotes[1][1] == "g"
      and gnotes[1][2]:find("second set of keys", 1, true) ~= nil,
    vim.inspect({ gs, gnotes })
  )

  -- after an exercise: yours explained, replayed (Space p), the editor dimmed
  vim.g.mapleader = " "
  local tw, exw = session.find("objects.ciw")
  store.load().intro[tw.id] = true
  engine.demo_ms = 10
  ui = engine.run({ items = { { topic = tw, ex = exw } } })
  vim.wait(20)
  local bd = ui.backdrop and vim.api.nvim_win_is_valid(ui.backdrop) and vim.wo[ui.backdrop].winblend
  vim.api.nvim_feedkeys(vim.keycode("bcwslow<Esc>"), "tx", false)
  vim.wait(500, function()
    return ui.done
  end, 10)
  info = table.concat(vim.api.nvim_buf_get_lines(ui.info_buf, 0, -1, false), "\n")
  local explained = info:find("b back a word", 1, true) and info:find("c change + w to the next word", 1, true)
  vim.api.nvim_feedkeys("p", "tx", false)
  vim.wait(400, function()
    return not ui.demo
  end, 10)
  info = table.concat(vim.api.nvim_buf_get_lines(ui.info_buf, 0, -1, false), "\n")
  lib.check(
    "result: your keys in words; p replays them; the editor dimmed",
    explained
      and info:find("that's how you did it", 1, true)
      and vim.api.nvim_buf_get_lines(ui.buf, 0, -1, false)[1] == "the slow brown"
      and bd == 100 - engine.dim,
    info
  )
  engine.close()

  -- the end of a session: this lesson again, the next one
  ui = engine.run({ items = { { topic = tw, ex = exw } }, kind = "topic" })
  vim.wait(20)
  vim.api.nvim_feedkeys(vim.keycode("ciwslow<Esc>"), "tx", false)
  vim.wait(500, function()
    return ui.done
  end, 10)
  vim.api.nvim_feedkeys(vim.keycode("<CR>"), "tx", false)
  vim.wait(50)
  info = table.concat(vim.api.nvim_buf_get_lines(ui.info_buf, 0, -1, false), "\n")
  local menu = ui.card == "end"
    and info:find("next lesson: Search", 1, true)
    and info:find("this lesson again", 1, true)
  vim.api.nvim_feedkeys("r", "tx", false)
  vim.wait(50)
  local again_ok = engine.state() and engine.state().ex == exw and engine.state().card == nil
  vim.api.nvim_feedkeys(vim.keycode("ciwslow<Esc>"), "tx", false)
  vim.wait(500, function()
    return engine.state().done
  end, 10)
  vim.api.nvim_feedkeys(vim.keycode("<CR>"), "tx", false)
  vim.wait(50)
  vim.api.nvim_feedkeys("n", "tx", false)
  vim.wait(50)
  local st = engine.state()
  lib.check(
    "end: a menu; r the lesson again; n the next lesson (plain keys)",
    menu and again_ok and st and st.session.items[1].topic.id == "search",
    info
  )
  engine.close()
  engine.demo_ms = 600
  vim.g.mapleader = nil

  -- key families: what a way uses, what yours left out, the weakest
  local kf = require("keydojo.keys")
  local fam = kf.of("4j")
  local miss = kf.missed("4j", "jjjj")
  lib.check(
    "families: 4j is a count; jjjj missed it; ciw is an operator + object",
    fam.counts and miss.counts == "4j" and kf.of("ciwx<Esc>").objects and kf.of("ciwx<Esc>").operators,
    vim.inspect({ fam, miss })
  )
  vim.fn.delete(vim.g.keydojo_file)
  store.reset_cache()
  for _ = 1, 3 do
    kf.note("4j", "jjjj", true)
    kf.note("f(", "f(", false)
  end
  local weak = kf.weakest(2)
  lib.check(
    "weakest keys: counts missed 3 of 3",
    weak[1] and weak[1][1] == "counts" and weak[1][2] == 1,
    vim.inspect(weak)
  )
  local kd_items = session.drill_keys()
  local all_counts = #kd_items > 0
  for _, it in ipairs(kd_items) do
    all_counts = all_counts and kf.of(it.ex.solution).counts == true
  end
  lib.check(":KeyDojoDrill keys: exercises that use counts", all_counts, #kd_items)

  -- the day brings 2 exercises for the keys you miss (ones you have seen)
  for _, ex in ipairs(lessons[1].exercises) do
    store.record(ex.id, "perfect", 1, 1)
  end
  local dw = session.daily()
  local weak_n = 0
  for _, it in ipairs(dw) do
    weak_n = weak_n + (it.weak and 1 or 0)
  end
  lib.check("daily: 2 for the keys you miss", weak_n == 2, weak_n)

  -- the result says which keys you left out
  local tcd, excd = session.find("counts.down")
  store.load().intro[tcd.id] = true
  ui = engine.run({ items = { { topic = tcd, ex = excd } } })
  vim.wait(20)
  vim.api.nvim_feedkeys("jjjj", "tx", false)
  vim.wait(400, function()
    return ui.done
  end, 10)
  info = table.concat(vim.api.nvim_buf_get_lines(ui.info_buf, 0, -1, false), "\n")
  lib.check("result: 'missed  counts: 4j'", info:find("missed    counts: 4j", 1, true) ~= nil, info)
  engine.close()

  -- the clock follows your best time
  store.record("counts.down", "perfect", 2, 2, 1000)
  lib.check(
    "adaptive clock: best 1.0 s → 3 s; no best → 5 s",
    engine.time_limit(2, excd) == 3 and engine.time_limit(2, { id = "none" }) == 5,
    engine.time_limit(2, excd)
  )

  -- pause: Space p stops the clock
  engine.timer = true
  vim.g.mapleader = " "
  ui = engine.run({ items = { { topic = tcd, ex = excd } } })
  vim.wait(20)
  vim.api.nvim_feedkeys(" p", "tx", false)
  vim.wait(20)
  local paused_left = ui.paused
  vim.wait(300)
  info = table.concat(vim.api.nvim_buf_get_lines(ui.info_buf, 0, -1, false), "\n")
  vim.api.nvim_feedkeys(" p", "tx", false)
  vim.wait(20)
  lib.check(
    "pause: the clock stops, then goes on",
    paused_left and info:find("paused", 1, true) and not ui.paused and not ui.done,
    info
  )
  engine.close()
  engine.timer = false
  vim.g.mapleader = nil

  -- placement: the topics you do well count as learned
  vim.fn.delete(vim.g.keydojo_file)
  store.reset_cache()
  local place = session.placement()
  lib.check("placement: one exercise a topic", #place == #lessons and place[1].nocard)
  local placed = session.place({ { id = lessons[1].exercises[#lessons[1].exercises].id, grade = "perfect" } })
  lib.check(
    "placed: topic 1 learned, you go on with topic 2",
    placed == 1 and session.learned(lessons[1]) and session.current() == lessons[2]
  )
  ui = engine.run({ items = session.placement(), kind = "placement" })
  vim.wait(20)
  lib.check("placement: no watching first, no lesson card", ui.card == nil and ui.counting)
  engine.close()

  -- sprint: fresh ones back to back until the time is up, the best kept
  local kd2 = require("keydojo")
  kd2.sprint_seconds = 1
  engine.sprint_pause = 10
  kd2.sprint()
  ui = engine.state()
  local solved = 0
  for _ = 1, 3 do
    vim.wait(30)
    if engine.state() and engine.state().ex and not engine.state().done then
      vim.api.nvim_feedkeys(vim.keycode(engine.state().ex.solution), "tx", false)
      solved = solved + 1
    end
    vim.wait(100)
  end
  vim.wait(1500, function()
    return engine.state() and engine.state().card == "end"
  end, 20)
  info = table.concat(vim.api.nvim_buf_get_lines(engine.state().info_buf, 0, -1, false), "\n")
  lib.check(
    "sprint: one after another, then the score and the best",
    solved >= 2 and info:find("Sprint:", 1, true) and (store.load().sprint or {}).best >= 1,
    info
  )
  engine.close()
  kd2.sprint_seconds, engine.sprint_pause = 60, 350

  -- usage in real editing: families counted per day, runs of j too
  local usage = require("keydojo.usage")
  local ub = vim.api.nvim_create_buf(true, false)
  vim.api.nvim_set_current_buf(ub)
  vim.api.nvim_buf_set_lines(ub, 0, -1, false, { "one two three", "x", "y", "z", "w", "v" })
  usage.start()
  vim.api.nvim_feedkeys("jjjjk2wdiw", "tx", false)
  usage.flush()
  usage.stop()
  local wk = usage.window(1)
  lib.check(
    "usage: counts, objects and a j run from real typing",
    wk.counts == 1 and wk.objects == 1 and wk.runs == 1,
    vim.inspect(wk)
  )
  vim.api.nvim_buf_delete(ub, { force = true })

  -- your own key bindings: type the keys of a description
  vim.g.mapleader = " "
  vim.keymap.set("n", "<Leader>xq", "<Nop>", { desc = "Quiz me" })
  local maps = require("keydojo.maps")
  local found = false
  for _, b in ipairs(maps.bindings()) do
    found = found or (b.lhs == "<Space>xq" and b.desc == "Quiz me")
  end
  vim.api.nvim_feedkeys(" xq" .. vim.keycode("<CR>"), "t", false)
  local r1 = maps.quiz({ { lhs = "<Space>xq", desc = "Quiz me", id = "map:<Space>xq" } })
  vim.api.nvim_feedkeys(" xz" .. vim.keycode("<CR>"), "t", false)
  local r2 = maps.quiz({ { lhs = "<Space>xq", desc = "Quiz me", id = "map:<Space>xq" } })
  lib.check(
    "maps: your leader mappings; right keys right, wrong keys wrong",
    found and r1 == 1 and r2 == 0 and store.get("map:<Space>xq") ~= nil
  )
  vim.keymap.del("n", "<Leader>xq")
  vim.g.mapleader = nil

  -- the windows lab: every task done with its shortest way
  local lab = require("keydojo.lab")
  local lab_st = lab.start()
  local bad_lab = {}
  for i, t in ipairs(lab.tasks) do
    vim.api.nvim_feedkeys(vim.keycode(t.solution), "tx", false)
    vim.wait(600, function()
      return lab_st.done
    end, 20)
    if not lab_st.done or lab_st.grades[i] ~= "perfect" then
      bad_lab[#bad_lab + 1] = t.id .. " keys " .. lab_st.keys .. " typed " .. table.concat(lab_st.typed)
    end
    if i < #lab.tasks then
      vim.api.nvim_feedkeys(vim.keycode("<CR>"), "tx", false)
      vim.wait(30)
    end
  end
  local card_ok = vim.api.nvim_win_is_valid(lab_st.card)
  lab.close()
  lib.check("lab: its card stays through every task", card_ok)
  lib.check(
    ("lab: all %d tasks, each at par"):format(#lab.tasks),
    #bad_lab == 0 and #vim.api.nvim_list_tabpages() == 1,
    vim.inspect(bad_lab)
  )

  -- progress from two machines, merged
  local m = store.merge({
    exercises = {
      a = { box = 3, last = "2026-12-10", attempts = 4 },
      b = { box = 1, last = "2026-12-12", attempts = 1 },
    },
    days = { ["2026-12-12"] = { n = 5, perfect = 2, keys = 10, par = 8 } },
    intro = { counts = true },
    sprint = { best = 7 },
  }, {
    exercises = { a = { box = 4, last = "2026-12-11", attempts = 5 }, c = { box = 2, last = "2026-12-01" } },
    days = { ["2026-12-12"] = { n = 3, perfect = 3, keys = 6, par = 6 }, ["2026-12-11"] = { n = 1 } },
    intro = { words = true },
    sprint = { best = 9 },
  })
  lib.check(
    "merge: newest exercise wins, days by the larger count, intros and best sprint kept",
    m.exercises.a.box == 4
      and m.exercises.b.box == 1
      and m.exercises.c.box == 2
      and m.days["2026-12-12"].n == 5
      and m.days["2026-12-12"].perfect == 3
      and m.days["2026-12-11"].n == 1
      and m.intro.counts
      and m.intro.words
      and m.sprint.best == 9,
    vim.inspect(m)
  )
  -- save keeps what another Neovim wrote meanwhile
  vim.fn.delete(vim.g.keydojo_file)
  store.reset_cache()
  store.record("one.a", "perfect", 1, 1)
  local other = vim.json.decode(table.concat(vim.fn.readfile(vim.g.keydojo_file), "\n"))
  other.exercises["two.b"] = { box = 2, last = store.today(), attempts = 1 }
  vim.fn.writefile({ vim.json.encode(other) }, vim.g.keydojo_file)
  store.record("one.c", "good", 2, 1)
  local back = vim.json.decode(table.concat(vim.fn.readfile(vim.g.keydojo_file), "\n"))
  lib.check(
    "save merges with the file: nothing of the other Neovim lost",
    back.exercises["two.b"] and back.exercises["one.a"] and back.exercises["one.c"],
    vim.inspect(back.exercises)
  )

  -- plugin lessons: well formed; shown only when the plugin is there
  local plug = require("keydojo.lessons_plugins")
  local plug_ok = #plug > 0
  for _, t in ipairs(plug) do
    plug_ok = plug_ok and t.requires and #t.exercises >= 3
    for _, ex in ipairs(t.exercises) do
      plug_ok = plug_ok and ex.solution and engine.parse(ex).expected ~= nil
    end
  end
  lib.check(
    "plugin lessons: well formed, hidden without the plugin",
    plug_ok and #session.plugin_topics() == 0 and session.find("plug_surround.add") ~= nil
  )

  -- the daily reminder: once, only before practising today
  vim.fn.delete(vim.g.keydojo_file)
  store.reset_cache()
  local kd = require("keydojo")
  local first_text = kd.reminder()
  local notified = {}
  local notify = vim.notify
  vim.notify = function(msg)
    notified[#notified + 1] = msg
  end
  kd.remind()
  kd.remind()
  vim.notify = notify
  lib.check(
    "reminder: once a day, says what is next",
    first_text and first_text:find("Counts and lines", 1, true) and #notified == 1 and kd.reminder() == nil,
    vim.inspect({ first_text, notified })
  )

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

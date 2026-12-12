-- The shortest keys from one cursor position to a target, found by trying
-- Neovim's own motions in a hidden window (so every motion behaves exactly
-- as it does for you): a cheapest-first search over positions, the cost of
-- a motion being its keys (4j is 2, f( is 2). Used to make new exercises
-- from any text: a random target, and its par is what this finds.
local M = {}

-- Motions tried from every position, the plainer ones first (among equally
-- short ways the first found wins).
local function base_motions(nlines)
  local m = { "j", "k", "w", "b", "e", "$", "0", "^", "}", "{", "%", "W", "B", "E", "ge", "gg", "G", "h", "l" }
  for n = 2, math.min(9, nlines - 1) do
    m[#m + 1] = n .. "j"
    m[#m + 1] = n .. "k"
  end
  for n = 2, 5 do
    for _, k in ipairs({ "w", "b", "e", "W", "B", "E" }) do
      m[#m + 1] = n .. k
    end
  end
  for n = 2, 3 do
    m[#m + 1] = n .. "}"
    m[#m + 1] = n .. "{"
  end
  for n = 1, nlines do
    m[#m + 1] = n .. "G"
  end
  return m
end

-- f / F / t / T aimed at the targets: onto their characters, or to just
-- before / after them; with counts.
local function find_motions(lines, targets)
  local seen, m = {}, {}
  local function add(k)
    if not seen[k] then
      seen[k] = true
      m[#m + 1] = k
    end
  end
  for _, t in ipairs(targets) do
    local line = lines[t[1]] or ""
    local here = line:sub(t[2] + 1, t[2] + 1)
    local after = line:sub(t[2] + 2, t[2] + 2)
    local before = t[2] > 0 and line:sub(t[2], t[2]) or ""
    for n = 1, 4 do
      local c = n == 1 and "" or tostring(n)
      if here:match("%S") then
        add(c .. "f" .. here)
        add(c .. "F" .. here)
      end
      if after:match("%S") then
        add(c .. "t" .. after)
      end
      if before:match("%S") then
        add(c .. "T" .. before)
      end
    end
  end
  return m
end

-- The search weighs a motion by its keys plus a little for the ones people
-- rarely reach for (W B E, long word counts, % when no bracket is the aim),
-- so the way found is the one worth learning; the par is its real keys.
local function weight(k, bracket)
  local n, m = k:match("^(%d*)(.*)$")
  local w = #require("keydojo.engine").tokens(k)
  local cnt = tonumber(n) or 1
  if m:match("^[WBE]$") then
    w = w + 1 + (cnt > 1 and 1 or 0)
  elseif m:match("^[wbe]$") and cnt >= 3 then
    w = w + (cnt >= 4 and 2 or 1)
  elseif m == "%" and not bracket then
    w = w + 2
  elseif m == "ge" then
    w = w + 1
  elseif m:match("^[fFtT]") and cnt >= 3 then
    w = w + 1
  end
  return w
end

-- lines: the text; start { row, col }; targets: list of { row, col }; max:
-- the most weight to look at (default 9). Returns the keys, or nil when no
-- way is that short.
function M.solve(lines, start, targets, max)
  max = max or 9
  local goal = {}
  for _, t in ipairs(targets) do
    goal[t[1] .. ":" .. t[2]] = true
  end
  if goal[start[1] .. ":" .. start[2]] then
    return ""
  end
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  local win = vim.api.nvim_open_win(buf, false, {
    relative = "editor",
    row = 0,
    col = 0,
    width = 300,
    height = #lines + 2,
    hide = true,
    noautocmd = true,
  })
  vim.wo[win].wrap = false
  vim.wo[win].scrolloff = 0
  local motions = vim.list_extend(base_motions(#lines), find_motions(lines, targets))
  local bracket = false
  for _, t in ipairs(targets) do
    bracket = bracket or (lines[t[1]] or ""):sub(t[2] + 1, t[2] + 1):match("[%(%)%[%]{}]") ~= nil
  end
  local costs = {}
  for i, k in ipairs(motions) do
    costs[i] = weight(k, bracket)
  end
  local found, found_cost = nil, math.huge
  vim.api.nvim_win_call(win, function()
    -- buckets by cost; a node: the view (cursor and the column j/k keep)
    local buckets = { [0] = { { view = { lnum = start[1], col = start[2], curswant = start[2] }, keys = "" } } }
    local best = {}
    -- (a way reaching the target is kept when cheaper than the one so far;
    -- the search ends when no cheaper one can come)
    for c = 0, max do
      if c >= found_cost then
        break
      end
      local bucket = buckets[c] or {}
      local i = 1
      while bucket[i] do
        local node = bucket[i]
        i = i + 1
        for mi, k in ipairs(motions) do
          local nc = c + costs[mi]
          if nc <= max then
            vim.fn.winrestview(node.view)
            pcall(vim.cmd, "silent! keepjumps normal! " .. k)
            local v = vim.fn.winsaveview()
            local id = v.lnum .. ":" .. v.col
            if goal[id] then
              if nc < found_cost then
                found, found_cost = node.keys .. k, nc
              end
            end
            local key = id .. ":" .. v.curswant
            if (best[key] or math.huge) > nc then
              best[key] = nc
              buckets[nc] = buckets[nc] or {}
              table.insert(
                buckets[nc],
                { view = { lnum = v.lnum, col = v.col, curswant = v.curswant }, keys = node.keys .. k }
              )
            end
          end
        end
      end
    end
  end)
  vim.api.nvim_win_close(win, true)
  return found
end

-- The motions of a solution in words, for the "why" of a made exercise.
local words = {
  j = { "a line down", "lines down" },
  k = { "a line up", "lines up" },
  w = { "a word on", "words on" },
  b = { "a word back", "words back" },
  e = { "to the end of a word", "word ends on" },
  W = { "a WORD on", "WORDs on" },
  B = { "a WORD back", "WORDs back" },
  E = { "to the end of a WORD", "WORD ends on" },
}
function M.explain(keys)
  local parts = {}
  local i = 1
  while i <= #keys do
    local rest = keys:sub(i)
    local n, k = rest:match("^(%d*)([fFtT].)")
    local piece, say
    if k then
      piece = n .. k
      local c, ch = k:sub(1, 1), k:sub(2)
      local what = ({
        f = "onto the next",
        F = "back onto the",
        t = "to just before the next",
        T = "back to just after the",
      })[c]
      say = ("%s%s '%s'"):format(n ~= "" and ("the " .. n .. "th: ") or "", what, ch)
    else
      n, k = rest:match("^(%d*)(g[eg])")
      if not k then
        n, k = rest:match("^(%d*)(.)")
      end
      piece = n .. k
      if k == "G" then
        say = n ~= "" and ("line " .. n) or "the last line"
      elseif k == "gg" then
        say = "the first line"
      elseif words[k] then
        say = n ~= "" and (n .. " " .. words[k][2]) or words[k][1]
      else
        say = ({
          ["$"] = "the end of the line",
          ["0"] = "column 0",
          ["^"] = "the first character",
          ["}"] = "the next blank line",
          ["{"] = "the previous blank line",
          ["%"] = "the matching bracket",
          ge = "the end of the previous word",
          h = "one left",
          l = "one right",
        })[k] or k
        if n ~= "" and (k == "}" or k == "{") then
          say = n .. " blocks"
        end
      end
    end
    parts[#parts + 1] = ("%s: %s"):format(piece, say)
    i = i + #piece
  end
  return table.concat(parts, " · ")
end

return M

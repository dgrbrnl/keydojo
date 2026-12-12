-- Your keys in words: "ciwslow<Esc>" → ciw change the word · slow typed ·
-- <Esc> back to normal mode. A reading of normal / visual / insert mode
-- commands good enough to show how you did an exercise.
local M = {}

local motion = {
  h = "left",
  j = "down",
  k = "up",
  l = "right",
  w = "to the next word",
  b = "back a word",
  e = "to the end of a word",
  W = "to the next WORD",
  B = "back a WORD",
  E = "to the end of a WORD",
  ge = "to the end of the previous word",
  ["0"] = "to column 0",
  ["^"] = "to the first character",
  ["$"] = "to the end of the line",
  gg = "to the first line",
  G = "to the last line",
  ["}"] = "to the next blank line",
  ["{"] = "to the previous blank line",
  ["%"] = "to the matching bracket",
  n = "to the next match",
  N = "to the previous match",
  ["*"] = "search the word under the cursor",
  ["#"] = "search the word back",
  ["<C-O>"] = "back to the previous jump",
  ["<C-I>"] = "forward a jump",
  ["<Tab>"] = "forward a jump",
  gn = "the next match",
  ["[{"] = "back to the block's {",
  ["]}"] = "on to the block's }",
  ["[("] = "back to the (",
  ["])"] = "on to the )",
  ["]m"] = "to the next method",
  ["[m"] = "to this method's start",
  ["]M"] = "to the method's end",
  ["<CR>"] = "down to the next line",
  ["<Space>"] = "right",
  ["<BS>"] = "left",
  H = "to the top of the window",
  M = "to the middle of the window",
  L = "to the bottom of the window",
}

local object_what = {
  w = "word",
  W = "WORD",
  s = "sentence",
  p = "paragraph",
  ["("] = "( )",
  [")"] = "( )",
  b = "( )",
  ["{"] = "{ }",
  ["}"] = "{ }",
  B = "{ }",
  ["["] = "[ ]",
  ["]"] = "[ ]",
  ["<"] = "< >",
  [">"] = "< >",
  ['"'] = 'the "string"',
  ["'"] = "the 'string'",
  ["`"] = "the `string`",
  t = "the tag",
}

local operator = {
  d = "delete",
  c = "change",
  y = "copy",
  [">"] = "indent",
  ["<"] = "dedent",
  ["="] = "re-indent",
  gU = "uppercase",
  gu = "lowercase",
  ["g~"] = "flip the case of",
  gc = "comment",
  gq = "re-wrap",
}

local action = {
  x = "delete the character",
  X = "delete the character before",
  p = "paste after",
  P = "paste before",
  u = "undo",
  ["<C-R>"] = "redo",
  J = "join the next line",
  gJ = "join without a space",
  ["."] = "repeat the last change",
  ["~"] = "flip the case",
  D = "delete to the end of the line",
  Y = "copy to the end of the line",
  ["<C-A>"] = "add 1 to the number",
  ["<C-X>"] = "subtract 1 from the number",
  gv = "select the last selection again",
  v = "select characters",
  V = "select lines",
  ["<C-V>"] = "select a block",
  ["<Esc>"] = "back to normal mode",
  U = "uppercase",
}

local insert = {
  i = "insert before the cursor",
  a = "append after the cursor",
  I = "insert at the line's start",
  A = "append at the line's end",
  o = "new line below",
  O = "new line above",
  s = "change the character",
  S = "change the whole line",
  C = "change to the end of the line",
  gi = "insert where you last typed",
}

local function counted(n, s)
  return n ~= "" and (n .. "× " .. s) or s
end

-- What a prefix key does, for steps that start with one.
M.prefixes = {
  g = "g starts a second set of keys: gU uppercase · gu lowercase · g~ flip case · gg first line · "
    .. "ge end of the last word · gv last selection · gi last insert · gJ join · gc comment",
  ["["] = "[ looks back for what you are inside: [{ the {  · [( the (  · [m the method's start",
  ["]"] = "] looks forward: ]} the }  · ]) the )  · ]m the next method",
}

-- A step in words, its parts shown: "gU uppercase + iw inside word".
function M.say(st)
  if not st[3] then
    return st[2]
  end
  return table.concat(
    vim.tbl_map(function(p)
      return p[1] .. " " .. p[2]
    end, st[3]),
    " + "
  )
end

-- The notes for the prefixes in a key string's steps (once each).
function M.notes(keys)
  local seen, out = {}, {}
  for _, st in ipairs(M.steps(keys, { merge = false })) do
    for _, part in ipairs(st[3] or { { st[1] } }) do
      local p = part[1]:gsub("^%d+", ""):gsub('^"%w', ""):sub(1, 1)
      if M.prefixes[p] and #part[1]:gsub("^%d+", "") > 1 and not seen[p] then
        seen[p] = true
        out[#out + 1] = { p, M.prefixes[p] }
      end
    end
  end
  return out
end

-- keys: a key string ("ciwslow<Esc>"). Returns { { keys, meaning }, … }.
-- opts.merge = false: every step on its own (jjjj: four), for replays.
function M.steps(keys, opts)
  local t = vim.tbl_map(function(k) -- (<C-a> and <C-A> alike)
    return (k:gsub("^<C%-(%a)>$", function(c)
      return "<C-" .. c:upper() .. ">"
    end))
  end, require("keydojo.engine").tokens(keys))
  local i, out = 1, {}
  local visual, recording = false, false
  local function peek(k)
    return t[i + (k or 0)]
  end
  local function take()
    i = i + 1
    return t[i - 1]
  end
  local function add(k, m, parts)
    out[#out + 1] = { k, m, parts }
  end
  -- text typed in insert mode, until <Esc>
  local function typed_text(prefix, meaning, parts)
    local text = {}
    while peek() and peek() ~= "<Esc>" do
      text[#text + 1] = take()
    end
    add(prefix, meaning, parts)
    if #text > 0 then
      local s = table.concat(text):gsub("<Space>", " "):gsub("<lt>", "<")
      add(table.concat(text), ("typed '%s'"):format(s))
    end
    if peek() == "<Esc>" then
      take()
      add("<Esc>", "back to normal mode")
    end
  end
  -- a motion or a text object after an operator; returns keys, words
  local function target()
    local n = ""
    while peek() and peek():match("^%d$") and not (n == "" and peek() == "0") do
      n = n .. take()
    end
    local k = take()
    if not k then
      return n, nil
    end
    if (k == "i" or k == "a") and peek() and object_what[peek()] then
      local o = take()
      return n .. k .. o,
        (k == "i" and "inside " or "around ") .. object_what[o] .. (n ~= "" and (", " .. n .. " pairs out") or "")
    end
    if k:match("^[fFtT]$") and peek() then
      local c = take()
      local w = ({ f = "up to and including", F = "back to", t = "up to", T = "back to just after" })[k]
      return n .. k .. c, ("%s the next '%s'"):format(w, c)
    end
    if (k == "g" or k == "[" or k == "]") and peek() then
      k = k .. take()
    end
    if k == "/" or k == "?" then
      local p = {}
      while peek() and peek() ~= "<CR>" do
        p[#p + 1] = take()
      end
      take()
      return n .. k .. table.concat(p) .. "<CR>", ("to '%s'"):format(table.concat(p))
    end
    return n .. k, motion[k] and counted(n, motion[k]) or k
  end

  while i <= #t do
    local start = i
    local n = ""
    while peek() and peek():match("^%d$") and not (n == "" and peek() == "0") do
      n = n .. take()
    end
    local reg = ""
    if peek() == '"' and peek(1) then
      take()
      reg = '"' .. take()
    end
    local k = take()
    if not k then
      add(n, "a count")
      break
    end
    if (k == "g" or k == "z" or k == "[" or k == "]" or k == "Z") and peek() then
      k = k .. take()
    end
    local pre = n .. reg
    local regsay = reg ~= "" and (" (register " .. reg:sub(2) .. ")") or ""
    if
      visual
      and (
        operator[k]
        or k == "U"
        or k == "u"
        or k == "I"
        or k == "A"
        or k == "J"
        or k == "<C-A>"
        or k == "g<C-A>"
        or k == "r"
      )
    then
      visual = false
      if k == "I" or k == "A" then
        typed_text(pre .. k, k == "I" and "type before the selection, on every line" or "type after it, on every line")
      elseif k == "c" then
        typed_text(pre .. k, "change the selection" .. regsay)
      elseif k == "r" and peek() then
        local c = take()
        add(pre .. k .. c, ("replace the selection with '%s'"):format(c))
      else
        local w = ({ U = "uppercase", u = "lowercase", J = "join", ["<C-A>"] = "add 1 to", ["g<C-A>"] = "count up" })[k]
          or operator[k]
        add(pre .. k, w .. " the selection" .. regsay)
      end
    elseif visual and (k == "i" or k == "a") and peek() and object_what[peek()] then
      local o = take()
      add(k .. o, "select " .. (k == "i" and "inside " or "around ") .. object_what[o])
    elseif visual and k == "o" then
      add(k, "to the other end of the selection")
    elseif operator[k] then
      local second = peek()
      if second == k or (k:sub(1, 1) == "g" and second == k:sub(2)) or (k == "gc" and second == "c") then
        take()
        local whole = pre .. k .. second
        if k == "c" then
          typed_text(whole, "change the whole line" .. regsay)
        else
          add(whole, counted(n, operator[k] .. " the line") .. regsay)
        end
      else
        local tk, tw = target()
        -- (its parts: the operator, then what it acts on)
        local parts = { { pre .. k, operator[k] .. regsay }, { tk, tw or "" } }
        if k == "c" then
          typed_text(pre .. k .. tk, ("change %s"):format(tw or "") .. regsay, parts)
        else
          add(pre .. k .. tk, ("%s %s"):format(operator[k], tw or "") .. regsay, parts)
        end
      end
    elseif insert[k] then
      typed_text(pre .. k, insert[k])
    elseif k:match("^[fFtT]$") and peek() then
      local c = take()
      local w = ({
        f = "onto the next",
        F = "back onto the",
        t = "to just before the next",
        T = "back to just after the",
      })[k]
      add(pre .. k .. c, ("%s '%s'"):format(w, c))
    elseif k == ";" or k == "," then
      add(k, k == ";" and "repeat the find" or "repeat the find backwards")
    elseif k == "r" and peek() then
      local c = take()
      add(pre .. k .. c, ("replace the character with '%s'"):format(c))
    elseif k == "m" and peek() then
      local c = take()
      add(k .. c, ("set mark %s"):format(c))
    elseif (k == "`" or k == "'") and peek() then
      local c = take()
      local where = (c == "`" or c == "'") and "where you jumped from"
        or c == "." and "the last change"
        or ("mark " .. c)
      add(k .. c, (k == "`" and "go to " or "go to the line of ") .. where)
    elseif k == "q" then
      if recording then
        recording = false
        add("q", "stop recording")
      elseif peek() then
        recording = true
        add("q" .. take(), "record a macro")
      end
    elseif k == "@" and peek() then
      local c = take()
      add(pre .. "@" .. c, c == "@" and counted(n, "play the macro again") or counted(n, "play macro " .. c))
    elseif k == ":" or k == "/" or k == "?" then
      local p = {}
      while peek() and peek() ~= "<CR>" do
        p[#p + 1] = take()
      end
      take()
      local s = table.concat(p):gsub("<Space>", " ")
      add(k .. table.concat(p) .. "<CR>", k == ":" and ("run :" .. s) or ("search '%s'"):format(s))
    elseif k == "v" or k == "V" or k == "<C-V>" then
      visual = true
      add(pre .. k, action[k])
    elseif k == "<Esc>" and visual then
      visual = false
      add(k, "end the selection")
    elseif motion[k] then
      add(pre .. k, (visual and "select " or "") .. counted(n, motion[k]))
    elseif action[k] then
      add(pre .. k, counted(n, action[k]))
    elseif k == "g<C-A>" then
      add(pre .. k, "count up")
    else
      add(table.concat(vim.list_slice(t, start, i - 1)), "")
    end
  end
  if opts and opts.merge == false then
    return out
  end
  -- the same step again and again: once, with how many times (jjjj)
  local merged = {}
  for _, st in ipairs(out) do
    local last = merged[#merged]
    if last and last.key == st[1] and st[1] ~= "" then
      last.n = last.n + 1
      last[1] = last[1] .. st[1]
      last[2] = ("%s, %d times"):format(last.say, last.n)
    else
      merged[#merged + 1] = { st[1], st[2], st[3], key = st[1], say = st[2], n = 1 }
    end
  end
  return vim.tbl_map(function(m)
    return { m[1], m[2], m.n == 1 and m[3] or nil }
  end, merged)
end

return M

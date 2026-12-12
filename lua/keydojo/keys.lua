-- Keys by family (counts, f/t, text objects, the dot …): which ones a way
-- uses, which ones you left out when you took a longer way, how you are
-- doing with each, and how much you use each in your real editing.
local M = {}

M.families = {
  counts = { "counts", "4j 3w: a number before a move" },
  find = { "f / t", "f( t, ; — jump on the line" },
  words = { "word moves", "w b e W B E ge" },
  line = { "line ends", "0 ^ $ and A I" },
  objects = { "text objects", 'iw i( i" ap — after an operator' },
  operators = { "operators", "d c y > gU — with a motion" },
  dot = { "the dot", ". repeats the last change" },
  search = { "search", "/ ? * # n N" },
  jumps = { "jumps", "{ } % G gg [{ ]m" },
  visual = { "visual mode", "v V Ctrl-v gv" },
  registers = { "registers, macros", '"a q @' },
  ex = { "command line", ":s :g :norm :t" },
  insert = { "insert-mode keys", "Ctrl-w Ctrl-r Ctrl-t Ctrl-n" },
  marks = { "marks", "ma `a '. Ctrl-o" },
}

local function bare(k)
  return (k:gsub("^%d+", ""):gsub('^"%w', ""))
end

-- The families of one explained step ({ keys, meaning, parts }).
function M.of_step(st)
  local out = {}
  local k = st[1]
  if k:match("^%d") then
    out.counts = true
  end
  if k:match('^"%w') or k:match("^q%w") or k:match("^%d*@") or k == "q" then
    out.registers = true
  end
  local b = bare(k)
  local c = b:sub(1, 1)
  if st[2]:match("^typed '") then
    if k:match("<C%-[WRTNUD]>") then
      out.insert = true
    end
    return out
  end
  if st[3] then -- an operator and what it acts on
    out.operators = true
    local tgt = st[3][2] and bare(st[3][2][1]) or ""
    if tgt:match("^[ia].") then
      out.objects = true
    elseif tgt:match("^[fFtT]") then
      out.find = true
    elseif tgt:match("^[wbeWBE]") or tgt == "ge" then
      out.words = true
    elseif tgt:match("^[0%^%$]") then
      out.line = true
    elseif tgt:match("^[/%?]") then
      out.search = true
    end
    if st[3][2] and st[3][2][1]:match("^%d") then
      out.counts = true
    end
    return out
  end
  if c:match("[fFtT;,]") then
    out.find = true
  elseif b:match("^[wbeWBE]$") or b == "ge" then
    out.words = true
  elseif b:match("^[0%^%$AI]$") then
    out.line = true
  elseif b == "." then
    out.dot = true
  elseif c:match("[/%?%*#nN]") then
    out.search = true
  elseif b:match("^[{}%%G]$") or b == "gg" or c == "[" or c == "]" then
    out.jumps = true
  elseif b:match("^[vV]$") or b == "<C-V>" or b == "gv" then
    out.visual = true
  elseif c == ":" then
    out.ex = true
  elseif c == "`" or c == "'" or b == "<C-O>" or b == "<C-I>" or (c == "m" and #b == 2) then
    out.marks = true
  elseif b:match("^[iI]%w$") then -- (a text object in visual mode: iw)
    out.objects = true
  elseif b == "dd" or b == "cc" or b == "yy" or b == "D" or b == "C" or b == ">>" or b == "<<" then
    out.operators = true
  end
  return out
end

-- The families a key string uses.
function M.of(keys)
  local set = {}
  for _, st in ipairs(require("keydojo.explain").steps(keys, { merge = false })) do
    for f in pairs(M.of_step(st)) do
      set[f] = true
    end
  end
  return set
end

-- After a longer way: the families the shortest way uses that yours
-- didn't, each with the step of the shortest way that shows it.
function M.missed(solution, typed)
  local yours = M.of(typed)
  local out = {}
  for _, st in ipairs(require("keydojo.explain").steps(solution, { merge = false })) do
    for f in pairs(M.of_step(st)) do
      if not yours[f] and not out[f] then
        out[f] = st[1]
      end
    end
  end
  return out
end

-- Note an exercise: every family of its shortest way seen once; missed
-- once more for each one you left out (with more keys than the par).
function M.note(solution, typed, over_par)
  local store = require("keydojo.store")
  local d = store.load()
  d.keys = d.keys or vim.empty_dict()
  local missed = over_par and M.missed(solution, typed) or {}
  for f in pairs(M.of(solution)) do
    local k = d.keys[f] or { seen = 0, missed = 0 }
    k.seen = k.seen + 1
    if missed[f] then
      k.missed = k.missed + 1
    end
    d.keys[f] = k
  end
  return missed
end

-- The families you miss most (seen at least 3 times), worst first.
function M.weakest(n)
  local d = require("keydojo.store").load()
  local out = {}
  for f, k in pairs(d.keys or {}) do
    if k.seen >= 3 and k.missed > 0 then
      out[#out + 1] = { f, k.missed / k.seen, k }
    end
  end
  table.sort(out, function(a, b)
    return a[2] > b[2]
  end)
  return vim.list_slice(out, 1, n or 3)
end

return M

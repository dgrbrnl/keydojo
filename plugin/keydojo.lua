if vim.g.loaded_keydojo then
  return
end
vim.g.loaded_keydojo = true

vim.api.nvim_create_user_command("KeyDojo", function()
  require("keydojo").daily()
end, { desc = "Practise Neovim keys: today's session" })

vim.api.nvim_create_user_command("KeyDojoTopic", function(o)
  require("keydojo").topic(o.args)
end, {
  nargs = "?",
  desc = "Practise one topic",
  complete = function()
    return vim.tbl_map(function(t)
      return t.id
    end, require("keydojo.session").topics())
  end,
})

vim.api.nvim_create_user_command("KeyDojoReview", function()
  require("keydojo").review()
end, { desc = "Practise everything due for review" })

vim.api.nvim_create_user_command("KeyDojoDrill", function(o)
  require("keydojo").drill(o.args)
end, {
  nargs = "?",
  desc = "More practice: what you know least (code: the code topics)",
  complete = function()
    return { "code" }
  end,
})

vim.api.nvim_create_user_command("KeyDojoHere", function()
  require("keydojo").here()
end, { desc = "Practise on this file: marked spots and edits around the cursor" })

vim.api.nvim_create_user_command("KeyDojoStats", function()
  require("keydojo").stats()
end, { desc = "Your progress" })

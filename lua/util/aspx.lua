-- Go to definition from WebForms markup (.aspx/.ascx/.master) into the
-- code-behind. No LSP understands markup, so this searches the sibling files:
--   ID="btBuy"                -> Protected WithEvents btBuy ... (designer)
--   OnClick="btBuy_Click"     -> Sub btBuy_Click(...)          (code-behind)
-- If the designer file is missing or stale, falls back to `Handles btBuy.`
-- or any mention of the name in the code-behind.
local M = {}

local function first_existing(paths)
  for _, p in ipairs(paths) do
    if vim.uv.fs_stat(p) then
      return p
    end
  end
end

-- First line in `file` matching any of `patterns` (lower-cased line).
local function find(file, patterns)
  if not file then
    return
  end
  for lnum, line in ipairs(vim.fn.readfile(file)) do
    local l = line:lower()
    for _, pat in ipairs(patterns) do
      local col = l:find(pat)
      if col then
        return file, lnum, col
      end
    end
  end
end

function M.definition()
  local word = vim.fn.expand('<cword>')
  if word == '' then
    return
  end
  local w = vim.pesc(word:lower())
  local markup = vim.api.nvim_buf_get_name(0)
  local designer = first_existing({ markup .. '.designer.vb', markup .. '.designer.cs' })
  local code = first_existing({ markup .. '.vb', markup .. '.cs' })

  local file, lnum, col = find(designer, { 'withevents%s+' .. w .. '%f[^%w_]', '%s' .. w .. '%s*;' })
  if not file then
    file, lnum, col = find(code, {
      '%f[%w_]sub%s+' .. w .. '%f[^%w_]',
      '%f[%w_]function%s+' .. w .. '%f[^%w_]',
      '%f[%w_]property%s+' .. w .. '%f[^%w_]',
      'handles%s+' .. w .. '%.',
    })
  end
  if not file then
    file, lnum, col = find(code, { '%f[%w_]' .. w .. '%f[^%w_]' })
  end
  if not file then
    vim.notify('aspx: no definition of ' .. word .. ' in designer/code-behind', vim.log.levels.WARN)
    return
  end

  vim.cmd("normal! m'") -- so <C-o> comes back here
  vim.cmd.edit(vim.fn.fnameescape(file))
  local line = vim.fn.getline(lnum):lower()
  local name_col = line:find(word:lower(), col, true) or col
  vim.api.nvim_win_set_cursor(0, { lnum, name_col - 1 })
end

return M

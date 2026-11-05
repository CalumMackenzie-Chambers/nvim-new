-- Jump between a markup file and its code-behind, which sit side by side:
--   Foo.aspx   <-> Foo.aspx.vb  (Foo.aspx.designer.vb -> Foo.aspx.vb)
--   Foo.razor  <-> Foo.razor.cs
--   Foo.axaml  <-> Foo.axaml.cs
local M = {}

local markup = { 'aspx', 'ascx', 'master', 'asmx', 'ashx', 'razor', 'cshtml', 'axaml', 'xaml' }
local code = { '.vb', '.cs', '.designer.vb', '.designer.cs' }

local function exists(path)
  return vim.uv.fs_stat(path) ~= nil
end

function M.toggle()
  local file = vim.api.nvim_buf_get_name(0)
  local lower = file:lower()

  -- In a code-behind or designer file: go to the markup file.
  for _, suffix in ipairs(code) do
    local base = file:sub(1, #file - #suffix)
    local base_ext = (base:match('%.(%w+)$') or ''):lower()
    if lower:sub(-#suffix) == suffix and vim.list_contains(markup, base_ext) then
      -- A designer file goes to its code-behind, not to the markup.
      local target = suffix:find('designer') and (base .. (suffix:gsub('%.designer', ''))) or base
      if exists(target) then
        return vim.cmd.edit(vim.fn.fnameescape(target))
      end
    end
  end

  -- In a markup file: go to the code-behind.
  local ext = (file:match('%.(%w+)$') or ''):lower()
  if vim.list_contains(markup, ext) then
    for _, suffix in ipairs({ '.vb', '.cs' }) do
      if exists(file .. suffix) then
        return vim.cmd.edit(vim.fn.fnameescape(file .. suffix))
      end
    end
  end

  vim.notify('no markup/code-behind pair for ' .. vim.fn.fnamemodify(file, ':t'), vim.log.levels.WARN)
end

return M

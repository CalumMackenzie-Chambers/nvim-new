-- Global statusline (replaces the old lualine setup):
--   MODE  branch  project  diagnostics  file [+]     lsp  encoding  12:3 45%  14:05
local M = {}

local modes = {
  n = { 'NORMAL', 'StlNormal' },
  i = { 'INSERT', 'StlInsert' },
  v = { 'VISUAL', 'StlVisual' },
  V = { 'V-LINE', 'StlVisual' },
  ['\22'] = { 'V-BLOCK', 'StlVisual' },
  s = { 'SELECT', 'StlVisual' },
  S = { 'S-LINE', 'StlVisual' },
  R = { 'REPLACE', 'StlReplace' },
  c = { 'COMMAND', 'StlCommand' },
  t = { 'TERMINAL', 'StlTerminal' },
}

-- Git branch per repo root, refreshed asynchronously so it never blocks.
local branches = {}

local function root_of(buf)
  local name = vim.api.nvim_buf_get_name(buf)
  local is_file = name ~= '' and vim.bo[buf].buftype == ''
  return vim.fs.root(is_file and buf or vim.fn.getcwd(), '.git')
end

local function refresh_branch(buf)
  local root = root_of(buf)
  if not root then
    return
  end
  vim.system({ 'git', '-C', root, 'rev-parse', '--abbrev-ref', 'HEAD' }, { text = true }, function(res)
    local branch = res.code == 0 and vim.trim(res.stdout) or nil
    if branches[root] ~= branch then
      branches[root] = branch
      vim.schedule(function()
        vim.cmd.redrawstatus()
      end)
    end
  end)
end

local function hl(group, text)
  return ('%%#%s#%s'):format(group, text)
end

-- Path relative to the project root (or home), with forward slashes.
local function file(root)
  local buf = vim.api.nvim_get_current_buf()
  local name = vim.api.nvim_buf_get_name(buf)
  if vim.bo.filetype == 'NvimTree' then
    return hl('StlText', 'file tree')
  end
  if vim.bo.filetype == 'nvim-undotree' then
    return hl('StlText', 'undo tree')
  end
  if name == '' then
    return hl('StlText', '[No Name]')
  end
  name = vim.fs.normalize(name)
  local r = root and vim.fs.normalize(root) .. '/'
  if r and name:lower():sub(1, #r) == r:lower() then
    name = name:sub(#r + 1)
    if name == '' then
      name = './'
    end
  else
    name = vim.fs.normalize(vim.fn.fnamemodify(name, ':~'))
  end
  local ok, icons = pcall(require, 'nvim-web-devicons')
  local icon, icon_hl = '', 'StlDim'
  if ok then
    icon, icon_hl = icons.get_icon(name, nil, { default = true })
  end
  local flags = (vim.bo.modified and ' [+]' or '') .. (vim.bo.readonly and ' [RO]' or '')
  return hl(icon_hl or 'StlDim', icon .. ' ') .. hl('StlText', name .. flags)
end

local function lsp()
  local names = vim.tbl_map(function(c)
    return c.name
  end, vim.lsp.get_clients({ bufnr = 0 }))
  return #names > 0 and hl('StlLsp', '󰒋 ' .. table.concat(names, ', ')) or ''
end

local function encoding()
  local enc = vim.bo.fileencoding ~= '' and vim.bo.fileencoding or vim.o.encoding
  local parts = {}
  if vim.bo.bomb then
    table.insert(parts, 'BOM')
  end
  if enc ~= 'utf-8' then
    table.insert(parts, enc:upper())
  end
  if vim.bo.fileformat ~= 'unix' then
    table.insert(parts, vim.bo.fileformat:upper())
  end
  local warn = vim.bo.bomb or enc ~= 'utf-8'
  return #parts > 0 and hl(warn and 'StlWarn' or 'StlDim', table.concat(parts, ' ')) or ''
end

function M.render()
  local mode = modes[vim.api.nvim_get_mode().mode:sub(1, 1)] or { vim.api.nvim_get_mode().mode, 'StlNormal' }
  local root = root_of(0)
  local branch = root and branches[root]
  local diag = vim.diagnostic.status()

  local left = {
    hl(mode[2], ' ' .. mode[1]),
    branch and hl('StlText', ' ' .. branch) or nil,
    hl('StlDim', ' ' .. vim.fs.basename(root or vim.fn.getcwd())),
    diag ~= '' and diag or nil,
    file(root),
  }
  local right = {
    lsp(),
    encoding(),
    hl('StlText', '%l:%c %P'),
    hl('StlDim', os.date('%H:%M') .. ' '),
  }
  local function join(parts)
    return table.concat(
      vim.tbl_filter(function(p)
        return p and p ~= ''
      end, parts),
      '  '
    )
  end
  return join(left) .. '%#StlText#%=' .. join(right)
end

local function set_highlights()
  local ok, gruvbox = pcall(require, 'gruvbox')
  local c = ok and gruvbox.palette or {}
  local function set(name, fg, bold)
    vim.api.nvim_set_hl(0, name, { fg = fg, bold = bold, bg = 'NONE' })
  end
  set('StlText', c.light4)
  set('StlDim', c.gray)
  set('StlNormal', c.light4, true)
  set('StlInsert', c.bright_blue, true)
  set('StlVisual', c.bright_yellow, true)
  set('StlReplace', c.bright_red, true)
  set('StlCommand', c.bright_green, true)
  set('StlTerminal', c.bright_aqua, true)
  set('StlLsp', c.bright_aqua)
  set('StlWarn', c.bright_yellow)
  vim.api.nvim_set_hl(0, 'StatusLine', { fg = c.light4, bg = 'NONE' })
  vim.api.nvim_set_hl(0, 'StatusLineNC', { fg = c.gray, bg = 'NONE' })
end

function M.setup()
  set_highlights()
  vim.o.laststatus = 3
  vim.o.statusline = "%!v:lua.require'config.statusline'.render()"

  local group = vim.api.nvim_create_augroup('statusline', { clear = true })
  vim.api.nvim_create_autocmd('ColorScheme', { group = group, callback = set_highlights })
  vim.api.nvim_create_autocmd({ 'BufEnter', 'FocusGained', 'DirChanged', 'ShellCmdPost', 'TermLeave' }, {
    group = group,
    callback = function(args)
      refresh_branch(args.buf)
    end,
  })
  vim.api.nvim_create_autocmd({ 'ModeChanged', 'LspAttach', 'LspDetach', 'DiagnosticChanged' }, {
    group = group,
    callback = function()
      vim.cmd.redrawstatus()
    end,
  })
  -- Keep the clock current.
  vim.fn.timer_start(30000, function()
    vim.cmd.redrawstatus()
  end, { ['repeat'] = -1 })
end

return M

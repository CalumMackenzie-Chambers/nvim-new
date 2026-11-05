-- Tiny harpoon replacement: a short per-project list of files you jump
-- between. Stored in stdpath('data')/marks.json, keyed by project root.
--
--   M.add()     append current file
--   M.select(i) open file i
--   M.menu()    edit the list as text (reorder/delete lines), :w or q saves
local M = {}

local store_path = vim.fs.joinpath(vim.fn.stdpath('data'), 'marks.json')

-- `from` is a buffer or path to search up from (default: current buffer).
local function root(from)
  return vim.fs.normalize(vim.fs.root(from or 0, '.git') or vim.fn.getcwd())
end

local function changed()
  vim.api.nvim_exec_autocmds('User', { pattern = 'MarksChanged', modeline = false })
end

local function read_store()
  local f = io.open(store_path, 'r')
  if not f then
    return {}
  end
  local ok, data = pcall(vim.json.decode, f:read('*a'))
  f:close()
  return ok and type(data) == 'table' and data or {}
end

local function write_store(data)
  local f = io.open(store_path, 'w')
  if not f then
    vim.notify('marks: cannot write ' .. store_path, vim.log.levels.ERROR)
    return
  end
  f:write(vim.json.encode(data))
  f:close()
end

local function get_list()
  return read_store()[root()] or {}
end

local function set_list(list)
  local data = read_store()
  data[root()] = #list > 0 and list or nil
  write_store(data)
end

local function relative(path)
  local r = root()
  path = vim.fs.normalize(path)
  if path:lower():sub(1, #r + 1) == (r .. '/'):lower() then
    return path:sub(#r + 2)
  end
  return path
end

function M.add()
  local name = vim.api.nvim_buf_get_name(0)
  if name == '' or vim.bo.buftype ~= '' then
    vim.notify('marks: not a file buffer', vim.log.levels.WARN)
    return
  end
  local rel = relative(name)
  local list = get_list()
  for i, item in ipairs(list) do
    if item == rel then
      vim.notify(('marks: already #%d %s'):format(i, rel))
      return
    end
  end
  table.insert(list, rel)
  set_list(list)
  changed()
  vim.notify(('marks: #%d %s'):format(#list, rel))
end

-- Absolute paths of the marks for the project containing `dir`, in order.
function M.paths(dir)
  local r = root(dir)
  return vim.tbl_map(function(item)
    return item:match('^%a:') and item or vim.fs.joinpath(r, item)
  end, read_store()[r] or {})
end

function M.select(i)
  local path = M.paths()[i]
  if not path then
    vim.notify('marks: nothing at #' .. i, vim.log.levels.WARN)
    return
  end
  vim.cmd.edit(vim.fn.fnameescape(path))
end

function M.menu()
  local proj = root()
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_name(buf, 'marks://' .. proj)
  vim.bo[buf].buftype = 'acwrite'
  vim.bo[buf].bufhidden = 'wipe'
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, get_list())
  vim.bo[buf].modified = false

  local width = math.min(100, math.floor(vim.o.columns * 0.7))
  local height = math.max(4, math.min(15, vim.api.nvim_buf_line_count(buf)))
  local win = vim.api.nvim_open_win(buf, true, {
    relative = 'editor',
    width = width,
    height = height,
    row = math.floor((vim.o.lines - height) / 2),
    col = math.floor((vim.o.columns - width) / 2),
    border = 'rounded',
    title = ' marked files (q: save+close, <CR>: open) ',
    title_pos = 'center',
  })
  vim.wo[win].number = true

  local function save()
    local lines = vim.tbl_filter(function(l)
      return vim.trim(l) ~= ''
    end, vim.api.nvim_buf_get_lines(buf, 0, -1, false))
    local data = read_store()
    data[proj] = #lines > 0 and lines or nil
    write_store(data)
    vim.bo[buf].modified = false
    changed()
  end

  local function close()
    save()
    if vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_win_close(win, true)
    end
  end

  vim.api.nvim_create_autocmd('BufWriteCmd', { buffer = buf, callback = save })
  vim.api.nvim_create_autocmd('WinLeave', { buffer = buf, once = true, callback = close })
  vim.keymap.set('n', 'q', close, { buffer = buf, nowait = true })
  vim.keymap.set('n', '<Esc>', close, { buffer = buf, nowait = true })
  vim.keymap.set('n', '<CR>', function()
    local i = vim.api.nvim_win_get_cursor(win)[1]
    close()
    M.select(i)
  end, { buffer = buf })
end

return M

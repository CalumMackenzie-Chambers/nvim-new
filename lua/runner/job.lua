-- Runs one command at a time with vim.system, streaming into a reusable output buffer.
local M = {}

local HEIGHT = 15
local is_win = vim.fn.has('win32') == 1

local state = {
  id = 0, -- bumped per run so callbacks from a stopped job are ignored
  buf = nil, ---@type integer?
  proc = nil, ---@type vim.SystemObj?
  timer = nil, ---@type uv.uv_timer_t?
  name = nil, ---@type string?
  started = 0,
  duration = nil, ---@type number?
  code = nil, ---@type integer?
  stopped = false,
  pending = {}, ---@type string[]
  flush_scheduled = false,
  nlines = 0,
}

local function buf_valid()
  return state.buf and vim.api.nvim_buf_is_valid(state.buf)
end

local function ensure_buf()
  if buf_valid() then
    return state.buf
  end
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_name(buf, 'runner://output')
  vim.bo[buf].bufhidden = 'hide'
  vim.bo[buf].modifiable = false
  vim.bo[buf].filetype = 'runner'
  vim.api.nvim_buf_call(buf, function()
    vim.cmd([[
      syntax match DiagnosticError /\c\<error\>.*/
      syntax match DiagnosticWarn /\c\<warning\>.*/
      syntax match Comment /^\$ .*/
    ]])
  end)
  vim.keymap.set('n', 'q', '<cmd>close<cr>', { buf = buf, desc = 'Close run output' })
  vim.keymap.set('n', '<C-c>', M.stop, { buf = buf, desc = 'Stop running command' })
  state.buf = buf
  return buf
end

local function output_win()
  if buf_valid() then
    return vim.fn.win_findbuf(state.buf)[1]
  end
end

local function fmt_duration(sec)
  return sec < 60 and ('%.1fs'):format(sec) or ('%dm%02ds'):format(sec / 60, sec % 60)
end

function M.winbar()
  if not state.name then
    return ''
  end
  local name = state.name:gsub('%%', '%%%%')
  local status
  if state.code == nil then
    status = '%#DiagnosticInfo#running ' .. fmt_duration((vim.uv.hrtime() - state.started) / 1e9)
  else
    local hl = state.code == 0 and 'DiagnosticOk' or 'DiagnosticError'
    local what = state.stopped and 'stopped' or ('exit ' .. state.code)
    status = ('%%#%s#%s in %s'):format(hl, what, fmt_duration(state.duration))
  end
  return ' %#Title#' .. name .. '%*  ' .. status .. '%*'
end

--- Open the output split (without focusing it) if it isn't visible.
function M.open()
  if output_win() then
    return
  end
  local prev = vim.api.nvim_get_current_win()
  vim.cmd('botright ' .. HEIGHT .. 'split')
  local win = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_buf(win, ensure_buf())
  vim.wo[win].winfixheight = true
  vim.wo[win].number = false
  vim.wo[win].relativenumber = false
  vim.wo[win].winbar = "%{%v:lua.require'runner.job'.winbar()%}"
  vim.api.nvim_win_set_cursor(win, { vim.api.nvim_buf_line_count(state.buf), 0 })
  vim.api.nvim_set_current_win(prev)
end

function M.close()
  local win = output_win()
  if win and #vim.api.nvim_tabpage_list_wins(0) > 1 then
    vim.api.nvim_win_close(win, false)
  end
end

function M.toggle()
  if output_win() then
    M.close()
  else
    M.open()
  end
end

local function flush()
  state.flush_scheduled = false
  if #state.pending == 0 then
    return
  end
  local lines = state.pending
  state.pending = {}
  local buf = ensure_buf()
  local last = vim.api.nvim_buf_line_count(buf)
  -- Follow output in windows not in use or whose cursor is on the last line.
  local follow = {}
  for _, win in ipairs(vim.fn.win_findbuf(buf)) do
    if win ~= vim.api.nvim_get_current_win() or vim.api.nvim_win_get_cursor(win)[1] == last then
      table.insert(follow, win)
    end
  end
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, state.nlines == 0 and 0 or -1, -1, false, lines)
  vim.bo[buf].modifiable = false
  state.nlines = state.nlines + #lines
  for _, win in ipairs(follow) do
    vim.api.nvim_win_set_cursor(win, { state.nlines, 0 })
  end
end

local function push(lines)
  vim.list_extend(state.pending, lines)
  if not state.flush_scheduled then
    state.flush_scheduled = true
    vim.schedule(flush)
  end
end

-- Returns a vim.system stdout/stderr handler that splits chunks into whole lines.
local function line_reader(id)
  local partial = ''
  return function(_, data)
    if id ~= state.id then
      return
    end
    if data == nil then -- EOF
      if partial ~= '' then
        push({ partial })
      end
      return
    end
    local parts = vim.split(partial .. data:gsub('\r', ''), '\n', { plain = true })
    partial = table.remove(parts)
    if #parts > 0 then
      push(parts)
    end
  end
end

local function stop_timer()
  if state.timer then
    state.timer:stop()
    state.timer:close()
    state.timer = nil
  end
end

function M.running()
  return state.proc ~= nil
end

function M.stop()
  local proc = state.proc
  if not proc then
    return
  end
  state.stopped = true
  if is_win then
    -- Kill the whole tree (cmd.exe/pwsh wrappers, MSBuild children).
    vim.system({ 'taskkill', '/T', '/F', '/PID', tostring(proc.pid) })
  else
    proc:kill('sigterm')
  end
end

---@class runner.Spec
---@field name string
---@field argv string[]
---@field display string what to echo as the first output line
---@field cwd string
---@field env? table<string, string>
---@field on_exit fun(code: integer, lines: string[], stopped: boolean)

---@param spec runner.Spec
function M.start(spec)
  if state.proc then
    M.stop()
  end
  stop_timer()
  state.id = state.id + 1
  local id = state.id
  state.name, state.code, state.duration, state.stopped = spec.name, nil, nil, false
  state.pending, state.nlines, state.proc = {}, 0, nil

  local buf = ensure_buf()
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, {})
  vim.bo[buf].modifiable = false
  M.open()
  push({ '$ ' .. spec.display })

  state.started = vim.uv.hrtime()
  local ok, proc = pcall(vim.system, spec.argv, {
    cwd = spec.cwd,
    env = spec.env,
    stdout = line_reader(id),
    stderr = line_reader(id),
  }, function(out)
    vim.schedule(function()
      if id ~= state.id then
        return
      end
      flush()
      state.proc = nil
      state.code = out.code
      state.duration = (vim.uv.hrtime() - state.started) / 1e9
      stop_timer()
      vim.cmd.redrawstatus({ bang = true })
      spec.on_exit(out.code, vim.api.nvim_buf_get_lines(state.buf, 1, -1, false), state.stopped)
    end)
  end)
  if not ok then
    state.code, state.duration = -1, 0
    push({ tostring(proc) })
    return false
  end
  state.proc = proc

  -- Tick the elapsed time in the winbar while running.
  state.timer = vim.uv.new_timer()
  state.timer:start(
    1000,
    1000,
    vim.schedule_wrap(function()
      if output_win() then
        vim.cmd.redrawstatus({ bang = true })
      end
    end)
  )
  return true
end

function M.duration()
  return state.duration
end

return M

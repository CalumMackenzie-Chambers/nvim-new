-- Git in the editor, no plugin:
--   * A 1-cell bar between the line numbers and the text for lines added /
--     changed / deleted compared with the index (what `git diff` shows),
--     drawn by 'statuscolumn' so the sign column stays free for diagnostics.
--     Stage a hunk and its bar goes away, so staging marks changes reviewed.
--   * Blame for the cursor line as ghost text at the end of the line.
--     Lines you (or an LLM) changed and haven't committed say so.
--   * <leader>gl / :GitLineHistory  history of the cursor line or the
--     selected lines (git log -L) in a split; q closes it.
-- File status in the tree comes from nvim-tree's Git decorator.
local M = {}

local api = vim.api
local uv = vim.uv
local diff = vim.text and vim.text.diff or vim.diff
local bigfile = require('util.bigfile')

local ns_blame = api.nvim_create_namespace('git.blame')

local SIGNS = {
  add = { text = '▎', hl = 'GitSignAdd' },
  change = { text = '▎', hl = 'GitSignChange' },
  delete = { text = '▁', hl = 'GitSignDelete' }, -- lines removed below this one
  topdelete = { text = '▔', hl = 'GitSignDelete' }, -- lines removed above line 1
}

-- buf -> { root, rel, base = index text | '' (untracked) | nil,
--         marks = { [lnum] = statuscolumn text }, gen, timer }
local state = {}
local watched = {} -- repo root -> fs_event handle on its git dir

-- Run git in `cwd`; `cb(res)` runs on the main loop.
local function git(cwd, args, opts, cb)
  local cmd = vim.list_extend({ 'git', '-C', cwd, '--no-pager' }, args)
  local ok = pcall(vim.system, cmd, vim.tbl_extend('force', { text = true }, opts or {}), function(res)
    vim.schedule(function()
      cb(res)
    end)
  end)
  return ok
end

local function buf_text(buf)
  return table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), '\n') .. '\n'
end

local function hunks(base, buf)
  return diff(base, buf_text(buf), { result_type = 'indices' }) or {}
end

---------------------------------------------------------------- bars

local function render(buf)
  local s = state[buf]
  if not s or not api.nvim_buf_is_valid(buf) then
    return
  end
  local marks = {}
  if s.base then
    local last = api.nvim_buf_line_count(buf)
    local function place(lnum, sign)
      marks[math.min(math.max(lnum, 1), last)] = sign
    end
    for _, h in ipairs(hunks(s.base, buf)) do
      local _, count_a, start_b, count_b = unpack(h)
      if count_b == 0 then
        place(start_b, start_b == 0 and SIGNS.topdelete or SIGNS.delete)
      else
        local sign = count_a == 0 and SIGNS.add or SIGNS.change
        for l = start_b, start_b + count_b - 1 do
          place(l, sign)
        end
      end
    end
  end
  s.marks = marks
  api.nvim__redraw({ buf = buf, statuscolumn = true })
end

-- 'statuscolumn': fold column, sign column (diagnostics), line number, git bar.
function M.statuscolumn()
  local s = state[api.nvim_win_get_buf(vim.g.statusline_winid)]
  local sign = s and s.marks and vim.v.virtnum >= 0 and s.marks[vim.v.lnum]
  if sign and vim.v.virtnum > 0 and sign.text ~= '▎' then
    sign = nil -- wrapped line: continue bars, but not delete markers
  end
  return '%C%s%=%l' .. (sign and ('%#' .. sign.hl .. '#' .. sign.text) or ' ')
end

local function render_soon(buf)
  local s = state[buf]
  if not s then
    return
  end
  s.timer = s.timer or uv.new_timer()
  s.timer:stop()
  s.timer:start(75, 0, vim.schedule_wrap(function()
    render(buf)
  end))
end

-- Re-read the file's index version (or decide it's untracked/ignored).
local function refresh(buf)
  local s = state[buf]
  if not s then
    return
  end
  s.gen = (s.gen or 0) + 1
  local gen = s.gen
  local function current()
    return state[buf] == s and s.gen == gen
  end
  git(s.root, { 'show', ':' .. s.rel }, nil, function(res)
    if not current() then
      return
    end
    if res.code == 0 then
      s.base = not res.stdout:find('\0', 1, true) and (res.stdout:gsub('\r\n', '\n')) or nil
      return render(buf)
    end
    git(s.root, { 'ls-files', '--others', '--exclude-standard', '--', s.rel }, nil, function(r)
      if current() then
        s.base = (r.code == 0 and vim.trim(r.stdout) ~= '') and '' or nil
        render(buf)
      end
    end)
  end)
end

local function refresh_repo(root)
  for buf, s in pairs(state) do
    if s.root == root then
      refresh(buf)
    end
  end
end

-- Staging, committing or checking out elsewhere rewrites .git/index or HEAD.
local function watch(root, gitdir)
  if watched[root] ~= nil then
    return
  end
  local w = uv.new_fs_event()
  watched[root] = w or false
  if not w then
    return
  end
  local timer = uv.new_timer()
  w:start(gitdir, {}, function(err, fname)
    if err or (fname ~= 'index' and fname ~= 'HEAD') then
      return
    end
    timer:stop()
    timer:start(150, 0, vim.schedule_wrap(function()
      refresh_repo(root)
    end))
  end)
end

local function detach(buf)
  local s = state[buf]
  if not s then
    return
  end
  if s.timer then
    s.timer:stop()
    s.timer:close()
  end
  state[buf] = nil
  if api.nvim_buf_is_valid(buf) then
    api.nvim__redraw({ buf = buf, statuscolumn = true })
    api.nvim_buf_clear_namespace(buf, ns_blame, 0, -1)
  end
end

local function attach(buf)
  if not api.nvim_buf_is_valid(buf) or vim.bo[buf].buftype ~= '' or bigfile.is_big(buf) then
    return detach(buf)
  end
  local name = api.nvim_buf_get_name(buf)
  if name == '' then
    return detach(buf)
  end
  local file = vim.fs.normalize(uv.fs_realpath(name) or name)
  local dir = vim.fs.dirname(file)
  if not uv.fs_stat(dir) then
    return detach(buf)
  end
  git(dir, { 'rev-parse', '--show-toplevel', '--absolute-git-dir' }, nil, function(res)
    if not api.nvim_buf_is_valid(buf) then
      return
    end
    local out = vim.split(vim.trim(res.stdout or ''), '\n')
    local root = res.code == 0 and out[1] and vim.fs.normalize(vim.trim(out[1]))
    local rel = root and vim.fs.relpath(root, file)
    if not rel then
      return detach(buf)
    end
    local s = state[buf]
    if not (s and s.root == root and s.rel == rel) then
      detach(buf)
      state[buf] = { root = root, rel = rel }
    end
    watch(root, vim.trim(out[2] or ''))
    refresh(buf)
  end)
end

---------------------------------------------------------------- blame

local blame = { req = 0 } -- buf, lnum: the line the ghost text is for

local function clear_blame()
  if blame.buf and api.nvim_buf_is_valid(blame.buf) then
    api.nvim_buf_clear_namespace(blame.buf, ns_blame, 0, -1)
  end
  blame.buf, blame.lnum = nil, nil
  blame.req = blame.req + 1 -- drop any request still in flight
end

local function ago(t)
  local d = os.time() - t
  local units = { { 31536000, 'year' }, { 2592000, 'month' }, { 604800, 'week' }, { 86400, 'day' }, { 3600, 'hour' }, { 60, 'minute' } }
  for _, u in ipairs(units) do
    local n = math.floor(d / u[1])
    if n >= 1 then
      return ('%d %s%s ago'):format(n, u[2], n > 1 and 's' or '')
    end
  end
  return 'just now'
end

local function show_blame()
  local buf = api.nvim_get_current_buf()
  local s = state[buf]
  if not s or not s.base or api.nvim_get_mode().mode ~= 'n' then
    return
  end
  local lnum = api.nvim_win_get_cursor(0)[1]
  if blame.buf == buf and blame.lnum == lnum then
    return
  end
  clear_blame()
  blame.buf, blame.lnum = buf, lnum -- the line being blamed (shown or in flight)
  local req = blame.req
  local function show(text)
    if req ~= blame.req or not api.nvim_buf_is_valid(buf) then
      return
    end
    api.nvim_buf_set_extmark(buf, ns_blame, lnum - 1, 0, {
      virt_text = { { '    ' .. text, 'GitBlame' } },
      virt_text_pos = 'eol',
      hl_mode = 'combine',
    })
  end
  if s.base == '' then
    return show('Untracked file')
  end
  local args = { 'blame', '-w', '--porcelain', '-L', lnum .. ',+1', '--contents', '-', '--', s.rel }
  git(s.root, args, { stdin = buf_text(buf) }, function(res)
    if res.code ~= 0 then
      return
    end
    local out = res.stdout
    local sha = out:match('^(%x+)')
    if not sha then
      return
    end
    if sha:match('^0+$') then
      return show('Not committed yet')
    end
    local author = out:match('\nauthor ([^\n]*)') or '?'
    local time = tonumber(out:match('\nauthor%-time (%d+)')) or os.time()
    local summary = out:match('\nsummary ([^\n]*)') or ''
    if vim.fn.strchars(summary) > 60 then
      summary = vim.fn.strcharpart(summary, 0, 59) .. '…'
    end
    show(('%s, %s · %s'):format(author, ago(time), summary))
  end)
end

---------------------------------------------------------------- history

-- Map a buffer line to the same line in `base`, or nil if it's new.
local function to_base(hs, l)
  local offset = 0
  for _, h in ipairs(hs) do
    local start_a, count_a, start_b, count_b = unpack(h)
    if count_b > 0 and l >= start_b and l < start_b + count_b then
      return count_a > 0 and start_a + math.min(l - start_b, count_a - 1) or nil
    end
    local after = count_b == 0 and l > start_b or (count_b > 0 and l >= start_b + count_b)
    if not after then
      break
    end
    offset = offset + count_a - count_b
  end
  return l + offset
end

function M.line_history(l1, l2)
  local buf = api.nvim_get_current_buf()
  local s = state[buf]
  if not s then
    return vim.notify('Not a file in a git repository', vim.log.levels.WARN)
  end
  -- git log -L starts from HEAD, so map the buffer's lines onto HEAD's.
  local head = vim.system({ 'git', '-C', s.root, 'show', 'HEAD:' .. s.rel }, { text = true }):wait()
  if head.code ~= 0 then
    return vim.notify('This file has no committed history yet', vim.log.levels.WARN)
  end
  local hs = hunks((head.stdout:gsub('\r\n', '\n')), buf)
  local a, b
  for l = l1, l2 do
    a = a or to_base(hs, l)
  end
  for l = l2, l1, -1 do
    b = b or to_base(hs, l)
  end
  if not a or not b then
    return vim.notify('Not committed yet: no history for these lines', vim.log.levels.INFO)
  end
  local args = { 'log', '--no-color', '--date=format-local:%Y-%m-%d %H:%M', '-L', ('%d,%d:%s'):format(a, b, s.rel) }
  git(s.root, args, nil, function(res)
    if res.code ~= 0 or vim.trim(res.stdout) == '' then
      return vim.notify('git log -L: ' .. vim.trim(res.stderr or 'no history'), vim.log.levels.WARN)
    end
    vim.cmd('botright vnew')
    local out = api.nvim_get_current_buf()
    vim.bo[out].buftype = 'nofile'
    vim.bo[out].bufhidden = 'wipe'
    vim.bo[out].swapfile = false
    api.nvim_buf_set_lines(out, 0, -1, false, vim.split(res.stdout, '\n', { trimempty = true }))
    vim.bo[out].modifiable = false
    vim.bo[out].filetype = 'git'
    pcall(api.nvim_buf_set_name, out, ('history://%s:%d-%d'):format(s.rel, l1, l2))
    vim.keymap.set('n', 'q', '<cmd>close<cr>', { buffer = out, desc = 'Close history' })
  end)
end

---------------------------------------------------------------- setup

local function set_hl()
  local function first(...)
    for _, name in ipairs({ ... }) do
      if not vim.tbl_isempty(api.nvim_get_hl(0, { name = name })) then
        return name
      end
    end
  end
  -- Gruvbox green / orange / red, like the old gitsigns colours.
  api.nvim_set_hl(0, 'GitSignAdd', { link = first('GruvboxGreen', 'Added'), default = true })
  api.nvim_set_hl(0, 'GitSignChange', { link = first('GruvboxOrange', 'Changed'), default = true })
  api.nvim_set_hl(0, 'GitSignDelete', { link = first('GruvboxRed', 'Removed'), default = true })
  api.nvim_set_hl(0, 'GitBlame', { link = 'Comment', default = true })
end

function M.setup()
  if vim.fn.executable('git') == 0 then
    return
  end
  set_hl()
  vim.o.statuscolumn = "%!v:lua.require'util.git'.statuscolumn()"
  local group = api.nvim_create_augroup('util.git', { clear = true })
  local au = function(events, cb)
    api.nvim_create_autocmd(events, { group = group, callback = cb })
  end

  au('ColorScheme', set_hl)
  au({ 'BufReadPost', 'BufNewFile', 'BufFilePost' }, function(a)
    attach(a.buf)
  end)
  au('BufWritePost', function(a) -- a new file becomes "untracked" once written
    if state[a.buf] then
      refresh(a.buf)
    else
      attach(a.buf)
    end
  end)
  au({ 'BufDelete', 'BufWipeout' }, function(a)
    detach(a.buf)
  end)
  au({ 'TextChanged', 'TextChangedI' }, function(a)
    render_soon(a.buf)
    clear_blame()
  end)
  au('FocusGained', function()
    for buf in pairs(state) do
      refresh(buf)
    end
  end)

  au('CursorHold', show_blame)
  au({ 'BufLeave', 'InsertEnter' }, clear_blame)
  au('CursorMoved', function() -- keep it while moving along the same line
    if blame.buf ~= api.nvim_get_current_buf() or blame.lnum ~= api.nvim_win_get_cursor(0)[1] then
      clear_blame()
    end
  end)

  api.nvim_create_user_command('GitLineHistory', function(o)
    M.line_history(o.line1, o.line2)
  end, { range = true, desc = 'git log -L for the current line(s)' })
  vim.keymap.set('n', '<leader>gl', '<cmd>GitLineHistory<cr>', { desc = 'Line history' })
  vim.keymap.set('x', '<leader>gl', ':GitLineHistory<cr>', { desc = 'Lines history' })

  for _, buf in ipairs(api.nvim_list_bufs()) do
    if api.nvim_buf_is_loaded(buf) then
      attach(buf)
    end
  end
end

return M

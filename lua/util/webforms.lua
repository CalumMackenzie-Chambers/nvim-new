-- webforms-tools integration (~/projects/webforms-tools, `webforms` on PATH).
-- Saving Foo.aspx/.ascx/.master (or its code-behind) regenerates
-- Foo.aspx.designer.vb, as Visual Studio does. Problems are shown as
-- diagnostics on the markup buffer; an open designer buffer is reloaded.
local M = {}

local ns = vim.api.nvim_create_namespace('webforms')
local markup = { aspx = true, ascx = true, master = true }

-- Foo.aspx.vb -> Foo.aspx; Foo.aspx -> Foo.aspx; anything else -> nil.
local function markup_of(path)
  local base = path:gsub('%.vb$', '')
  local ext = base:match('%.(%w+)$')
  if ext and markup[ext:lower()] and not base:lower():find('%.designer$') then
    return base
  end
end

local function same(a, b)
  return vim.fs.normalize(a):lower() == vim.fs.normalize(b):lower()
end

-- `file(line,col): error|warning CODE: message` -> diagnostics per file.
local function parse(stderr)
  local by_file = {}
  for line in vim.gsplit(stderr or '', '\r?\n', { trimempty = true }) do
    local file, lnum, col, sev, msg = line:match('^(.-)%((%d+),(%d+)%): (%a+) (.*)$')
    if file then
      by_file[file] = by_file[file] or {}
      table.insert(by_file[file], {
        lnum = tonumber(lnum) - 1,
        col = tonumber(col) - 1,
        severity = sev == 'error' and vim.diagnostic.severity.ERROR or vim.diagnostic.severity.WARN,
        source = 'webforms',
        message = msg,
      })
    end
  end
  return by_file
end

-- Show diagnostics on the markup buffer (designer-file warnings, such as
-- WF0101 "add <Compile Include>", are moved onto line 1 of the markup).
local function report(file, res)
  local buf = vim.fn.bufnr(file)
  local diags = {}
  for f, list in pairs(parse(res.stderr)) do
    for _, d in ipairs(list) do
      if not same(f, file) then
        d.lnum, d.col, d.message = 0, 0, vim.fs.basename(f) .. ': ' .. d.message
      end
      table.insert(diags, d)
    end
  end
  if res.code >= 2 and #diags == 0 then
    local msg = vim.trim(res.stderr or '') ~= '' and vim.trim(res.stderr) or 'failed'
    diags = { { lnum = 0, col = 0, severity = vim.diagnostic.severity.ERROR, source = 'webforms', message = msg } }
  end
  if buf ~= -1 then
    vim.diagnostic.set(ns, buf, diags)
  end
  if res.code >= 2 then
    vim.notify('webforms designer failed: designer not updated (see diagnostics)', vim.log.levels.ERROR)
  end
  -- Pick up the regenerated designer if it is open.
  local designer = vim.fn.bufnr(file .. '.designer.vb')
  if designer ~= -1 then
    vim.cmd.checktime(designer)
  end
end

function M.designer(path)
  local file = markup_of(path)
  if not file or vim.fn.executable('webforms') == 0 then
    return
  end
  vim.system({ 'webforms', 'designer', file }, { text = true }, function(res)
    vim.schedule(function()
      report(file, res)
    end)
  end)
end

function M.setup()
  if vim.fn.executable('webforms') == 0 then
    return
  end
  vim.api.nvim_create_autocmd('BufWritePost', {
    group = vim.api.nvim_create_augroup('webforms', { clear = true }),
    pattern = { '*.aspx', '*.ascx', '*.master', '*.Master', '*.aspx.vb', '*.ascx.vb', '*.master.vb', '*.Master.vb' },
    callback = function(args)
      if vim.g.webforms_designer == false then
        return
      end
      local path = vim.api.nvim_buf_get_name(args.buf)
      -- Markup with the language server attached: the server regenerates the
      -- designer on save (generateDesignerOnSave, lsp/webforms.lua) and reports
      -- problems as diagnostics; only pick up the new designer if it is open.
      if not path:match('%.vb$') and #vim.lsp.get_clients({ bufnr = args.buf, name = 'webforms' }) > 0 then
        vim.defer_fn(function()
          local designer = vim.fn.bufnr(path .. '.designer.vb')
          if designer ~= -1 then
            vim.cmd.checktime(designer)
          end
        end, 1000)
        return
      end
      M.designer(path)
    end,
  })
  vim.api.nvim_create_user_command('WebFormsDesigner', function()
    M.designer(vim.api.nvim_buf_get_name(0))
  end, { desc = 'Regenerate the designer file for this page' })
end

return M

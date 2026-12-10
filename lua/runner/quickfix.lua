-- Turns a finished command's output into a quickfix list.
local M = {}

-- 'errorformat' presets usable from runner files as require('runner').efm.<name>.
M.efm = {
  -- MSBuild / csc / vbc / aspnet_compiler:
  --   C:\x\File.vb(12,5): error BC30451: 'x' is not declared.
  --   C:\x\File.cs(1,2,1,9): warning CS0168: ...
  --   C:\x\Page.aspx.vb(12): error BC30002: ...
  --   C:\x\Proj.vbproj : error MSB3202: ...
  --   MSBUILD : error MSB1009: Project file does not exist.
  -- The trailing ' [C:\x\Proj.vbproj]' is stripped before parsing (see clean()).
  msbuild = table.concat({
    [[%f(%l\,%c\,%e\,%k): %trror %m]],
    [[%f(%l\,%c\,%e\,%k): %tarning %m]],
    [[%f(%l\,%c): %trror %m]],
    [[%f(%l\,%c): %tarning %m]],
    [[%f(%l): %trror %m]],
    [[%f(%l): %tarning %m]],
    [[%*[A-Z] : %trror %m]],
    [[%f : %trror %m]],
    [[%f : %tarning %m]],
    [[%-G%.%#]],
  }, ','),
}

-- Tells the parser which directory relative file names are relative to.
local DIR_LINE = "nvim-runner: entering '%s'"
local DIR_EFM = [[%Dnvim-runner: entering '%f']]

local function clean(line)
  line = vim.trim(line)
  line = line:gsub('%s+%[[^%]]+%.%a*proj%]$', '')
  line = line:gsub('%s+%[[^%]]+%.sln%]$', '')
  return line
end

--- Get the 'errorformat' a `:compiler` plugin would set, without touching any real buffer.
---@param name string
---@return string?
function M.compiler_efm(name)
  local buf = vim.api.nvim_create_buf(false, true)
  local ok, err = pcall(vim.api.nvim_buf_call, buf, function()
    vim.cmd.compiler(name)
  end)
  local efm = ok and vim.bo[buf].errorformat or nil
  vim.api.nvim_buf_delete(buf, { force = true })
  if not ok then
    vim.notify('runner: ' .. err, vim.log.levels.ERROR)
  end
  return efm
end

--- Parse output lines and replace the quickfix list. Only valid, de-duplicated entries
--- are kept (errors before warnings). Returns the number of entries and errors.
---@param lines string[]
---@param opts { efm: string, cwd: string, title: string }
---@return integer count, integer errors
function M.set(lines, opts)
  local input = { DIR_LINE:format(opts.cwd) }
  for i, line in ipairs(lines) do
    input[i + 1] = clean(line)
  end
  local items = vim.fn.getqflist({ lines = input, efm = DIR_EFM .. ',' .. opts.efm }).items

  local seen, errors, others = {}, {}, {}
  for _, item in ipairs(items) do
    if item.valid == 1 then
      local key = table.concat({ item.bufnr, item.lnum, item.col, item.type, item.text }, '\0')
      if not seen[key] then
        seen[key] = true
        table.insert(item.type:lower() == 'e' and errors or others, item)
      end
    end
  end
  local nerrors = #errors
  local all = vim.list_extend(errors, others)
  vim.fn.setqflist({}, ' ', { title = opts.title, items = all })
  return #all, nerrors
end

-- Most lines the quickfix window opens with; fewer entries give a shorter window.
M.max_height = 8

--- Open the quickfix list at the bottom, sized to its entries (at most max_height),
--- with a fixed height so other splits opening and closing don't stretch it.
function M.open()
  local count = #vim.fn.getqflist()
  vim.cmd(('botright %dcopen'):format(math.max(1, math.min(count, M.max_height))))
  vim.wo.winfixheight = true
end

return M

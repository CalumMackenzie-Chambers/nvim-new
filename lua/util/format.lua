-- Format-on-save policy (used by lua/plugins/conform.lua).
-- Format on save only where the project has opted in to that formatter, so
-- shared repos without one (eComV4) never get whole-file reformat diffs.
-- rustfmt, stylua, zig fmt, fantomas and mix format are the norm for their languages, so always run.
local function file_contains(path, needle)
  if not vim.uv.fs_stat(path) then
    return false
  end
  return table.concat(vim.fn.readfile(path), '\n'):find(needle, 1, true) ~= nil
end

-- vim.fs.root (upward search) calls these with (base name, containing dir).
local opted_in = {
  rustfmt = function()
    return true
  end,
  stylua = function()
    return true
  end,
  zigfmt = function()
    return true
  end,
  fantomas = function()
    return true
  end,
  mix = function()
    return true
  end,
  prettier = function(buf)
    return vim.fs.root(buf, function(name, dir)
      return name:match('^%.prettierrc') ~= nil
        or name:match('^prettier%.config%.') ~= nil
        or (name == 'package.json' and file_contains(dir .. '/package.json', '"prettier"'))
    end) ~= nil
  end,
  csharpier = function(buf)
    return vim.fs.root(buf, function(name, dir)
      return name:match('^%.csharpierrc') ~= nil
        or (name == '.config' and file_contains(dir .. '/.config/dotnet-tools.json', 'csharpier'))
    end) ~= nil
  end,
}

local function format_on_save(buf)
  if vim.g.format_on_save == false or vim.b[buf].format_on_save == false then
    return
  end
  local names = require('conform').list_formatters_to_run(buf)
  if #names == 0 then
    return
  end -- no LSP fallback on save
  for _, f in ipairs(names) do
    local check = opted_in[f.name]
    if not (check and check(buf)) then
      return
    end
  end
  return { timeout_ms = 2000, lsp_format = 'never' }
end

return {
  on_save = format_on_save,
  -- Does the project containing `buf` opt in to formatter `name`?
  opted_in = function(buf, name)
    return opted_in[name] ~= nil and opted_in[name](buf)
  end,
}

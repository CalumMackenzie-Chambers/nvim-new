-- nvim-treesitter (main branch) only installs parsers + queries; Neovim
-- itself does the highlighting. Parser builds need the `tree-sitter` CLI and
-- a C compiler on PATH (scripts/install-tools.ps1 installs both).
local parsers = {
  -- web / storefront
  'astro',
  'css',
  'html',
  'javascript',
  'json',
  'scss',
  'tsx',
  'typescript',
  -- .NET
  'c_sharp',
  'razor',
  'xml',
  'sql',
  -- rust / bevy (ron = scene/asset files, wgsl = shaders)
  'rust',
  'ron',
  'wgsl',
  'toml',
  -- Advent of Code languages
  'zig',
  'fsharp',
  'elixir',
  'heex',
  'ruby',
  -- misc
  'bash',
  'lua',
  'markdown',
  'markdown_inline',
  'powershell',
  'query',
  'vim',
  'vimdoc',
  'yaml',
}

-- Filetypes where treesitter is deliberately off: C# uses Roslyn semantic
-- tokens; VB has no parser (after/syntax/vbnet.vim does the highlighting).
local skip_ft = { cs = true, vbnet = true }

return {
  src = 'https://github.com/nvim-treesitter/nvim-treesitter',
  version = 'main',
  setup = function()
    -- No MSVC/gcc on this machine; zig ships a drop-in C compiler.
    if
      vim.fn.has('win32') == 1
      and vim.env.CC == nil
      and vim.fn.executable('cl') == 0
      and vim.fn.executable('gcc') == 0
      and vim.fn.executable('zig') == 1
    then
      vim.env.CC = 'zig cc'
    end

    local ts = require('nvim-treesitter')

    -- Install whatever is missing (async; no-op once everything is present).
    local installed = {}
    for _, p in ipairs(ts.get_installed()) do
      installed[p] = true
    end
    local missing = vim.tbl_filter(function(p)
      return not installed[p]
    end, parsers)
    if #missing > 0 and vim.fn.executable('tree-sitter') == 1 then
      ts.install(missing)
    end

    vim.api.nvim_create_autocmd('PackChanged', {
      desc = 'Update treesitter parsers when the plugin is updated',
      callback = function(ev)
        if ev.data.spec.name == 'nvim-treesitter' and ev.data.kind == 'update' then
          vim.schedule(function()
            vim.cmd('TSUpdate')
          end)
        end
      end,
    })

    local bigfile = require('util.bigfile')
    vim.api.nvim_create_autocmd('FileType', {
      desc = 'Start treesitter highlighting where a parser exists',
      callback = function(ev)
        if skip_ft[ev.match] or bigfile.is_big(ev.buf) then
          return
        end
        local lang = vim.treesitter.language.get_lang(ev.match)
        if lang and vim.treesitter.language.add(lang) then
          pcall(vim.treesitter.start, ev.buf, lang)
        end
      end,
    })
  end,
}

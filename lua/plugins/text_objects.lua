return {
  src = 'https://github.com/nvim-mini/mini.ai',
  deps = {
    -- Provides the `textobjects` queries (@function.outer etc.) that the
    -- treesitter specs below rely on. Queries only; no setup needed.
    { src = 'https://github.com/nvim-treesitter/nvim-treesitter-textobjects', version = 'main' },
  },
  setup = function()
    local ai = require('mini.ai')
    ai.setup({
      n_lines = 500,
      custom_textobjects = {
        o = ai.gen_spec.treesitter({
          a = { '@block.outer', '@conditional.outer', '@loop.outer' },
          i = { '@block.inner', '@conditional.inner', '@loop.inner' },
        }),
        f = ai.gen_spec.treesitter({ a = '@function.outer', i = '@function.inner' }),
        c = ai.gen_spec.treesitter({ a = '@class.outer', i = '@class.inner' }),
        t = { '<([%p%w]-)%f[^<%w][^<>]->.-</%1>', '^<.->().*()</[^/]->$' },
        d = { '%f[%d]%d+' }, -- digits
        e = { -- Word with case
          { '%u[%l%d]+%f[^%l%d]', '%f[%S][%l%d]+%f[^%l%d]', '%f[%P][%l%d]+%f[^%l%d]', '^[%l%d]+%f[^%l%d]' },
          '^().*()$',
        },
        u = ai.gen_spec.function_call(),
        U = ai.gen_spec.function_call({ name_pattern = '[%w_]' }),
      },
    })

    -- VB has no treesitter parser: use indentation-based Sub/Class/block
    -- objects instead (af/if, ac/ic, ao/io). They search the whole buffer,
    -- so lift the n_lines limit for these huge files.
    vim.api.nvim_create_autocmd('FileType', {
      pattern = 'vbnet',
      callback = function(ev)
        local cfg = require('util.vb_textobjects').config()
        cfg.n_lines = 100000
        vim.b[ev.buf].miniai_config = cfg
      end,
    })
  end,
}

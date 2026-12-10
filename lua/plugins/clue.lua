-- Press a prefix (<leader>, g, z, [, ], ", ', <C-w>) and pause: a window
-- lists every key that can follow, using each mapping's `desc`.
return {
  src = 'https://github.com/nvim-mini/mini.clue',
  setup = function()
    local clue = require('mini.clue')

    local function triggers(modes, keys)
      local t = {}
      for _, mode in ipairs(modes) do
        table.insert(t, { mode = mode, keys = keys })
      end
      return t
    end

    local all = {}
    for _, group in ipairs({
      triggers({ 'n', 'x' }, '<Leader>'),
      triggers({ 'n', 'x' }, 'g'),
      triggers({ 'n', 'x' }, 'z'),
      triggers({ 'n', 'x' }, '"'),
      triggers({ 'n', 'x' }, "'"),
      triggers({ 'n', 'x' }, '`'),
      triggers({ 'n' }, '['),
      triggers({ 'n' }, ']'),
      triggers({ 'n' }, '<C-w>'),
      triggers({ 'i', 'c' }, '<C-r>'),
      triggers({ 'i' }, '<C-x>'),
    }) do
      vim.list_extend(all, group)
    end

    clue.setup({
      triggers = all,
      clues = {
        { mode = 'n', keys = '<Leader>f', desc = '+find' },
        { mode = 'n', keys = '<Leader>h', desc = '+marked files' },
        { mode = 'n', keys = '<Leader>g', desc = '+git' },
        { mode = 'n', keys = '<Leader>r', desc = '+run' },
        { mode = 'n', keys = '<Leader>c', desc = '+code' },
        { mode = 'n', keys = '<Leader>t', desc = '+tools' },
        { mode = 'n', keys = '<Leader>tc', desc = '+toolchain' },
        { mode = 'n', keys = 'gr', desc = '+lsp' },
        clue.gen_clues.builtin_completion(),
        clue.gen_clues.g(),
        clue.gen_clues.marks(),
        clue.gen_clues.registers(),
        clue.gen_clues.windows(),
        clue.gen_clues.z(),
        clue.gen_clues.square_brackets(),
      },
      window = { delay = 400, config = { width = 'auto' } },
    })
  end,
}

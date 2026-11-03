-- sa{motion}{char} add, sd{char} delete, sr{old}{new} replace.
-- e.g. saiw" quotes a word, sd" removes quotes, srt<div> swaps a tag.
return {
  src = 'https://github.com/nvim-mini/mini.surround',
  setup = function()
    require('mini.surround').setup()
  end,
}

# config.fish installs fundle in the first interactive shell; until then there is nothing to load.
if functions -q fundle
  fundle plugin 'danhper/fish-fastdir'

  fundle init
end

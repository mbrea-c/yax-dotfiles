local function mod(keys)
  return "SUPER + " .. keys
end

local function mod_shift(keys)
  return "SUPER + SHIFT + " .. keys
end

local function mod_ctrl(keys)
  return "SUPER + CTRL + " .. keys
end

-- Move focus with vim keys
hl.bind(mod("h"), hl.dsp.focus({ direction = "l" }))
hl.bind(mod("j"), hl.dsp.focus({ direction = "d" }))
hl.bind(mod("k"), hl.dsp.focus({ direction = "u" }))
hl.bind(mod("l"), hl.dsp.focus({ direction = "r" }))

-- Move windows with vim keys
hl.bind(mod_shift("h"), hl.dsp.window.move({ direction = "l" }))
hl.bind(mod_shift("j"), hl.dsp.window.move({ direction = "d" }))
hl.bind(mod_shift("k"), hl.dsp.window.move({ direction = "u" }))
hl.bind(mod_shift("l"), hl.dsp.window.move({ direction = "r" }))

hl.bind(mod("q"), hl.dsp.window.close())
hl.bind(mod_shift("q"), hl.dsp.window.kill())

hl.bind(mod("f"), hl.dsp.window.fullscreen({ action = "toggle" }))

hl.bind(mod("v"), hl.dsp.layout("preselect d"))
hl.bind(mod("b"), hl.dsp.layout("preselect r"))
hl.bind(mod_shift("v"), hl.dsp.layout("preselect u"))
hl.bind(mod_shift("b"), hl.dsp.layout("preselect l"))

hl.bind(mod("slash"), hl.dsp.layout("togglesplit"))
hl.bind(mod_shift("space"), hl.dsp.window.float({ action = "toggle" }))

-- Reload desktop configs
hl.bind(mod_shift("c"), function()
  hl.dispatch(hl.dsp.exec_cmd("hyprctl reload"))
  hl.dispatch(hl.dsp.exec_cmd("systemctl --user restart caelestia.service"))
end)

hl.bind(mod("return"), hl.dsp.exec_cmd("kitty"))
hl.bind(mod("u"), hl.dsp.exec_cmd("unipicker"))

hl.bind(mod("d"), hl.dsp.global("caelestia:launcher"))
hl.bind(mod("s"), hl.dsp.global("caelestia:sidebar"))
hl.bind(mod_shift("e"), hl.dsp.global("caelestia:session"))

for i = 1, 10 do
  local key = i % 10
  hl.bind(mod(tostring(key)), hl.dsp.focus({ workspace = i }))
  hl.bind(mod_shift(tostring(key)), hl.dsp.window.move({ workspace = i, follow = false }))
end

hl.bind(mod("mouse:272"), hl.dsp.window.drag(), { mouse = true })
hl.bind(mod("mouse:273"), hl.dsp.window.resize(), { mouse = true })

-- "locked" allows these binds to work in lockscreen
hl.bind(mod_ctrl("space"), hl.dsp.global("caelestia:mediaToggle"), { locked = true })
hl.bind("XF86AudioPlay", hl.dsp.global("caelestia:mediaToggle"), { locked = true })
hl.bind("XF86AudioPause", hl.dsp.global("caelestia:mediaToggle"), { locked = true })
hl.bind(mod_ctrl("equal"), hl.dsp.global("caelestia:mediaNext"), { locked = true })
hl.bind("XF86AudioNext", hl.dsp.global("caelestia:mediaNext"), { locked = true })
hl.bind(mod_ctrl("minus"), hl.dsp.global("caelestia:mediaPrev"), { locked = true })
hl.bind("XF86AudioPrev", hl.dsp.global("caelestia:mediaPrev"), { locked = true })
hl.bind("XF86AudioStop", hl.dsp.global("caelestia:mediaStop"), { locked = true })

hl.bind("XF86MonBrightnessUp", hl.dsp.global("caelestia:brightnessUp"), { locked = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.global("caelestia:brightnessDown"), { locked = true })

hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), { locked = true })
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), { locked = true })

hl.bind(
  "XF86AudioRaiseVolume",
  hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ 0; wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"),
  { locked = true, repeating = true }
)
hl.bind(
  "XF86AudioLowerVolume",
  hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ 0; wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),
  { locked = true, repeating = true }
)

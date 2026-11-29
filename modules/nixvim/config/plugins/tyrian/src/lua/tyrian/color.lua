-- Keep intermediate RGB and HSV components at full precision until a highlight is applied.
local Color = {}
Color.__index = Color

local function rgb(r, g, b)
  return setmetatable({ r = r, g = g, b = b }, Color)
end

local function hsv(h, s, v)
  return setmetatable({ h = h, s = s, v = v }, Color)
end

function Color.from_hex(hex)
  local r, g, b = hex:match("^#(%x%x)(%x%x)(%x%x)$")
  assert(r, "invalid Tyrian color: " .. hex)
  return rgb(tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255)
end

function Color:rgb()
  if self.r then
    return self.r, self.g, self.b
  end
  local h, s, v = self.h * 6, self.s, self.v
  local sector = math.floor(h)
  local f = h - sector
  local p, q, t = v * (1 - s), v * (1 - f * s), v * (1 - (1 - f) * s)
  sector = sector % 6
  if sector == 0 then
    return v, t, p
  end
  if sector == 1 then
    return q, v, p
  end
  if sector == 2 then
    return p, v, t
  end
  if sector == 3 then
    return p, q, v
  end
  if sector == 4 then
    return t, p, v
  end
  return v, p, q
end

function Color:hsv()
  if self.h then
    return self.h, self.s, self.v
  end
  local r, g, b = self.r, self.g, self.b
  local v = math.max(r, g, b)
  local delta = v - math.min(r, g, b)
  if delta == 0 then
    return 0, 0, v
  end
  local hue
  if v == r then
    hue = (g - b) / delta + (g < b and 6 or 0)
  elseif v == g then
    hue = (b - r) / delta + 2
  else
    hue = (r - g) / delta + 4
  end
  return hue / 6, delta / v, v
end

function Color:darkened(amount)
  local h, s, v = self:hsv()
  return hsv(h, s, v * (1 - (amount or 0.1)))
end

function Color:lightened(amount)
  local h, s, v = self:hsv()
  return hsv(h, s, 1 - (1 - (amount or 0.1)) * (1 - v))
end

function Color:desaturated(amount)
  local h, s, v = self:hsv()
  return hsv(h, s * (1 - (amount or 0.1)), v)
end

function Color:saturated(amount)
  local h, s, v = self:hsv()
  return hsv(h, 1 - (1 - (amount or 0.1)) * (1 - s), v)
end

local function mix(left, right, ratio)
  return (1 - ratio) * left + ratio * right
end

function Color:mixed_rgb(other, ratio)
  ratio = ratio or 0.5
  local r, g, b = self:rgb()
  local r2, g2, b2 = other:rgb()
  return rgb(mix(r, r2, ratio), mix(g, g2, ratio), mix(b, b2, ratio))
end

function Color:mixed_hsv(other, ratio)
  ratio = ratio or 0.5
  local h, s, v = self:hsv()
  local h2, s2, v2 = other:hsv()
  -- The original Nix highlight definitions interpolate the normalized hue coordinate linearly.
  return hsv(mix(h, h2, ratio), mix(s, s2, ratio), mix(v, v2, ratio))
end

local function byte(value)
  return math.floor(value * 255 + 0.5)
end

local function linear(channel)
  local s = byte(channel) / 255
  return s <= 0.04045 and s / 12.92 or ((s + 0.055) / 1.055) ^ 2.4
end

local function luminance(color)
  local r, g, b = color:rgb()
  return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
end

function Color:contrast(other)
  local a, b = luminance(self), luminance(other)
  return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05)
end

local black, white = Color.from_hex("#000000"), Color.from_hex("#ffffff")

-- Keep the palette hue and make the smallest adjustment needed for legible text.
function Color:readable_on(surface)
  if self:contrast(surface) >= 4.5 then return self end
  local start, target = self, black
  if white:contrast(surface) > black:contrast(surface) then
    target = self:lightened(1)
    if target:contrast(surface) < 4.5 then start, target = target, white end
  end
  local low, high = 0, 1
  for _ = 1, 8 do
    local mid = (low + high) / 2
    if start:mixed_rgb(target, mid):contrast(surface) >= 4.5 then high = mid else low = mid end
  end
  return start:mixed_rgb(target, high)
end

function Color:out()
  local r, g, b = self:rgb()
  return ("#%02x%02x%02x"):format(byte(r), byte(g), byte(b))
end

return Color

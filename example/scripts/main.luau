local layout = require("./layout")

for index = 1, 3 do
    local x, y = layout.position(index)
    local ball = spawn("ball " .. index)
    ball:move(x, y)
end

return "placed 3 balls"

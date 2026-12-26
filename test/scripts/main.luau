local math2 = require("./lib/math2")
local shapes = require("./lib/shapes")
local aliased = require("@lib/math2")

assert(math2 == aliased, "a module must run once")
return math2.double(shapes.sides("square")) + math2.loads

module example;

import luau;
import std::io;
import std::time;

const int MAX_BALLS = 16;
const int MAX_NAME = 32;

struct Ball {
    char[MAX_NAME] name;
    sz nameLen;
    double x;
    double y;
}

Ball[MAX_BALLS] balls;
int ballCount;

fn Ball*? spawn(luau::State* state, String name) {
    if (ballCount == MAX_BALLS) return state.fail("only %d balls are allowed", MAX_BALLS)~;
    if (name.len > MAX_NAME) return state.fail("the name '%s' is too long", name)~;
    Ball* ball = &balls[ballCount++];
    ball.name[:name.len] = name[..];
    ball.nameLen = name.len;
    return ball;
}

fn void Ball.move(Ball* self, double x, double y) {
    self.x += x;
    self.y += y;
}

fn bool isLate(void* deadline) => clock::now() > *(Clock*)deadline;

fn void report(luau::State* state, fault reason) {
    io::printfn("%s: %s", reason, state.getError());
    if (state.getTraceback().len) io::print(state.getTraceback());
}

fn int main() {
    luau::State? created = luau::create();
    if (catch reason = created) {
        io::printfn("Failed to start Luau: %s", reason);
        return 1;
    }
    luau::State state = created;
    defer state.free();

    state.setFunction("spawn", &spawn)!!;
    state.setMethod(Ball, "move", &Ball.move)!!;

    String? result = state.evalFile(String, "scripts/main.luau");
    if (catch reason = result) {
        report(&state, reason);
        return 1;
    }
    io::printn(result);
    foreach (&ball : balls[:ballCount]) {
        io::printfn("%s is at %.0f, %.0f", (String)ball.name[:ball.nameLen], ball.x, ball.y);
    }

    io::printn("\nA script with a mistake:");
    if (catch reason = state.run("local ball = spawn('extra')\nball:move('left')")) report(&state, reason);

    io::printn("\nA script that never ends, stopped after 100 ms:");
    Clock deadline = clock::now().add_duration(time::ms(100));
    state.setStop(&isLate, &deadline);
    if (catch reason = state.run("while true do end")) report(&state, reason);
    return 0;
}

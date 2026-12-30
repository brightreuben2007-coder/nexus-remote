const assert = require("node:assert/strict");
const path = require("node:path");

process.argv[2] = path.resolve(__dirname, "../build");
const bridge = require.resolve("../gamepad/viiper_bridge.cjs");
const reports = [];
for (const [type, south, north, size, small] of [
    ["xbox360", 4096, 32768, 2, 1],
    ["dualshock4", 32, 128, 8, 1],
    ["dualsense", 32, 128, 31, 3],
    ["ns2pro", 1, 8, 34, null],
]) {
    process.argv[4] = type;
    delete require.cache[bridge];
    const { mapFrame, motorReports } = require(bridge);
    const neutral = mapFrame([0, 0, 0, 0, 0, 0, 0]);
    assert.equal(neutral.Buttons, 0);
    const face = mapFrame([4096 | 32768, 0, 0, 0, 0, 0, 0]);
    assert.equal(face.Buttons, south | north);
    const axes = mapFrame([9, 255, 255, -32767, 32767, 32767, -32767]);
    if (type.startsWith("dual")) {
        assert.equal(axes.Dpad, 9);
        assert.equal(axes.Stickly, -127);
        assert.equal(axes.Triggerl2, 255);
        assert.equal(axes.Buttons, 3072);
    } else if (type === "ns2pro") {
        assert.equal(neutral.Lx, 2048);
        assert.equal(axes.Ly, 4095);
        assert.equal(axes.Buttons, 2048 | 512 | 8192 | 32);
    }
    const output = motorReports(type, (large, weak) => reports.push([large, weak]));
    const bytes = Buffer.alloc(size);
    if (small !== null) {
        bytes[0] = 1;
        bytes[small] = 22;
        bytes[type === "xbox360" ? 0 : small + 1] = 88;
    }
    output(bytes.subarray(0, 1));
    assert.equal(reports.length, 0);
    output(bytes.subarray(1));
    assert.deepEqual(reports.splice(0), small === null ? [] : [[88, 22]]);
    if (type.startsWith("dual")) {
        bytes[0] = 2;
        output(bytes);
        assert.equal(reports.length, 0);
    }
    console.log(type, "passed");
}

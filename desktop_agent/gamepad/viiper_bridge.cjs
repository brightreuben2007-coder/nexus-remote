// The pinned MIT client handles VIIPER authentication and stream framing.
const fs = require("node:fs");
const path = require("node:path");
const readline = require("node:readline");
const { ViiperClient } = require(path.resolve(process.argv[2], "package"));
const { Xbox360Input } = require(path.resolve(process.argv[2], "package/dist/devices/Xbox360"));

const models = {
    xbox360: "Xbox360", dualshock4: "Dualshock4",
    dualsense: "Dualsense", ns2pro: "Ns2pro",
};
const type = process.argv[4] || "xbox360";
if (!Object.hasOwn(models, type)) throw new Error("Unknown pad");
const name = models[type];
const { Button, [name + "Input"]: Input } = require(
    path.resolve(process.argv[2], "package/dist/devices", name)
);

function mapFrame([buttons, lt, rt, lx, ly, rx, ry]) {
    // Input bit order follows the existing XInput wire report.
    const remap = (names) => names.reduce((mask, key, bit) =>
        buttons & (1 << bit) ? mask | Button[key] : mask, 0);
    const sticks = { Lx: lx, Ly: ly, Rx: rx, Ry: ry };
    if (type === "xbox360") {
        return new Xbox360Input({ Buttons: buttons, Lt: lt, Rt: rt, ...sticks });
    }
    if (type === "ns2pro") {
        const axis = value => Math.round((value + 32767) * 4095 / 65534);
        const Buttons = remap([
            "Up", "Down", "Left", "Right", "Plus", "Minus", "LeftStick", "RightStick",
            "L", "R", "Home", "", "B", "A", "Y", "X",
        ]) | (lt ? Button.ZL : 0) | (rt ? Button.ZR : 0);
        return new Input({ Buttons, Lx: axis(lx), Ly: axis(ly), Rx: axis(rx), Ry: axis(ry) });
    }
    const axis = value => Math.round(value * 127 / 32767);
    const Buttons = remap([
        "", "", "", "", "Options", type === "dualsense" ? "Create" : "Share",
        "L3", "R3", "L1", "R1", "PS", "", "Cross", "Circle", "Square", "Triangle",
    ]) | (lt ? Button.L2 : 0) | (rt ? Button.R2 : 0);
    return new Input({
        Buttons, Dpad: buttons & 15, Triggerl2: lt, Triggerr2: rt,
        Sticklx: axis(lx), Stickly: axis(-ly), Stickrx: axis(rx), Stickry: axis(-ry),
    });
}

function motorReports(reportType, send) {
    const size = { xbox360: 2, dualshock4: 8, dualsense: 31 }[reportType];
    let pending = Buffer.alloc(0);
    return (data) => {
        if (!size) return;
        pending = Buffer.concat([pending, data]);
        while (pending.length >= size) {
            if (reportType === "xbox360") {
                send(pending[0], pending[1]);
            } else if ((pending[0] & 1) || (reportType === "dualsense" && (pending[2] & 4))) {
                const small = reportType === "dualsense" ? 3 : 1;
                send(pending[small + 1], pending[small]);
            }
            pending = pending.subarray(size);
        }
    };
}

async function main() {
    const key = fs.readFileSync(path.join(process.env.APPDATA, "VIIPER", "viiper.key.txt"), "utf8").trim();
    if (!key) throw new Error("No local credentials");
    const client = new ViiperClient("127.0.0.1", Number(process.argv[3]), key);
    const info = await client.ping();
    if (!/^v?0\.10\.3$/.test(info.version)) throw new Error("Unexpected version");
    const { busId } = await client.buscreate();
    const { device } = await client.addDeviceAndConnect(busId, { type });
    device.on("error", () => process.exit(1));
    device.on("end", () => process.exit(1));
    device.on("output", motorReports(type, (large, small) => {
        process.stdout.write(`motor ${large} ${small}\n`);
    }));
    const lines = readline.createInterface({ input: process.stdin });
    process.stdout.write("ready\n");
    for await (const line of lines) {
        await device.send(mapFrame(JSON.parse(line)));
        process.stdout.write("sent\n");
    }
    device.close();
}

module.exports = { mapFrame, motorReports };

if (require.main === module) {
    main().catch((err) => {
        // Never print credentials or input frames.
        process.stderr.write(`VIIPER client failed: ${err.name}\n`);
        process.exit(1);
    });
}

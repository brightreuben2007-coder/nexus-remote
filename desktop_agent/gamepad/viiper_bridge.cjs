// The pinned MIT client handles VIIPER authentication and stream framing.
const fs = require("node:fs");
const path = require("node:path");
const readline = require("node:readline");
const { ViiperClient } = require(path.resolve(process.argv[2], "package"));
const { Xbox360Input } = require(path.resolve(process.argv[2], "package/dist/devices/Xbox360"));

async function main() {
    const key = fs.readFileSync(path.join(process.env.APPDATA, "VIIPER", "viiper.key.txt"), "utf8").trim();
    if (!key) throw new Error("No local credentials");
    const client = new ViiperClient("127.0.0.1", Number(process.argv[3]), key);
    const info = await client.ping();
    if (!/^v?0\.10\.3$/.test(info.version)) throw new Error("Unexpected version");
    const { busId } = await client.buscreate();
    const { device } = await client.addDeviceAndConnect(busId, { type: "xbox360" });
    device.on("error", () => process.exit(1));
    device.on("end", () => process.exit(1));
    let pending = Buffer.alloc(0);
    device.on("output", (data) => {
        pending = Buffer.concat([pending, data]);
        while (pending.length >= 2) {
            process.stdout.write(`motor ${pending[0]} ${pending[1]}\n`);
            pending = pending.subarray(2);
        }
    });
    const lines = readline.createInterface({ input: process.stdin });
    process.stdout.write("ready\n");
    for await (const line of lines) {
        const [Buttons, Lt, Rt, Lx, Ly, Rx, Ry] = JSON.parse(line);
        await device.send(new Xbox360Input({ Buttons, Lt, Rt, Lx, Ly, Rx, Ry }));
        process.stdout.write("sent\n");
    }
    device.close();
}

main().catch((err) => {
    // Never print exception text, credentials or input frames.
    process.stderr.write(`VIIPER client failed: ${err.name} at ${err.stack.split("\n").find(s => s.includes("viiper_bridge.cjs:"))?.match(/cjs:\d+/)?.[0]}\n`);
    process.exit(1);
});

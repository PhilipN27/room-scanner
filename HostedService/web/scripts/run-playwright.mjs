import { spawn } from "node:child_process";
import { runWithFixtureCleanup, stopFixture } from "./fixture-cleanup.mjs";

const port = process.env.ROOMSCAN_WEB_FIXTURE_PORT ?? "4173";
const baseURL = `http://127.0.0.1:${port}`;
const fixture = spawn(process.execPath, ["scripts/serve-fixture.mjs"], {
  cwd: process.cwd(),
  env: { ...process.env, ROOMSCAN_WEB_FIXTURE_PORT: port },
  stdio: ["ignore", "pipe", "inherit"],
});

process.exitCode = await runWithFixtureCleanup(async () => {
  await ready(fixture, `roomscan-web-fixture-ready:${port}`);
  return child("playwright", ["test", "--config", "playwright.config.mjs"], {
    ...process.env,
    ROOMSCAN_WEB_BASE_URL: baseURL,
  });
}, () => stopFixture(fixture), () => console.error("fixture_server_cleanup_failed"));

function child(command, args, env) {
  return new Promise((resolve, reject) => {
    const childProcess = spawn(command, args, { cwd: process.cwd(), env, stdio: "inherit" });
    childProcess.once("error", reject);
    childProcess.once("exit", (code, signal) => signal === null && code !== null ? resolve(code) : reject(new Error(`playwright_terminated:${signal ?? "unknown"}`)));
  });
}

function ready(process, marker) {
  return new Promise((resolve, reject) => {
    let output = "";
    const timer = setTimeout(() => reject(new Error("fixture_server_timeout")), 15_000);
    const fail = (error) => { clearTimeout(timer); reject(error); };
    process.once("error", fail);
    process.once("exit", (code) => fail(new Error(`fixture_server_exit:${code ?? "unknown"}`)));
    process.stdout.on("data", (chunk) => {
      output += chunk.toString("utf8");
      if (output.includes(marker)) { clearTimeout(timer); resolve(); }
    });
  });
}

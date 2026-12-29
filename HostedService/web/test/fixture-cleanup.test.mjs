import assert from "node:assert/strict";
import { EventEmitter } from "node:events";
import test from "node:test";
import { runWithFixtureCleanup, stopFixture } from "../scripts/fixture-cleanup.mjs";

test("successful fixture shutdown preserves the browser exit status", async () => {
  let cleanups = 0;
  let reports = 0;
  for (const exitCode of [0, 7]) {
    assert.equal(await runWithFixtureCleanup(
      async () => exitCode,
      async () => { cleanups += 1; },
      () => { reports += 1; },
    ), exitCode);
  }
  assert.equal(cleanups, 2);
  assert.equal(reports, 0);
});

test("successful fixture shutdown preserves the original readiness or spawn error", async () => {
  const failure = new Error("fixture_server_timeout");
  let cleanups = 0;
  await assert.rejects(() => runWithFixtureCleanup(
    async () => { throw failure; },
    async () => { cleanups += 1; },
    () => assert.fail("successful cleanup must not report a failure"),
  ), (error) => error === failure);
  assert.equal(cleanups, 1);
});

test("failed fixture shutdown is reported without masking the original failure", async () => {
  const failure = new Error("playwright_terminated:SIGTERM");
  const cleanupFailure = new Error("fixture_server_did_not_exit");
  let reports = 0;
  await assert.rejects(() => runWithFixtureCleanup(
    async () => { throw failure; },
    async () => { throw cleanupFailure; },
    () => { reports += 1; },
  ), (error) => error === failure);
  assert.equal(reports, 1);
});

test("failed fixture shutdown preserves a nonzero browser exit status", async () => {
  let reports = 0;
  assert.equal(await runWithFixtureCleanup(
    async () => 7,
    async () => { throw new Error("fixture_server_did_not_exit"); },
    () => { reports += 1; },
  ), 7);
  assert.equal(reports, 1);
});

test("failed fixture shutdown fails an otherwise successful browser run", async () => {
  const cleanupFailure = new Error("fixture_server_did_not_exit");
  let reports = 0;
  await assert.rejects(() => runWithFixtureCleanup(
    async () => 0,
    async () => { throw cleanupFailure; },
    () => { reports += 1; },
  ), (error) => error === cleanupFailure);
  assert.equal(reports, 1);
});

test("an undefined original rejection is not replaced by cleanup failure", async () => {
  let rejected = false;
  let reports = 0;
  try {
    await runWithFixtureCleanup(
      async () => { throw undefined; },
      async () => { throw new Error("fixture_server_did_not_exit"); },
      () => { reports += 1; },
    );
  } catch (error) {
    rejected = true;
    assert.equal(error, undefined);
  }
  assert.equal(rejected, true);
  assert.equal(reports, 1);
});

function fixtureChild(onKill) {
  const fixture = new EventEmitter();
  fixture.exitCode = null;
  fixture.signalCode = null;
  fixture.kill = (signal) => onKill(fixture, signal);
  return fixture;
}

test("an already exited fixture is not signaled again", async () => {
  for (const [exitCode, signalCode] of [[0, null], [null, "SIGTERM"]]) {
    const fixture = fixtureChild(() => assert.fail("the fixture is already stopped"));
    fixture.exitCode = exitCode;
    fixture.signalCode = signalCode;
    await stopFixture(fixture);
  }
});

test("graceful fixture shutdown observes exit even when emitted during kill", async () => {
  const signals = [];
  const fixture = fixtureChild((child, signal) => {
    signals.push(signal);
    child.exitCode = 0;
    child.emit("exit", 0, null);
  });
  await stopFixture(fixture);
  assert.deepEqual(signals, ["SIGTERM"]);
});

test("signal-terminated fixture shutdown is a completed cleanup", async () => {
  const fixture = fixtureChild((child, signal) => {
    child.signalCode = signal;
    child.emit("exit", null, signal);
  });
  await stopFixture(fixture);
  assert.equal(fixture.signalCode, "SIGTERM");
});

test("graceful shutdown timeout force-stops only the owned child and remains a reported failure", async () => {
  const signals = [];
  let reports = 0;
  const fixture = fixtureChild((child, signal) => {
    signals.push(signal);
    if (signal === "SIGKILL") {
      child.signalCode = signal;
      child.emit("exit", null, signal);
    }
  });
  assert.equal(await runWithFixtureCleanup(
    async () => 7,
    () => stopFixture(fixture, 1),
    () => { reports += 1; },
  ), 7);
  assert.deepEqual(signals, ["SIGTERM", "SIGKILL"]);
  assert.equal(fixture.signalCode, "SIGKILL");
  assert.equal(reports, 1);
});

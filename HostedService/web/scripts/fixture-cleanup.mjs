/** Keep fixture shutdown separate from the browser operation's outcome. */
export async function runWithFixtureCleanup(operation, cleanup, reportCleanupFailure) {
  let exitCode;
  let operationError;
  let operationFailed = false;
  try {
    exitCode = await operation();
  } catch (error) {
    operationFailed = true;
    operationError = error;
  }
  let cleanupError;
  let cleanupFailed = false;
  try {
    await cleanup();
  } catch (error) {
    cleanupFailed = true;
    cleanupError = error;
    reportCleanupFailure();
  }
  if (operationFailed) throw operationError;
  if (cleanupFailed && exitCode === 0) throw cleanupError;
  return exitCode;
}

/** Escalate only our fixture child, but retain a timeout as a cleanup failure. */
export async function stopFixture(fixture, timeoutMs = 5_000) {
  if (fixture.exitCode !== null || fixture.signalCode !== null) return;
  const exited = new Promise((resolve) => fixture.once("exit", resolve));
  const wait = async () => {
    let timer;
    await Promise.race([
      exited,
      new Promise((resolve) => { timer = setTimeout(resolve, timeoutMs); }),
    ]);
    clearTimeout(timer);
  };
  fixture.kill("SIGTERM");
  await wait();
  if (fixture.exitCode !== null || fixture.signalCode !== null) return;
  // A browser nonzero exit must not leave the wrapper alive on a child pipe
  // after a failed graceful shutdown. Do not silently accept forced cleanup.
  fixture.kill("SIGKILL");
  await wait();
  throw new Error("fixture_server_did_not_exit");
}

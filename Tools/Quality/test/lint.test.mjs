import assert from "node:assert/strict";
import { fileURLToPath } from "node:url";
import { resolve } from "node:path";
import test from "node:test";
import { ESLint } from "eslint";

const root = fileURLToPath(new URL("../../..", import.meta.url));
const config = resolve(root, "eslint.config.mjs");

function linter() {
  return new ESLint({ cwd: root, overrideConfigFile: config });
}

test("hosted TypeScript lint rejects unsafe any, suppressed checking and unused locals", async () => {
  const [result] = await linter().lintText(
    "// @ts-nocheck\nexport function unsafe(value: any) { const ignored = 1; return value; }\n",
    { filePath: resolve(root, "HostedService/service/lint-control.ts") },
  );
  const rules = new Set(result.messages.map((message) => message.ruleId));
  assert.ok(rules.has("@typescript-eslint/ban-ts-comment"));
  assert.ok(rules.has("@typescript-eslint/no-explicit-any"));
  assert.ok(rules.has("@typescript-eslint/no-unused-vars"));
});

test("hosted JavaScript lint rejects invalid names and unreachable control flow", async () => {
  const [result] = await linter().lintText(
    "export function invalid() { return missingName; console.log('unreachable'); }\n",
    { filePath: resolve(root, "HostedService/db/lint-control.mjs") },
  );
  assert.ok(result.messages.some((message) => message.ruleId === "no-undef"));
  assert.ok(result.messages.some((message) => message.ruleId === "no-unreachable"));
});

test("safe ports and frontend namespaces pass without executing application code", async () => {
  for (const [file, source] of [
    ["HostedService/service/lint-control.ts", "export function safe(value: unknown) { const result = value; return result; }\n"],
    ["HostedService/web/src/lint-control.ts", "namespace RoomScanWeb { export function safe(value: string): string { return value; } }\n"],
    ["HostedService/db/lint-control.mjs", "export function safe(value) { return value; }\n"],
  ]) {
    const [result] = await linter().lintText(source, { filePath: resolve(root, file) });
    assert.equal(result.errorCount, 0, JSON.stringify(result.messages));
    assert.equal(result.warningCount, 0);
  }
});

test("shared frontend namespace does not hide unused local variables", async () => {
  const [result] = await linter().lintText(
    "namespace RoomScanWeb { export function bad(value: string) { const unused = value; return true; } }\n",
    { filePath: resolve(root, "HostedService/web/src/lint-control.ts") },
  );
  assert.ok(result.messages.some((message) => message.ruleId === "@typescript-eslint/no-unused-vars"));
});

test("privacy-specific policy keeps security guards intact without disabling control-flow checks", async () => {
  const [safe] = await linter().lintText(
    "export function rejectsControls(value) { return /[\\u0000-\\u001f]/u.test(value); }\n",
    { filePath: resolve(root, "HostedService/service/lint-control.mjs") },
  );
  assert.equal(safe.errorCount, 0, JSON.stringify(safe.messages));
  const [unsafe] = await linter().lintText(
    "export function hidesFailure() { try { throw new Error('primary'); } finally { return true; } }\n",
    { filePath: resolve(root, "HostedService/service/lint-control.mjs") },
  );
  assert.ok(unsafe.messages.some((message) => message.ruleId === "no-unsafe-finally"));
});

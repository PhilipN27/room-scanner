import { fileURLToPath } from "node:url";
import { resolve } from "node:path";
import { ESLint } from "eslint";

const root = fileURLToPath(new URL("../../..", import.meta.url));
const eslint = new ESLint({ cwd: root, overrideConfigFile: resolve(root, "eslint.config.mjs") });
const results = await eslint.lintFiles([
  "HostedService/**/*.{ts,mjs,js}",
  "Tools/Quality/**/*.{mjs,js}",
]);
if (results.length === 0) throw new Error("lint_did_not_discover_source_files");
const formatter = await eslint.loadFormatter("stylish");
const output = formatter.format(results);
if (output) process.stdout.write(output);
console.log(`Checked ${results.length} hosted/tooling source files.`);
process.exitCode = results.some((result) => result.errorCount || result.warningCount) ? 1 : 0;

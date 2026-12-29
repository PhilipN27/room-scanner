import js from "@eslint/js";
import globals from "globals";
import ts from "typescript-eslint";

export default [
  {
    // Source/test/config files are checked; emitted code has separate oracles.
    ignores: [
      "**/node_modules/**", "**/dist/**", "**/.test-dist/**",
      "**/cdk.out/**", "**/evidence/**", "**/test-results/**",
      "**/playwright-report/**",
    ],
  },
  {
    files: ["**/*.mjs", "**/*.js", "**/*.ts"],
    languageOptions: {
      ecmaVersion: "latest",
      sourceType: "module",
      globals: globals.node,
    },
    rules: {
      ...js.configs.recommended.rules,
      // Boundary validators deliberately match forbidden control bytes.
      // Secret-bearing references are explicitly cleared after their last use.
      // These are required privacy contracts, not accidental regexes or writes.
      "no-control-regex": "off",
      "no-useless-assignment": "off",
      // Public errors intentionally discard provider/process details. Attaching
      // the original cause can expose credentials when an error is serialized.
      "preserve-caught-error": "off",
      // Deliberately unused injected callbacks/ports are valid; local variables
      // still have to be used.
      "no-unused-vars": ["error", { args: "none", ignoreRestSiblings: true }],
      "eqeqeq": ["error", "always"],
      "no-self-compare": "error",
      "no-unmodified-loop-condition": "error",
    },
  },
  {
    files: ["**/*.ts"],
    languageOptions: { parser: ts.parser },
    plugins: { "@typescript-eslint": ts.plugin },
    rules: {
      // TypeScript handles names, overloads and declaration merging. Its
      // namespace frontend is composed across files, not ES modules.
      "no-undef": "off",
      "no-unused-vars": "off",
      "no-redeclare": "off",
      "@typescript-eslint/no-unused-vars": [
        "error", { args: "none", vars: "local", ignoreRestSiblings: true },
      ],
      "@typescript-eslint/no-explicit-any": "error",
      "@typescript-eslint/no-unsafe-declaration-merging": "error",
      "@typescript-eslint/no-misused-new": "error",
      "@typescript-eslint/ban-ts-comment": "error",
      "@typescript-eslint/no-unused-expressions": "error",
    },
  },
  {
    files: ["HostedService/db/migrate.mjs"],
    rules: {
      // The runner throws cleanup failure only when operationError is absent.
      // Its advisory-lock tests enforce primary-error preservation and eviction.
      "no-unsafe-finally": "off",
    },
  },
  {
    files: ["HostedService/web/src/**/*.ts"],
    rules: {
      // This one shared namespace is consumed by ordered script composition.
      // Keep checking unused declarations inside it.
      "@typescript-eslint/no-unused-vars": [
        "error", { args: "none", varsIgnorePattern: "^RoomScanWeb$", ignoreRestSiblings: true },
      ],
    },
  },
  {
    files: ["HostedService/web/e2e/**/*.mjs"],
    // Playwright callbacks run in both Node and the browser document.
    languageOptions: { globals: { ...globals.node, ...globals.browser } },
  },
];

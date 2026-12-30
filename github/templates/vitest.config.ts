// Starting point for a project's vitest.config.ts. Copy it to the project root,
// install `vitest` and `@vitest/coverage-v8`, and add the script CI calls:
//   "test:coverage": "vitest run --coverage"
import { defineConfig } from "vitest/config";

export default defineConfig({
  test: {
    // Use "jsdom" or "happy-dom" (installed separately) for DOM tests.
    environment: "node",
    // Which files are tests. Tests live next to the code they cover.
    include: ["src/**/*.test.{ts,tsx}"],
    coverage: {
      provider: "v8",
      // text: summary in the terminal and CI log.
      // lcov: coverage/lcov.info, read by the reusable CI's patch coverage gate.
      // html: coverage/index.html, for browsing locally.
      reporter: ["text", "lcov", "html"],
      // What coverage is measured on. Setting this also reports files that no test
      // imports (at 0%), so new untested code can't slip past the patch gate.
      include: ["src/**/*.{ts,tsx}"],
      // Files the gate should not count: tests, generated code, type
      // declarations. Exclude whole files here, each with a reason; coverage-ignore
      // comments are banned by lint.
      exclude: [
        "src/**/*.test.{ts,tsx}",
        "src/**/__tests__/**",
        "src/**/*.d.ts",
      ],
    },
  },
});

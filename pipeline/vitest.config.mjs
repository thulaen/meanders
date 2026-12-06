// REQ: REQ-15-041
// REQ: REQ-15-113
// REQ: REQ-15-120
// REQ: REQ-29-004
// REQ: REQ-33-001
import { defineConfig } from "vitest/config";

export default defineConfig({
  test: {
    environment: "node",
    include: ["tests/**/*.test.ts"],
    coverage: {
      provider: "v8",
      include: ["src/**/*.ts"],
      reportsDirectory: "reports/coverage",
      reporter: ["text", "html", "clover", "json", "json-summary"],
      thresholds: {
        lines: 100,
        branches: 100,
        functions: 100,
        statements: 100,
      },
    },
  },
});

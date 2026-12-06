// Unit tests for Tier 3 commit-diff rule equivalents (check-staged parity).
// REQ: REQ-15-069
// REQ: REQ-33-001

import { expect, test } from "vitest";
import {
  evaluateCommitDiff, extractAddedLines, isContainerConfig, isTestFile,
  lineLimitFor, parsePrivacyBlocklist,
} from "../src/readiness.js";

test("lineLimitFor checks anchored extensions and pipeline/*.ts", () => {
  expect(lineLimitFor("pipeline/src/index.ts")).toBe(400);
  expect(lineLimitFor("PIPELINE/foo.TS")).toBe(400);
  expect(lineLimitFor("sub/pipeline/foo.ts")).toBe(300);
  expect(lineLimitFor("pipeline/foo.ts.bak")).toBe(0);
  expect(lineLimitFor("backend/App.java")).toBe(300);
  expect(lineLimitFor("backend/App.java.txt")).toBe(0);
  expect(lineLimitFor("frontend/App.tsx")).toBe(300);
  expect(lineLimitFor("frontend/util.ts")).toBe(300);
  expect(lineLimitFor("xenforo/Addon.php")).toBe(300);
  expect(lineLimitFor("tools/run.sh")).toBe(400);
  expect(lineLimitFor("tools/run.sh.bak")).toBe(0);
  expect(lineLimitFor("backend/build.gradle.kts")).toBe(400);
  expect(lineLimitFor("backend/V1__init.sql")).toBe(400);
  expect(lineLimitFor("frontend/app.css")).toBe(400);
  expect(lineLimitFor("frontend/a.js")).toBe(400);
  expect(lineLimitFor("backend/a.kt")).toBe(400);
  expect(lineLimitFor("backend/build.gradle")).toBe(400);
  expect(lineLimitFor("docs/spec/01.md")).toBe(0);
});

test("isContainerConfig and isTestFile match anchored and Java paths", () => {
  expect(isContainerConfig("Dockerfile")).toBe(true);
  expect(isContainerConfig("docker/Dockerfile.prod")).toBe(true);
  expect(isContainerConfig("backend/app.Dockerfile")).toBe(true);
  expect(isContainerConfig("backend/app.dockerfile.bak")).toBe(false);
  expect(isContainerConfig("compose/base.yml")).toBe(true);
  expect(isContainerConfig("compose/heavy.yaml")).toBe(true);
  expect(isContainerConfig("x/compose/base.yml")).toBe(false);
  expect(isContainerConfig("compose/base.yml.bak")).toBe(false);
  expect(isContainerConfig("docker-compose.override.yml")).toBe(true);
  expect(isContainerConfig("docker-compose.yaml")).toBe(true);
  expect(isContainerConfig("docker-compose.yml.bak")).toBe(false);
  expect(isContainerConfig("backend/app.yml")).toBe(false);
  expect(isTestFile("src/test/Foo.java")).toBe(true);
  expect(isTestFile("backend/kernel/src/test/java/FooIT.java")).toBe(true);
  expect(isTestFile("test/helper.ts")).toBe(true);
  expect(isTestFile("backend/test/Foo.java")).toBe(true);
  expect(isTestFile("pipeline/tests/a.ts")).toBe(true);
  expect(isTestFile("frontend/a.test.ts")).toBe(true);
  expect(isTestFile("frontend/a.spec.tsx")).toBe(true);
  expect(isTestFile("backend/FooTest.java")).toBe(true);
  expect(isTestFile("backend/FooSpec.java")).toBe(true);
  expect(isTestFile("backend/Latest.java")).toBe(false);
});

test("extractAddedLines and parsePrivacyBlocklist validate inputs", () => {
  const diff = [
    "--- a/foo.ts", "+++ b/foo.ts", "@@ -1 +1,2 @@",
    "-old", "+const a = 1;", " context", "+const b = 2;",
  ].join("\n");
  expect(extractAddedLines(diff)).toEqual(["const a = 1;", "const b = 2;"]);
  expect(parsePrivacyBlocklist("# comment\n\n term1 \n term2\n")).toEqual([
    "term1", "term2"]);
  expect(() => parsePrivacyBlocklist("# only comment\n  \n")).toThrow(
    "empty privacy blocklist");
});

test("evaluateCommitDiff skips reference/ and blocks Python only", () => {
  expect(evaluateCommitDiff([
    { path: "reference/old.py", content: "x = 1\n", addedLines: ["x = 1"] },
    { path: "docs/note.py.md", content: "echo #!python\n", addedLines: [] },
  ])).toEqual([]);
  expect(evaluateCommitDiff([
    { path: "tools/a.py", content: "x = 1\n", addedLines: [] },
    { path: "tools/b.PYW", content: "x = 1\n", addedLines: [] },
    { path: "tools/c.sh", content: "#!/usr/bin/env python3\n", addedLines: [] },
  ])).toEqual([
    "python forbidden: tools/a.py",
    "python forbidden: tools/b.PYW",
    "python forbidden: tools/c.sh",
  ]);
});

test("evaluateCommitDiff enforces line count and 80-char boundaries", () => {
  const ok300 = `${"const a = 1;\n".repeat(300)}`;
  const bad301 = `${"const a = 1;\n".repeat(301)}`;
  const noNl = Array.from({ length: 301 }, () => "x").join("\n");
  expect(evaluateCommitDiff([
    { path: "backend/A.java", content: ok300, addedLines: [] },
    { path: "backend/B.java", content: bad301, addedLines: [] },
    { path: "backend/C.java", content: noNl, addedLines: [] },
    { path: "backend/D.java", content: "a".repeat(80), addedLines: [] },
    { path: "backend/E.java", content: `ok\n${"a".repeat(81)}`,
      addedLines: [] },
  ])).toEqual([
    "line limit 300 exceeded: backend/B.java",
    "line limit 300 exceeded: backend/C.java",
    "line over 80 chars: backend/E.java",
  ]);
});

test("evaluateCommitDiff enforces 40-line C-style functions", () => {
  const pad = (n: number): string[] =>
    Array.from({ length: n }, () => "  // x");
  const okFn = [
    "if (a) {", ...pad(41), "}",
    "  if (a) {", "  } else if (b) {", ...pad(41), "  }",
    "const o = f();\n{", ...pad(41), "}",
    "function f() {", "  /*\n}\n*/", "  const u = 'a/{}';", ...pad(34), "}",
  ].join("\n");
  const badPlain = [
    "function p() { const x = '}'; const t = `}`;", ...pad(39), "}",
  ].join("\n");
  const badTs = [
    "function g(): { a: number } {", ...pad(39), "}",
  ].join("\n");
  const badJava = [
    "void run() throws IOException {", ...pad(39), "}",
  ].join("\n");
  expect(evaluateCommitDiff([
    { path: "src/ok.ts", content: okFn, addedLines: [] },
    { path: "src/plain.ts", content: badPlain, addedLines: [] },
    { path: "src/bad.ts", content: badTs, addedLines: [] },
    { path: "src/Bad.java", content: badJava, addedLines: [] },
    { path: "src/a.ts.txt", content: badPlain, addedLines: [] },
    { path: "docs/a.md", content: badTs, addedLines: [] },
  ])).toEqual([
    "fn-length > 40 lines: src/plain.ts:1",
    "fn-length > 40 lines: src/bad.ts:1",
    "fn-length > 40 lines: src/Bad.java:1",
  ]);
});

test("evaluateCommitDiff enforces 40-line shell functions", () => {
  const shPad = (n: number): string[] =>
    Array.from({ length: n }, () => "  echo x");
  const okSh = [
    "# {", "}", "echo not_fn() {", ...shPad(41), "}",
    "ok_fn() {", "  echo a # }", "  { echo b; }", ...shPad(36), "}",
  ].join("\n");
  const badSh1 = ["function bad_fn {", ...shPad(39), "}"].join("\n");
  const badSh2 = ["  bad_two ( )  {", ...shPad(39), "}"].join("\n");
  expect(evaluateCommitDiff([
    { path: "tools/ok.sh", content: okSh, addedLines: [] },
    { path: "tools/bad1.sh", content: badSh1, addedLines: [] },
    { path: "tools/bad2.sh", content: badSh2, addedLines: [] },
    { path: "tools/a.sh.txt", content: badSh1, addedLines: [] },
    { path: "docs/a.md", content: badSh1, addedLines: [] },
  ])).toEqual([
    "fn-length > 40 lines: tools/bad1.sh:1",
    "fn-length > 40 lines: tools/bad2.sh:1",
  ]);
});

test("evaluateCommitDiff checks OS-drive paths and Gap 234 tmpfs", () => {
  const osBad = "CACHE_DIR" + "=/home/me/c";
  const tmpBad = "TMPDIR" + "=/tmp/me";
  const tmpOk = "CACHE_DIR=/srv/data/cache";
  const nonCache = "FOO=/tmp/me";
  const ctrBare = "  TMPDIR" + "=\"/tmp\"";
  const ctrSub = "TMPDIR" + "='/tmp/sub/dir' TMPDIR" + "=/tmp/ab";
  const ctrBadPrefix = "MY_TMPDIR" + "=/tmp/x";
  const ctrHome = "GRADLE_USER_HOME" + "=/root/.g";
  const ctrBoth = `${ctrBare} ${osBad}`;
  expect(evaluateCommitDiff([
    { path: "tools/ok.sh", content: `${tmpOk}\n${nonCache}`,
      addedLines: [tmpOk, nonCache] },
    { path: "tools/a.sh", content: osBad, addedLines: [osBad] },
    { path: "tools/b.sh", content: tmpBad, addedLines: [tmpBad] },
    { path: "compose/ok.yml", content: `${ctrBare}\n${ctrSub}`,
      addedLines: [ctrBare, ctrSub] },
    { path: "Dockerfile", content: tmpBad, addedLines: [tmpBad] },
    { path: "compose/bad1.yml", content: ctrBadPrefix,
      addedLines: [ctrBadPrefix] },
    { path: "compose/bad2.yml", content: ctrHome, addedLines: [ctrHome] },
    { path: "compose/bad3.yml", content: ctrBoth, addedLines: [ctrBoth] },
  ])).toEqual([
    "os-drive path: tools/a.sh",
    "os-drive path: tools/b.sh",
    "os-drive path: compose/bad1.yml",
    "os-drive path: compose/bad2.yml",
    "os-drive path: compose/bad3.yml",
  ]);
});

test("evaluateCommitDiff checks secrets and anti-cheating rules", () => {
  const key = "BEGIN RSA " + "PRIVATE KEY";
  const aws = "AKIA" + "0123456789ABCDEF";
  const ghp = "ghp_" + "a".repeat(32);
  const dis = "@" + "Disabled";
  const ign = "@" + "Ignore";
  const cs = "// " + "CHECKSTYLE:" + "OFF";
  const ec = "catch (e) " + "{}";
  const supBad = "@" + "SuppressWarnings('all')";
  const supShortAdr = "@" + "SuppressWarnings('x') // ADR-12";
  const supOk1 = "@" + "SuppressWarnings('raw') // ADR-0069";
  const supOk2 = "@" + "SuppressWarnings('raw') //APPROVED:ok";
  const noAtSup = "SuppressWarnings('x')";
  const slp = "Thread" + ".sleep(5)";
  const notSlp = "const a = 'Thread'; const b = '.sleep';";
  const errs = evaluateCommitDiff([
    { path: "docs/a.md", content: "ok", addedLines: [key, aws, ghp] },
    { path: "src/a.java.txt", content: "ok", addedLines: [dis] },
    { path: "src/A.java", content: "ok", addedLines: [dis, ign, cs, ec] },
    { path: "src/BadSup.java", content: "ok",
      addedLines: [supBad, supShortAdr] },
    { path: "src/OkSup.java", content: "ok",
      addedLines: [supOk1, supOk2, noAtSup, slp] },
    { path: "backend/kernel/src/test/java/FooIT.java", content: "ok",
      addedLines: [slp, notSlp] },
  ]);
  expect(errs).toEqual([
    "possible secret: docs/a.md", "possible secret: docs/a.md",
    "possible secret: docs/a.md", "anti-cheating: src/A.java",
    "anti-cheating: src/A.java", "anti-cheating: src/A.java",
    "anti-cheating: src/A.java", "unapproved suppression: src/BadSup.java",
    "unapproved suppression: src/BadSup.java",
    "sleep in test: backend/kernel/src/test/java/FooIT.java",
  ]);
});

test("evaluateCommitDiff detects URL, entity, SVG, punycode privacy", () => {
  const term = "secret-forum.example";
  const fourUrl = "%25252573ecret-forum.example";
  const utf8Url = "caf%c3%a9.example";
  const htmlEnt = "&#115;&#x65;\\x63\\u0072\\u{65}t-forum.example";
  const maxCp = String.fromCodePoint(0x10ffff);
  const badPuny = "xn--999999999999999.example";
  const svgTag = "secret-<span>forum</span>.example";
  const errs = evaluateCommitDiff([
    { path: "a/b", content: "ok", addedLines: [] },
    { path: "docs/plain.md", content: "SECRET-FORUM.EXAMPLE", addedLines: [] },
    { path: "docs/url4.md", content: fourUrl, addedLines: [] },
    { path: "docs/utf8.md", content: utf8Url, addedLines: [] },
    { path: "docs/ent.md", content: htmlEnt, addedLines: [] },
    { path: "docs/maxcp.md", content: "&#x10ffff;", addedLines: [] },
    { path: "docs/svg.md", content: svgTag, addedLines: [] },
    { path: "docs/puny1.md", content: "sub.xn--caf-dma.co", addedLines: [] },
    { path: "docs/puny2.md", content: "xn--caf-dma", addedLines: [] },
    { path: "docs/badpuny.md", content: badPuny, addedLines: [] },
  ], [" ", term, "café.example", "sub.café.co", "café", badPuny, maxCp]);
  expect(errs).toEqual([
    "privacy violation: docs/plain.md", "privacy violation: docs/url4.md",
    "privacy violation: docs/utf8.md", "privacy violation: docs/ent.md",
    "privacy violation: docs/maxcp.md", "privacy violation: docs/svg.md",
    "privacy violation: docs/puny1.md", "privacy violation: docs/puny2.md",
    "privacy violation: docs/badpuny.md",
  ]);
});

test("evaluateCommitDiff detects Base64 privacy and safe boundaries", () => {
  const term = "secret-forum.example";
  const fiveUrl = "%2525252573ecret-forum.example";
  const b64Shift = Buffer.from(`x${term}`, "utf8").toString("base64").slice(1);
  const b64Wrap = `${b64Shift.slice(0, 10)}\n  ${b64Shift.slice(10)}`;
  const b64Url = Buffer.from(`?>?${term}`, "utf8").toString("base64url");
  expect(evaluateCommitDiff([
    { path: "docs/def.md", content: "Stryker was here", addedLines: [] },
  ])).toEqual([]);
  expect(evaluateCommitDiff([
    { path: "docs/ws.md", content: ` &#9999999;ok ${fiveUrl} straße`,
      addedLines: [] },
  ], [" ", "Stryker was here!", term, "strasse"])).toEqual([]);
  expect(evaluateCommitDiff([
    { path: "docs/b64.md", content: b64Wrap, addedLines: [] },
    { path: "docs/b64u.md", content: b64Url, addedLines: [] },
  ], [term])).toEqual([
    "privacy violation: docs/b64.md", "privacy violation: docs/b64u.md",
  ]);
});

test("evaluateCommitDiff treats Java record declarations as types", () => {
  const pad = (n: number): string[] =>
    Array.from({ length: n }, () => "    // x");
  const okRec = [
    "@NullMarked",
    "public/*c*/final/*c*/record  Box <T extends Map<String, List<T>>> (",
    "    @Size(min = 1) String a, T b",
    ") {",
    "    static {", ...pad(41), "    }",
    "    class Box {", ...pad(41), "    }",
    "    public Box x {", ...pad(41), "    }",
    "    public Box { String s = \"\"\"\n}\n\"\"\"; }",
    "    @Override",
    "    public String toString() {", ...pad(38), "    }",
    "}",
  ].join("\n");
  const modRec = [
    "public sealed record S(int a) {", ...pad(41), "}",
    "public non-sealed record NS(int a) {",
    "    record Inner(int b) {", ...pad(41), "    }",
    "}",
    "static { if(a) { synchronized (\n o) {", ...pad(41), "} } }",
    "Runnable r = new  Runnable (\n) {", ...pad(41), "};",
    "foo() bar {", ...pad(41), "}",
  ].join("\n");
  expect(evaluateCommitDiff([
    { path: "src/Box.java", content: okRec, addedLines: [] },
    { path: "src/Mod.java", content: modRec, addedLines: [] },
  ])).toEqual([]);
});

test("evaluateCommitDiff catches long methods and ctors inside records", () => {
  const pad = (n: number): string[] =>
    Array.from({ length: n }, () => "    // x");
  const bigMethod = [
    "public record RecM(String v) {",
    "    public String big(\n        int a) {", ...pad(38), "    }",
    "}",
  ].join("\n");
  const bigCompact = [
    "public record RecC(String v) implements Serializable {",
    "    private static final int X = 1;",
    "    RecC { /*\n}\n*/", ...pad(37), "    }",
    "}",
  ].join("\n");
  const bigAnnCompact = [
    "public record RecA(String v) {",
    "    @Deprecated",
    "    @Ann(\n        x = 1,\n        y = 2)",
    "    public RecA {", ...pad(39), "    }",
    "}",
  ].join("\n");
  const bigNested = [
    "public record Outer(int a) {",
    "    record Inner(int b) {",
    "        protected Inner {", ...pad(39), "        }",
    "    }",
    "}",
  ].join("\n");
  expect(evaluateCommitDiff([
    { path: "src/RecM.java", content: bigMethod, addedLines: [] },
    { path: "src/RecC.java", content: bigCompact, addedLines: [] },
    { path: "src/RecA.java", content: bigAnnCompact, addedLines: [] },
    { path: "src/Outer.java", content: bigNested, addedLines: [] },
  ])).toEqual([
    "fn-length > 40 lines: src/RecM.java:2",
    "fn-length > 40 lines: src/RecC.java:3",
    "fn-length > 40 lines: src/RecA.java:6",
    "fn-length > 40 lines: src/Outer.java:3",
  ]);
});

test("evaluateCommitDiff handles record-named fns and nested TS types", () => {
  const pad = (n: number): string[] =>
    Array.from({ length: n }, () => "  // x");
  const recNamed = [
    ") class C { void record(String record) {", ...pad(39), "} }",
  ].join("\n");
  const leadCmt = ["// c", "function q() {", ...pad(39), "}"].join("\n");
  const tsNested = [
    "function h() :Foo | { a: { b: number } } {", ...pad(39), "}",
  ].join("\n");
  const tsTight = [
    "function j():{ a: number } {", ...pad(39), "}",
  ].join("\n");
  const tsArrow = [
    "if (a) return () => {", ...pad(39), "};",
    "new Foo() => {", ...pad(39), "};",
  ].join("\n");
  const bigCtor = [
    "public record RecK(int x) {",
    "    public RecK(int x) {", ...pad(39), "    }",
    "}",
  ].join("\n");
  expect(evaluateCommitDiff([
    { path: "src/RecNamed.java", content: recNamed, addedLines: [] },
    { path: "src/lead.ts", content: leadCmt, addedLines: [] },
    { path: "src/nested.ts", content: tsNested, addedLines: [] },
    { path: "src/tight.ts", content: tsTight, addedLines: [] },
    { path: "src/arrow.ts", content: tsArrow, addedLines: [] },
    { path: "src/RecK.java", content: bigCtor, addedLines: [] },
  ])).toEqual([
    "fn-length > 40 lines: src/RecNamed.java:1",
    "fn-length > 40 lines: src/lead.ts:2",
    "fn-length > 40 lines: src/nested.ts:1",
    "fn-length > 40 lines: src/tight.ts:1",
    "fn-length > 40 lines: src/arrow.ts:1",
    "fn-length > 40 lines: src/arrow.ts:42",
    "fn-length > 40 lines: src/RecK.java:2",
  ]);
});

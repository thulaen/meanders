// Edge regression tests for Java records, TS return types, and PHP parity.
// REQ: REQ-15-069
// REQ: REQ-33-001

import { expect, test } from "vitest";
import { evaluateCommitDiff } from "../src/readiness.js";

const pad = (n: number): string[] => Array.from({ length: n }, () => "  // x");

test("evaluateCommitDiff catches TS object return types with ; and =>", () => {
  const semi = [
    "function classify(): { fn: boolean; rec?: string } {",
    ...pad(39), "}",
  ].join("\n");
  const prom = [
    "export async function load(): Promise<{ a: number; b: string }> {",
    ...pad(39), "}",
  ].join("\n");
  const unionFn = [
    "function f(): { cb: () => void } | { c: boolean } {",
    ...pad(39), "}",
  ].join("\n");
  const ro = [
    "function r(): readonly { a: number }[] {", ...pad(39), "}",
  ].join("\n");
  const tup = [
    "function t(): [{ a: number }, string] {", ...pad(39), "}",
  ].join("\n");
  const pred = [
    "function isRec(x: unknown): x is { a: number } {", ...pad(39), "}",
  ].join("\n");
  expect(evaluateCommitDiff([
    { path: "src/semi.ts", content: semi, addedLines: [] },
    { path: "src/prom.ts", content: prom, addedLines: [] },
    { path: "src/union.ts", content: unionFn, addedLines: [] },
    { path: "src/ro.ts", content: ro, addedLines: [] },
    { path: "src/tup.ts", content: tup, addedLines: [] },
    { path: "src/pred.ts", content: pred, addedLines: [] },
  ])).toEqual([
    "fn-length > 40 lines: src/semi.ts:1",
    "fn-length > 40 lines: src/prom.ts:1",
    "fn-length > 40 lines: src/union.ts:1",
    "fn-length > 40 lines: src/ro.ts:1",
    "fn-length > 40 lines: src/tup.ts:1",
    "fn-length > 40 lines: src/pred.ts:1",
  ]);
});

test("evaluateCommitDiff handles ternaries, case blocks, and ASI", () => {
  const tern = [
    "const x = cond ? getA() : {",
    "  bigMethod() {", ...pad(39), "  }",
    "};",
  ].join("\n");
  const tsCase = [
    "switch (v) { case getA(): {",
    "  bigInCase() {", ...pad(39), "  }",
    "} }",
  ].join("\n");
  const javaCase = [
    "switch (o) {",
    "  case Point(int x): {",
    "    record R(int a) {",
    "      R {", ...pad(39), "      }",
    "    }",
    "  }",
    "}",
  ].join("\n");
  const asiOk = [
    "class Foo {", "  a = 1", "  b = 2", "  c = 3",
    "  ok() {", ...pad(38), "  }",
    "}",
  ].join("\n");
  expect(evaluateCommitDiff([
    { path: "src/tern.ts", content: tern, addedLines: [] },
    { path: "src/case.ts", content: tsCase, addedLines: [] },
    { path: "src/Case.java", content: javaCase, addedLines: [] },
    { path: "src/asi.ts", content: asiOk, addedLines: [] },
  ])).toEqual([
    "fn-length > 40 lines: src/tern.ts:2",
    "fn-length > 40 lines: src/case.ts:2",
    "fn-length > 40 lines: src/Case.java:4",
  ]);
});

test("evaluateCommitDiff handles @record, generic @Ann, and anon maps", () => {
  const tsDec = [
    "class M {", "  @record", "  handle(x: number) {", ...pad(39), "  }", "}",
  ].join("\n");
  const javaDec = [
    "class M {", "  @record", "  void handle(int x) {", ...pad(39), "  }", "}",
  ].join("\n");
  const recTpOk = [
    "public record Bounded<@Size(max = 10) T>(T v) {",
    "  public Bounded { String s = \"\"\"\n  \\\"\"\" }\n  \"\"\"; }",
    ...pad(41), "}",
  ].join("\n");
  const recTpBad = [
    "public record Bounded<@Size(max = 10) T>(T v) {",
    "  public@Ann (x = 1)Bounded {", ...pad(39), "  }",
    "}",
  ].join("\n");
  const sameLine = [
    "record Same(int x) { Same {", ...pad(39), "} }",
  ].join("\n");
  const anonGen = [
    "class A {",
    "  Object o = x -> new HashMap<String, List<Integer>>() {",
    ...pad(41), "  };",
    "}",
  ].join("\n");
  expect(evaluateCommitDiff([
    { path: "src/dec.ts", content: tsDec, addedLines: [] },
    { path: "src/Dec.java", content: javaDec, addedLines: [] },
    { path: "src/RecTpOk.java", content: recTpOk, addedLines: [] },
    { path: "src/RecTpBad.java", content: recTpBad, addedLines: [] },
    { path: "src/Same.java", content: sameLine, addedLines: [] },
    { path: "src/Anon.java", content: anonGen, addedLines: [] },
  ])).toEqual([
    "fn-length > 40 lines: src/dec.ts:3",
    "fn-length > 40 lines: src/Dec.java:3",
    "fn-length > 40 lines: src/RecTpBad.java:2",
    "fn-length > 40 lines: src/Same.java:1",
  ]);
});

test("evaluateCommitDiff isolates TS, Java, and PHP scanner rules", () => {
  const phpOk = [
    "<?php",
    "foreach ($xs as $x) {", ...pad(41), "}",
    "if ($a) { } elseif ($b) {", ...pad(41), "}",
    "$r = match ($v) {", ...pad(41), "};",
  ].join("\n");
  const phpBad = [
    "<?php",
    "function big() {", "  # }", ...pad(38), "}",
  ].join("\n");
  const phpAlt = [
    "<?php",
    "if ($a): {", "  function bigAlt() {", ...pad(39), "  }", "} endif;",
  ].join("\n");
  const tsPriv = [
    "class Priv { #x() {", ...pad(39), "} }",
  ].join("\n");
  const tsStore = [
    "class Store {", "  x = record", "  foo() {", ...pad(39), "  }", "}",
  ].join("\n");
  const tsSemi = [
    "function f(): { a: number; b: string } {", ...pad(39), "}",
  ].join("\n");
  expect(evaluateCommitDiff([
    { path: "xenforo/ok.php", content: phpOk, addedLines: [] },
    { path: "xenforo/bad.php", content: phpBad, addedLines: [] },
    { path: "xenforo/alt.php", content: phpAlt, addedLines: [] },
    { path: "src/priv.ts", content: tsPriv, addedLines: [] },
    { path: "src/store.ts", content: tsStore, addedLines: [] },
    { path: "src/a.java.ts", content: tsSemi, addedLines: [] },
    { path: "src/a.php.ts", content: tsSemi, addedLines: [] },
  ])).toEqual([
    "fn-length > 40 lines: xenforo/bad.php:2",
    "fn-length > 40 lines: xenforo/alt.php:3",
    "fn-length > 40 lines: src/priv.ts:1",
    "fn-length > 40 lines: src/store.ts:3",
    "fn-length > 40 lines: src/a.java.ts:1",
    "fn-length > 40 lines: src/a.php.ts:1",
  ]);
});

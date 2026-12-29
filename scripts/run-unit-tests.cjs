#!/usr/bin/env node
// Runs products/default/src/test in plain Node, for logic with no system APIs.
// `hvigorw test` needs DevEco's previewer, which is not always available.
// Usage: node scripts/run-unit-tests.cjs [path/to/typescript.js]
const fs = require('fs');
const os = require('os');
const path = require('path');

const tsPath = process.argv[2] || path.join(os.homedir(),
  'Downloads/Huawei/command-line-tools/hvigor/hvigor-ohos-plugin/node_modules/typescript/lib/typescript.js');
const ts = require(tsPath);
const src = path.join(__dirname, '..', 'products', 'default', 'src');

let pass = 0;
let fail = 0;
const check = (ok, message) => {
  if (!ok) {
    throw new Error(message);
  }
};
const hypium = {
  describe: (name, body) => {
    console.log(name);
    body();
  },
  it: (name, _filter, body) => {
    try {
      body();
      pass++;
      console.log('  ok   ' + name);
    } catch (e) {
      fail++;
      console.log('  FAIL ' + name + ': ' + e.message);
    }
  },
  expect: (actual) => ({
    assertEqual: (expected) => check(actual === expected,
      `${JSON.stringify(actual)} != ${JSON.stringify(expected)}`),
    assertContain: (part) => check(actual.includes(part), `${actual} does not contain ${part}`)
  })
};

const cache = new Map();
function load(file) {
  if (cache.has(file)) {
    return cache.get(file).exports;
  }
  const module = { exports: {} };
  cache.set(file, module);
  const js = ts.transpileModule(fs.readFileSync(file, 'utf8'),
    { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 } }).outputText;
  const requireHere = (name) => {
    if (name === '@ohos/hypium') {
      return hypium;
    }
    if (!name.startsWith('.')) {
      throw new Error(`${file} imports ${name}, which only exists on the device`);
    }
    return load(path.resolve(path.dirname(file), name) + '.ets');
  };
  new Function('require', 'module', 'exports', js)(requireHere, module, module.exports);
  return module.exports;
}

load(path.join(src, 'test', 'LocalUnit.test.ets')).default();
console.log(`${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);

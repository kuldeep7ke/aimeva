// Minimal-DOM tests for extension/js/models.js (selection rendering).
// Catches wiring bugs like forceReselect reading an id that was never stored.
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import vm from "node:vm";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const modelsScript = readFileSync(path.join(__dirname, "..", "extension", "js", "models.js"), "utf8");

function makeEl(tag) {
  const el = {
    tagName: tag,
    children: [],
    _innerHTML: "",
    className: "",
    textContent: "",
    style: {},
    title: "",
    __modelId: undefined,
    __handlers: {},
    get innerHTML() { return this._innerHTML; },
    set innerHTML(v) { this._innerHTML = String(v); this.children = []; },
    appendChild(c) { this.children.push(c); return c; },
    addEventListener(ev, fn) { this.__handlers[ev] = fn; },
    click() { if (this.__handlers.click) this.__handlers.click(); }
  };
  el.classList = {
    toggle(cls, force) {
      const parts = new Set(String(el.className).split(/\s+/).filter(Boolean));
      if (force === undefined) {
        if (parts.has(cls)) parts.delete(cls); else parts.add(cls);
      } else if (force) parts.add(cls); else parts.delete(cls);
      el.className = [...parts].join(" ");
    },
    contains(cls) { return String(el.className).split(/\s+/).includes(cls); }
  };
  return el;
}

const FAKE_MODELS = {
  curated: [
    { id: "ollama:qwen3:4b", name: "Qwen3 4B", capabilities: ["chat"] },
    { id: "ollama:qwen3-vl:2b", name: "Qwen3-VL 2B", capabilities: ["vision", "chat"] }
  ],
  ollama: [{ id: "ollama:llama3.2:3b", name: "llama3.2:3b", capabilities: ["chat"] }],
  opencode: []
};

function makeModels() {
  const fakeWindow = {
    AIMEVA: { worker: { models: () => Promise.resolve(FAKE_MODELS) } }
  };
  const context = vm.createContext({
    window: fakeWindow,
    document: { createElement: (t) => makeEl(t) }
  });
  vm.runInContext(modelsScript, context, { filename: "models.js" });
  return fakeWindow.AIMEVA.models;
}

function selectedCards(grid) {
  return grid.children.filter((c) => c.classList.contains("selected"));
}

test("initial render marks the default (first curated) card", async () => {
  const models = makeModels();
  await models.load();
  const grid = makeEl("div");
  models.renderInto(grid);
  assert.equal(grid.children.length, 3);
  const sel = selectedCards(grid);
  assert.equal(sel.length, 1);
  assert.equal(sel[0].__modelId, "ollama:qwen3:4b");
});

test("REGRESSION: clicking a card keeps exactly that card highlighted", async () => {
  const models = makeModels();
  await models.load();
  const grid = makeEl("div");
  models.renderInto(grid);
  const target = grid.children.find((c) => c.__modelId === "ollama:qwen3-vl:2b");
  assert.ok(target, "vision card rendered");
  target.click();
  assert.equal(models.selected().id, "ollama:qwen3-vl:2b");
  const sel = selectedCards(grid);
  assert.equal(sel.length, 1, "exactly one card stays highlighted, got " + sel.length);
  assert.equal(sel[0].__modelId, "ollama:qwen3-vl:2b");
});

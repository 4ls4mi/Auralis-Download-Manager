// The popup's Downloads list (auralis-extension/downloads.js) with a fake DOM, clock and messages.
// Run with node --test .github/scripts/test_auralis_extension_downloads.mjs.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import vm from "node:vm";

const extension = new URL("../../auralis-extension/", import.meta.url);
const read = (name) => readFileSync(new URL(name, extension), "utf8");
const html = read("popup.html");

class Element {
  children = [];
  events = {};
  classList = new Set();
  constructor() {
    this.classList.remove = (name) => this.classList.delete(name);
    this.classList.toggle = (name, on) => on ? this.classList.add(name) : this.classList.delete(name);
  }
  append(...items) { for (const el of items) this.insertBefore(el, null); }
  insertBefore(el, next) {
    el.remove();
    this.children.splice(next ? this.children.indexOf(next) : this.children.length, 0, el);
    el.parent = this;
  }
  remove() {
    if (this.parent) this.parent.children.splice(this.parent.children.indexOf(this), 1);
    this.parent = null;
  }
  setAttribute(key, value) { this[key] = value; }
  getAttribute(key) { return this[key]; }
  removeAttribute(key) { delete this[key]; }
  addEventListener(event, fn) { this.events[event] = fn; }
  click() { if (!this.disabled) this.events.click(); }
  showModal() { this.open = true; }
  close() { this.open = false; }
  set innerHTML(_) { throw new Error("untrusted markup"); }
}

function popup({ open = "1" } = {}) {
  const document = new Element();
  document.createElement = () => new Element();
  const ids = [...html.matchAll(/id="(transfer[^"]*)"/g)].map(([, id]) => id);
  const elements = new Map(ids.map((id) => [id, new Element()]));
  const $ = (id) => elements.get(id);
  const saved = new Map(open === null ? [] : [["auralis-downloads-open", open]]);
  let now = 50000, nextId = 0;
  const timers = new Map(), messages = [], pending = [];
  const ask = (m) => new Promise((resolve) => { messages.push({ ...m }); pending.push(resolve); });
  const tick = () => new Promise((resolve) => setImmediate(resolve));
  const page = {
    $, document, messages, pending,
    // The fake `t` shows the key and what it was given, so the test reads which text was chosen.
    text: (id) => $(id).textContent,
    async reply(data, index = 0) { pending.splice(index, 1)[0](data); await tick(); await tick(); },
    advance(ms) {
      now += ms;
      for (const [id, timer] of [...timers]) if (timer.at <= now && timers.delete(id)) timer.fn();
    },
    row: (i) => {
      const li = $("transfer-list").children[i];
      const [file, bar, info] = li.children;
      const [detail, buttons] = info.children;
      const [button, remove] = buttons.children;
      return { li, file, bar, detail, button, remove };
    },
    saved,
  };
  vm.runInNewContext(read("downloads.js"), {
    $, document, ask, lang: "en", Intl,
    t: (key, ...subs) => subs.length ? `${key}(${subs.join("|")})` : key,
    localStorage: { getItem: (k) => saved.get(k) ?? null, setItem: (k, v) => saved.set(k, v) },
    Date: { now: () => now },
    setTimeout(fn, ms) { timers.set(++nextId, { fn, at: now + ms }); return nextId; },
    clearTimeout(id) { timers.delete(id); },
  });
  return page;
}

const snapshot = (...rows) => ({ ok: true, rows, omitted: 0 });
const a = { id: "18446744073709551615", file: "<img onerror=bad>", status: "Downloading", action: "pause",
  delete: false, downloaded: 25, size: 100 };
const b = { ...a, id: "7", file: "other.mp3", status: "Stopped", action: "resume", delete: true, size: null };

test("the popup loads the list after popup.js, and every text it shows is translated", () => {
  assert.ok(html.indexOf('src="popup.js"') < html.indexOf('src="downloads.js"'));
  const english = JSON.parse(read("_locales/en/messages.json"));
  const used = new Set([...read("downloads.js").matchAll(/"(downloads_[a-z_]+)"/g)].map(([, key]) => key));
  for (const [, key] of html.matchAll(/data-i18n(?:-label)?="(downloads_[a-z_]+)"/g)) used.add(key);
  assert.ok(used.size > 30);
  for (const key of used) assert.ok(english[key]?.message, key);
  // No English text written into the list's markup or script.
  const section = html.slice(html.indexOf('<details id="transfers"'), html.indexOf("</details>"));
  assert.doesNotMatch(section.replace(/<[^>]*>/g, ""), /[A-Za-z]/);
});

test("a closed list asks nothing; opening it reads, and the choice is kept", async () => {
  const page = popup({ open: null });
  assert.equal(page.$("transfers").open, false);
  assert.equal(page.messages.length, 0);
  page.$("transfers").open = true;
  page.$("transfers").events.toggle();
  assert.deepEqual(page.messages, [{ type: "downloads-list", completed: false }]);
  assert.equal(page.saved.get("auralis-downloads-open"), "1");
  await page.reply(snapshot());
  page.$("transfers").open = false;
  page.$("transfers").events.toggle();
  page.advance(30000);
  assert.equal(page.pending.length, 0);
  assert.equal(page.saved.get("auralis-downloads-open"), "0");
});

test("rows, progress, the app's controls and the races between them", async () => {
  const page = popup();
  const { $, messages, pending } = page;
  const state = $("transfer-state");
  assert.deepEqual(messages, [{ type: "downloads-list", completed: false }]);
  await page.reply({ ok: false, why: "not-running" });
  assert.match(state.textContent, /downloads_not_running/);
  assert.ok(state.classList.has("bad"));
  $("transfer-refresh").click();
  await page.reply(snapshot());
  assert.equal($("transfer-list").hidden, true);
  assert.equal(state.textContent, "downloads_none_active");
  $("transfer-refresh").click();
  await page.reply(snapshot(a, b));
  const first = page.row(0);
  assert.equal(first.file.textContent, a.file);
  assert.equal(first.bar.value, 25);
  assert.match(first.detail.textContent, /^downloads_status_downloading · downloads_progress\(25%\|25B\|100B\)$/);
  assert.equal(page.row(1).bar.value, undefined);
  assert.match(page.row(1).detail.textContent, /downloads_progress_unknown\(25B\)/);
  assert.equal(first.button.textContent, "downloads_stop");
  assert.equal(first.remove.hidden, true, "a running download is stopped before it is deleted");
  assert.equal(page.row(1).button.textContent, "downloads_resume");
  assert.equal(page.row(1).remove.hidden, false);
  assert.equal($("transfer-count").textContent, "2");
  assert.match($("transfer-note").textContent, /downloads_stop_note/);

  // A poll reorders and updates the same rows.
  page.advance(3000);
  await page.reply(snapshot(b, { ...a, downloaded: 50 }));
  assert.equal(page.row(1).li, first.li);
  assert.equal(first.bar.value, 50);

  // A click while a poll is out: the old answer can't bring back what the click changed.
  page.advance(3000);
  page.row(1).button.click();
  page.row(1).button.click();
  assert.equal(pending.length, 2);
  assert.deepEqual(messages.at(-1), { type: "downloads-control", id: a.id, action: "pause" });
  await page.reply({ ok: true }, 1);
  await page.reply(snapshot(b), 1);
  await page.reply(snapshot(a));
  assert.equal($("transfer-list").children.length, 1);
  assert.equal(page.row(0).button.textContent, "downloads_resume");

  // Delete is asked first, saying the partial data goes, and nothing is sent until confirmed.
  page.row(0).remove.click();
  assert.equal($("transfer-confirm").open, true);
  assert.equal($("transfer-question").textContent, "downloads_delete_question");
  assert.equal($("transfer-warning").textContent, "downloads_delete_partial_warning");
  assert.equal($("transfer-filename").textContent, b.file);
  $("transfer-keep").click();
  assert.equal(pending.length, 0);
  page.row(0).remove.click();
  $("transfer-go").click();
  assert.deepEqual(messages.at(-1), { type: "downloads-control", id: b.id, action: "delete", confirmed: true });
  assert.equal(state.textContent, "downloads_waiting");
  assert.equal(page.row(0).button.disabled, true);
  await page.reply({ ok: false, stale: true });
  await page.reply(snapshot(b));
  assert.match(state.textContent, /downloads_changed/);

  // Old progress turns the buttons off until a new answer.
  page.advance(10000);
  assert.equal(page.row(0).button.disabled, true);
  assert.equal(page.row(0).remove.disabled, true);
  assert.match(state.textContent, /downloads_out_of_date downloads_last_known/);
  await page.reply(snapshot(b));
  assert.equal(page.row(0).button.disabled, false);

  // The confirmation closes, and does nothing, once its row is gone.
  page.row(0).remove.click();
  page.advance(3000);
  await page.reply(snapshot({ ...b, delete: false }));
  assert.equal($("transfer-confirm").open, false);
  $("transfer-go").click();
  assert.equal(pending.length, 0);

  // A hidden popup reads nothing, and its rows are out of date.
  page.document.hidden = true;
  page.document.events.visibilitychange();
  assert.equal(page.row(0).button.disabled, true);
  page.advance(30000);
  assert.equal(pending.length, 0);
  page.document.hidden = false;
  page.document.events.visibilitychange();
  await page.reply({ ...snapshot({ ...a, status: "Error", action: "retry", delete: true },
    { ...b, status: "Queued", action: "start" }), omitted: 5 });
  assert.match($("transfer-note").textContent, /downloads_more\(5\)/);
  assert.equal($("transfer-count").textContent, "7");
  assert.equal(page.row(0).button.textContent, "downloads_retry");
  assert.ok(page.row(0).detail.classList.has("failed"));
  assert.equal(page.row(1).button.textContent, "downloads_start");
  page.row(0).button.click();
  await page.reply({ ok: false });
  await page.reply(snapshot({ ...b, action: null }));
  assert.match(state.textContent, /downloads_not_confirmed/);
  assert.equal(page.row(0).button.hidden, true);
  assert.equal(messages.some((m) => ["remove", "cancel"].includes(m.action)), false);
});

test("the Completed tab: Remove keeps the file, Delete takes it, each asked first", async () => {
  const page = popup();
  const { $, messages, pending } = page;
  await page.reply(snapshot(a));
  $("transfer-done").click();
  assert.equal($("transfer-done")["aria-pressed"], "true");
  assert.equal($("transfer-active")["aria-pressed"], "false");
  assert.deepEqual(messages.at(-1), { type: "downloads-list", completed: true });
  assert.equal($("transfer-list").children.length, 0, "the other tab's rows go at once");
  const done = { ...a, status: "Complete", action: "removeFromList", delete: true, size: 2048 };
  await page.reply(snapshot(done));
  assert.equal(page.row(0).button.textContent, "downloads_remove");
  assert.equal(page.row(0).bar.hidden, true);
  assert.equal(page.row(0).detail.textContent, "downloads_status_complete · 2\u00a0kB");
  page.row(0).button.click();
  assert.equal($("transfer-question").textContent, "downloads_remove_question");
  assert.equal($("transfer-warning").textContent, "downloads_remove_warning");
  assert.equal($("transfer-go").classList.has("danger"), false);
  $("transfer-go").click();
  assert.deepEqual(messages.at(-1), { type: "downloads-control", id: done.id, action: "removeFromList", confirmed: true });
  await page.reply({ ok: true });
  await page.reply(snapshot(done));
  page.row(0).remove.click();
  assert.equal($("transfer-warning").textContent, "downloads_delete_warning");
  assert.equal($("transfer-go").classList.has("danger"), true);
  $("transfer-go").click();
  assert.deepEqual(messages.at(-1), { type: "downloads-control", id: done.id, action: "delete", confirmed: true });
  await page.reply({ ok: true });
  await page.reply(snapshot());
  assert.equal($("transfer-state").textContent, "downloads_none_completed");
  assert.equal(pending.length, 0);
});

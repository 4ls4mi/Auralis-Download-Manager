// The popup's Downloads list: what the running app is downloading or has waiting, and what it
// finished, each with the app's own controls (Stop, Resume, Start, Retry, Remove, Delete). It reads
// only while the list is open and the popup shown, and keeps no names or ids in the extension's
// storage. background.js asks the local helper; the app checks every action again. Uses popup.js's
// `t`, `$`, `ask` and `lang`.
(() => {
  const panel = $("transfers");
  const list = $("transfer-list");
  const count = $("transfer-count");
  const state = $("transfer-state");
  const note = $("transfer-note");
  const refresh = $("transfer-refresh");
  const tabs = { false: $("transfer-active"), true: $("transfer-done") };
  const confirm = $("transfer-confirm");
  const go = $("transfer-go");
  const OPEN = "auralis-downloads-open";
  const statusText = {
    Downloading: "downloads_status_downloading", Queued: "downloads_status_queued",
    Stopped: "downloads_status_stopped", Error: "downloads_status_error", Complete: "downloads_status_complete",
  };
  const actionText = {
    pause: "downloads_stop", resume: "downloads_resume", start: "downloads_start", retry: "downloads_retry",
    removeFromList: "downloads_remove",
  };
  // Progress older than this turns the buttons off until the next answer.
  const maxAge = 10000;
  const views = new Map();
  let completed = false, asking = null, shownOpen = false;
  let poll, expires, version = 0, lastRead = 0, pending = false;

  function bytes(n) {
    const units = ["byte", "kilobyte", "megabyte", "gigabyte", "terabyte"];
    let i = 0;
    while (n >= 1024 && i < units.length - 1) { n /= 1024; i++; }
    // "B" rather than "byte" for the few files that small; a size never breaks across lines.
    return new Intl.NumberFormat(lang, {
      style: "unit", unit: units[i], unitDisplay: i ? "short" : "narrow", maximumFractionDigits: i && n < 10 ? 1 : 0,
    }).format(n).replace(/ /g, "\u00a0");
  }
  const percent = (n) => new Intl.NumberFormat(lang, { style: "percent" }).format(n / 100);

  function say(text, problem = false) {
    state.textContent = text;
    state.hidden = !text;
    state.classList.toggle("bad", problem);
  }

  function buttons(disabled) {
    for (const view of views.values()) {
      view.button.disabled = disabled || !view.action;
      view.remove.disabled = disabled || !view.delete;
    }
  }

  // What is shown may no longer be so: keep it, greyed, with its buttons off.
  function stale(reason) {
    if (confirm.open) confirm.close();
    lastRead = 0;
    clearTimeout(expires);
    list.classList.add("stale");
    buttons(true);
    say([reason, views.size ? t("downloads_last_known") : ""].filter(Boolean).join(" "), true);
  }

  function makeView(id) {
    const li = document.createElement("li");
    const file = document.createElement("bdi");
    const bar = document.createElement("progress");
    const info = document.createElement("div");
    const detail = document.createElement("span");
    const actions = document.createElement("span");
    const button = document.createElement("button");
    const remove = document.createElement("button");
    button.type = remove.type = "button";
    remove.className = "danger";
    info.className = "transfer-info";
    actions.className = "transfer-buttons";
    actions.append(button, remove);
    info.append(detail, actions);
    li.append(file, bar, info);
    const view = { li, file, bar, detail, button, remove, action: null, delete: false, status: "" };
    button.addEventListener("click", () => {
      if (views.get(id) !== view || !view.action || button.disabled) return;
      if (view.action === "removeFromList") confirmAction(id, view, "removeFromList");
      else void control(id, view.action);
    });
    remove.addEventListener("click", () => {
      if (views.get(id) === view && view.delete && !remove.disabled) confirmAction(id, view, "delete");
    });
    return view;
  }

  // Remove and Delete are asked first, saying what stays and what goes.
  function confirmAction(id, view, action) {
    const deleting = action === "delete";
    asking = { id, name: view.file.textContent, action };
    $("transfer-question").textContent = t(deleting ? "downloads_delete_question" : "downloads_remove_question");
    $("transfer-filename").textContent = asking.name;
    $("transfer-warning").textContent = t(!deleting ? "downloads_remove_warning"
      : view.status === "Complete" ? "downloads_delete_warning" : "downloads_delete_partial_warning");
    go.textContent = t(deleting ? "downloads_delete_confirm" : "downloads_remove_confirm");
    go.classList.toggle("danger", deleting);
    confirm.showModal();
  }

  // The row asked about is still there, by the same name, and still allows it.
  function canConfirm() {
    const view = asking && views.get(asking.id);
    if (!view || view.file.textContent !== asking.name) return false;
    if (asking.action === "delete") return view.delete && !view.remove.disabled;
    return completed && view.action === "removeFromList" && !view.button.disabled;
  }

  function render(rows, omitted) {
    const ids = new Set(rows.map((row) => row.id));
    for (const [id, view] of views) {
      if (!ids.has(id)) { view.li.remove(); views.delete(id); }
    }
    list.classList.remove("stale");
    list.hidden = !rows.length;
    count.textContent = rows.length + omitted ? new Intl.NumberFormat(lang).format(rows.length + omitted) : "";
    rows.forEach((row, index) => {
      const { id, file, status, action, downloaded, size } = row;
      const view = views.get(id) || makeView(id);
      views.set(id, view);
      if (list.children[index] !== view.li) list.insertBefore(view.li, list.children[index] || null);
      const name = file || t("downloads_unnamed", id);
      view.file.title = view.file.textContent = name;
      view.bar.setAttribute("aria-label", name);
      view.bar.max = 100;
      const done = completed ? 100 : size > 0 ? Math.min(100, Math.floor(downloaded * 100 / size)) : null;
      if (done === null) view.bar.removeAttribute("value");
      else view.bar.value = done;
      view.bar.hidden = completed || (done === null && status !== "Downloading");
      const progress = completed ? bytes(size ?? downloaded)
        : done !== null ? t("downloads_progress", percent(done), bytes(downloaded), bytes(size))
          : downloaded ? t("downloads_progress_unknown", bytes(downloaded)) : "";
      view.detail.textContent = [t(statusText[status]), progress].filter(Boolean).join(" · ");
      view.detail.title = view.detail.textContent;
      view.detail.classList.toggle("failed", status === "Error");
      view.status = status;
      view.action = action;
      view.delete = row.delete;
      view.button.hidden = !action;
      view.button.textContent = action ? t(actionText[action]) : "";
      view.button.setAttribute("aria-label", view.button.textContent + " " + name);
      view.remove.hidden = !row.delete;
      view.remove.textContent = t("downloads_delete");
      view.remove.setAttribute("aria-label", t("downloads_delete") + " " + name);
    });
    buttons(false);
    if (confirm.open && !canConfirm()) confirm.close();
    const notes = [];
    if (rows.some((r) => r.action === "pause")) notes.push(t("downloads_stop_note"));
    if (omitted) notes.push(t("downloads_more", new Intl.NumberFormat(lang).format(omitted)));
    note.textContent = notes.join(" ");
    note.hidden = !notes.length;
  }

  async function read(notice = "") {
    if (pending || document.hidden || !panel.open) return;
    const ticket = ++version;
    clearTimeout(poll);
    refresh.disabled = true;
    const result = await ask({ type: "downloads-list", completed });
    if (ticket !== version) return;
    refresh.disabled = false;
    if (!result?.ok) {
      const reason = result?.why === "not-running" ? t("downloads_not_running")
        : result?.why === "no-host" ? t("downloads_no_helper") : t("downloads_unreadable");
      stale([notice, reason].filter(Boolean).join(" "));
    } else {
      lastRead = Date.now();
      clearTimeout(expires);
      expires = setTimeout(() => stale(t("downloads_out_of_date")), maxAge);
      render(result.rows, result.omitted);
      const empty = t(completed ? "downloads_none_completed" : "downloads_none_active");
      say(notice || (result.rows.length ? "" : empty), Boolean(notice));
    }
    poll = setTimeout(() => void read(), result?.ok && result.rows.length ? 3000 : 8000);
  }

  async function control(id, action) {
    if (pending || document.hidden) return;
    if (!lastRead || Date.now() - lastRead >= maxAge) {
      stale(t("downloads_out_of_date"));
      return read();
    }
    pending = true;
    ++version; // A list answer asked for before the click is old news.
    clearTimeout(poll);
    clearTimeout(expires);
    for (const button of [refresh, tabs.false, tabs.true]) button.disabled = true;
    buttons(true);
    say(t("downloads_waiting"));
    const confirmed = action === "removeFromList" || action === "delete" ? { confirmed: true } : {};
    const reply = await ask({ type: "downloads-control", id, action, ...confirmed });
    pending = false;
    for (const button of [refresh, tabs.false, tabs.true]) button.disabled = false;
    await read(reply?.ok ? "" : reply?.stale ? t("downloads_changed") : t("downloads_not_confirmed"));
  }

  function show(done) {
    completed = done;
    for (const [key, tab] of Object.entries(tabs)) tab.setAttribute("aria-pressed", String(key === String(done)));
    ++version;
    clearTimeout(poll);
    clearTimeout(expires);
    lastRead = 0;
    render([], 0);
    say(t("downloads_checking"));
    void read();
  }

  function opened() {
    if (panel.open === shownOpen) return;
    shownOpen = panel.open;
    try { localStorage.setItem(OPEN, shownOpen ? "1" : "0"); } catch { /* not kept: no matter */ }
    ++version;
    clearTimeout(poll);
    clearTimeout(expires);
    if (shownOpen) show(completed);
    else lastRead = 0;
  }

  $("transfer-keep").addEventListener("click", () => confirm.close());
  go.addEventListener("click", () => {
    if (!confirm.open) return;
    confirm.close();
    if (canConfirm()) void control(asking.id, asking.action);
  });
  tabs.false.addEventListener("click", () => { if (completed) show(false); });
  tabs.true.addEventListener("click", () => { if (!completed) show(true); });
  refresh.addEventListener("click", () => void read());
  panel.addEventListener("toggle", opened);
  document.addEventListener("visibilitychange", () => {
    ++version;
    clearTimeout(poll);
    if (document.hidden) stale(t("downloads_out_of_date"));
    else void read();
  });
  try { panel.open = localStorage.getItem(OPEN) === "1"; } catch { /* closed, then */ }
  opened();
})();

// The app's moving glass, for the popup and for the buttons and menus on pages: one highlight that
// glides from choice to choice, and panes that mirror and bend what is behind their edges.
(() => {
  if (globalThis.__auralisGlass) return;
  const still = matchMedia("(prefers-reduced-motion: reduce)");
  const shown = (el) => el.getClientRects().length > 0;

  // One light follows the pointer (or the keyboard) through `items`, and one pane per group rests on
  // the chosen item. The edge in front leads and the one behind follows, so a pane stretches a
  // little on its way, as the app's menus do.
  function glide(scope, { items, hosts, groups = [] }) {
    const box = (el) => {
      const r = el.getBoundingClientRect();
      return [r.left, r.top, r.right, r.bottom];
    };
    function pane(kind) {
      const el = document.createElement("i");
      el.className = "glide " + kind;
      el.setAttribute("aria-hidden", "true");
      let target = null;
      let last = "";
      let seen = null;
      const place = (host, at) => {
        const h = host.getBoundingClientRect();
        const x = h.left + host.clientLeft - host.scrollLeft;
        const y = h.top + host.clientTop - host.scrollTop;
        el.style.width = el.style.height = "";
        const edges = [at[0] - x, at[1] - y, host.clientWidth - (at[2] - x), host.clientHeight - (at[3] - y)];
        ["left", "top", "right", "bottom"].forEach((side, i) => (el.style[side] = edges[i].toFixed(1) + "px"));
        return edges.map(Math.round).join();
      };
      return {
        el,
        get target() { return target; },
        hide() {
          if (target && seen) {
            // It fades where it was, whatever happens to the list around it.
            el.style.width = seen[2] - seen[0] + "px";
            el.style.height = seen[3] - seen[1] + "px";
            el.style.right = el.style.bottom = "auto";
          }
          target = null;
          last = "";
          seen = null;
          el.classList.remove("on");
        },
        go(item, host) {
          const to = box(item);
          const from = el.isConnected && el.classList.contains("on") ? box(el) : seen;
          const moved = target !== item || el.parentNode !== host;
          const glides = moved && from && !still.matches && (el.classList.contains("on") || kind === "chosen");
          if (moved) {
            el.style.transition = "none";
            if (el.parentNode !== host) host.append(el);
            if (glides) {
              // In a list that scrolls, it comes in from the list's own edge.
              const h = box(host);
              const inside = getComputedStyle(host).overflowY === "visible" ? from
                : from.map((v, i) => Math.min(Math.max(v, h[i % 2]), h[i % 2 + 2]));
              place(host, inside);
              void el.offsetWidth;
              const down = to[1] >= from[1], right = to[0] >= from[0];
              const time = (leads) => (leads ? "140ms" : "210ms");
              el.style.transition = `left ${time(!right)} var(--ease),right ${time(right)} var(--ease),top ${time(!down)} var(--ease),bottom ${time(down)} var(--ease),opacity .12s ease-out,background-color .2s`;
            } else {
              el.classList.remove("on");
              place(host, to);
              void el.offsetWidth;
              el.style.transition = "opacity .16s ease-out";
            }
            last = "";
          } else if (last) {
            // The list itself changed size: the pane stays on its item.
            const h = host.getBoundingClientRect();
            const now = [to[0] - h.left, to[1] - h.top, to[2] - h.left, to[3] - h.top, host.scrollTop].map(Math.round).join();
            if (now === el.dataset.at) return;
            if (el.getAnimations?.().some((a) => a.transitionProperty !== "opacity")) return void setTimeout(sync, 230);
            el.style.transition = "none";
          }
          target = item;
          el.style.borderRadius = getComputedStyle(item).borderRadius;
          last = place(host, to);
          const h = host.getBoundingClientRect();
          el.dataset.at = [to[0] - h.left, to[1] - h.top, to[2] - h.left, to[3] - h.top, host.scrollTop].map(Math.round).join();
          seen = to;
          el.classList.add("on");
        },
      };
    }
    const light = pane("hover");
    const chosen = groups.map(() => pane("chosen"));
    let frame = 0;
    function run() {
      frame = 0;
      groups.forEach((group, i) => {
        const host = scope.querySelector(group.host);
        const item = host && host.querySelector(group.chosen);
        if (item && shown(item)) chosen[i].go(item, host);
        else chosen[i].hide();
      });
      const on = light.target;
      if (on && (!on.isConnected || !shown(on) || on.matches(":disabled") || chosen.some((c) => c.target === on))) light.hide();
    }
    function sync() {
      if (!frame) frame = requestAnimationFrame(run);
    }
    function over(event) {
      const path = event.composedPath();
      const end = path.indexOf(scope);
      const item = path.slice(0, end < 0 ? 0 : end).find((el) => el.matches?.(items));
      if (event.type === "focusin" && !(item && item.matches(":focus-visible, :has(:focus-visible)"))) return;
      if (!item || item.matches(":disabled, :has(> input:disabled)") || chosen.some((c) => c.target === item)) return void light.hide();
      if (light.target !== item) light.go(item, item.parentElement.closest(hosts) || scope);
    }
    scope.dataset.glide = "";
    scope.addEventListener("pointerover", over);
    scope.addEventListener("focusin", over);
    scope.addEventListener("pointerleave", () => light.hide());
    scope.addEventListener("focusout", (e) => { if (!scope.contains(e.relatedTarget) && !scope.matches(":hover")) light.hide(); });
    scope.addEventListener("change", sync);
    const mutations = new MutationObserver(sync);
    mutations.observe(scope, { subtree: true, childList: true, attributes: true, attributeFilter: ["aria-pressed", "aria-selected", "hidden", "open", "disabled"] });
    const sizes = new ResizeObserver(sync);
    sizes.observe(scope);
    sync();
    return () => {
      mutations.disconnect();
      sizes.disconnect();
      cancelAnimationFrame(frame);
    };
  }

  // The bend of a pane's edge, as pictures an SVG filter reads: how far each point looks past the
  // edge (red across, green down), and how much of that mirror shows there.
  const maps = new Map();
  function mapFor(w, h, radius, band, pad) {
    const key = [w, h, radius, band, pad].join();
    if (maps.has(key)) return maps.get(key);
    const W = w + pad * 2, H = h + pad * 2;
    const reach = band * 2.2;
    const canvas = document.createElement("canvas");
    canvas.width = W;
    canvas.height = H;
    const context = canvas.getContext("2d");
    const bend = context.createImageData(W, H), mask = context.createImageData(W, H);
    const r = Math.min(radius, w / 2, h / 2);
    for (let y = 0, i = 0; y < H; y += 1) {
      for (let x = 0; x < W; x += 1, i += 4) {
        const px = x + .5 - W / 2, py = y + .5 - H / 2;
        const qx = Math.abs(px) - w / 2 + r, qy = Math.abs(py) - h / 2 + r;
        const corner = Math.hypot(Math.max(qx, 0), Math.max(qy, 0));
        const depth = r - corner - Math.min(Math.max(qx, qy), 0);
        let nx = 0, ny = 0;
        if (qx > 0 && qy > 0 && corner) { nx = qx / corner; ny = qy / corner; }
        else if (qx > qy) nx = 1;
        else ny = 1;
        const at = Math.min(Math.max(depth, 0), band);
        const part = 1 - at / band;
        const push = at * 2.2 / reach * 127;
        bend.data[i] = 127.5 + Math.sign(px) * nx * push;
        bend.data[i + 1] = 127.5 + Math.sign(py) * ny * push;
        bend.data[i + 2] = 128;
        bend.data[i + 3] = 255;
        const ease = Math.min(part / .3, 1);
        mask.data[i + 3] = 255 * ease * ease * (3 - 2 * ease);
      }
    }
    context.putImageData(bend, 0, 0);
    const pictures = { bend: canvas.toDataURL(), scale: reach * 2 };
    context.putImageData(mask, 0, 0);
    pictures.mask = canvas.toDataURL();
    if (maps.size > 24) maps.delete(maps.keys().next().value);
    maps.set(key, pictures);
    return pictures;
  }

  // Only Chromium draws an SVG filter on what is behind an element; others frost it.
  const bends = /\bChrome\/\d/.test(navigator.userAgent);
  const NS = "http://www.w3.org/2000/svg";
  let serial = 0;
  function lens(root, el, { look, inside = false, band = 15, frost = 9 }) {
    const pad = Math.ceil(band * 1.3);
    const glass = document.createElement("i");
    glass.className = "lens";
    glass.setAttribute("aria-hidden", "true");
    if (inside) el.prepend(glass);
    else el.before(glass);
    el.dataset.lens = "";
    const id = "auralis-lens-" + (serial += 1);
    let filter = null, pictures = null, drawn = "", x = 0, y = 0;
    const node = (name, values) => {
      const n = document.createElementNS(NS, name);
      for (const [k, v] of Object.entries(values)) n.setAttribute(k, v);
      return n;
    };
    function build() {
      const svg = node("svg", { width: 0, height: 0, "aria-hidden": "true", style: "position:absolute" });
      filter = node("filter", { id, filterUnits: "userSpaceOnUse", primitiveUnits: "userSpaceOnUse", "color-interpolation-filters": "sRGB", x: 0, y: 0 });
      pictures = ["bend", "mask"].map((result) => node("feImage", { result, x: 0, y: 0, preserveAspectRatio: "none" }));
      // How bright each point is, turned into how much it is dimmed (or lifted toward white).
      const luma = ".2126 .7152 .0722 0 0 ";
      const table = node("feComponentTransfer", { in: "luma", result: "ease" });
      for (const channel of "RGB") table.append(node("feFunc" + channel, { type: "table", tableValues: "1 1" }));
      filter.append(...pictures,
        node("feGaussianBlur", { in: "SourceGraphic", stdDeviation: frost, result: "frost" }),
        node("feGaussianBlur", { in: "SourceGraphic", stdDeviation: Math.min(frost * .22, 1.6), result: "sharp" }),
        node("feDisplacementMap", { in: "sharp", in2: "bend", xChannelSelector: "R", yChannelSelector: "G", result: "mirror" }),
        node("feComposite", { in: "mirror", in2: "mask", operator: "in", result: "edge" }),
        node("feComposite", { in: "edge", in2: "frost", operator: "over" }),
        node("feColorMatrix", { type: "saturate", values: 1.5, result: "color" }),
        node("feColorMatrix", { type: "matrix", values: luma.repeat(3) + "0 0 0 1 0", result: "luma" }), table,
        node("feComposite", { in: "color", in2: "ease", operator: "arithmetic", class: "apply" }));
      svg.append(filter);
      root.append(svg);
    }
    function sync() {
      const r = el.getBoundingClientRect();
      const { opaque, light, table, css } = look();
      glass.hidden = !r.width || opaque;
      el.toggleAttribute("data-lens", !opaque);
      if (glass.hidden) return;
      const w = Math.round(r.width), h = Math.round(r.height);
      const radius = parseFloat(getComputedStyle(el).borderTopLeftRadius) || 0;
      glass.style.width = w + pad * 2 + "px";
      glass.style.height = h + pad * 2 + "px";
      const g = glass.getBoundingClientRect();
      if (Math.abs(r.left - pad - g.left) > .4 || Math.abs(r.top - pad - g.top) > .4) {
        x += r.left - pad - g.left;
        y += r.top - pad - g.top;
        glass.style.left = x + "px";
        glass.style.top = y + "px";
      }
      const state = [w, h, radius, light, table].join();
      if (state === drawn) return;
      drawn = state;
      glass.style.setProperty("--pad", pad + "px");
      glass.style.setProperty("--round", radius + "px");
      glass.style.clipPath = `inset(${pad}px round ${radius}px)`;
      if (!bends) {
        glass.style.setProperty("-webkit-backdrop-filter", css);
        glass.style.setProperty("backdrop-filter", css);
        return;
      }
      if (!filter) build();
      const picture = mapFor(w, h, radius, Math.min(band, h / 2.4), pad);
      for (const n of [filter, ...pictures]) {
        n.setAttribute("width", w + pad * 2);
        n.setAttribute("height", h + pad * 2);
      }
      pictures[0].setAttribute("href", picture.bend);
      pictures[1].setAttribute("href", picture.mask);
      filter.querySelector("feDisplacementMap").setAttribute("scale", picture.scale);
      for (const f of filter.querySelectorAll("feComponentTransfer > *")) f.setAttribute("tableValues", table);
      const apply = filter.querySelector(".apply");
      for (const [k, v] of Object.entries(light ? { k1: -1, k2: 1, k3: 1 } : { k1: 1, k2: 0, k3: 0 })) apply.setAttribute(k, v);
      glass.style.setProperty("backdrop-filter", `url(#${id})`);
    }
    // The soft light under the pointer.
    el.addEventListener("pointermove", (e) => {
      const r = el.getBoundingClientRect();
      glass.style.setProperty("--lx", e.clientX - r.left + pad + "px");
      glass.style.setProperty("--ly", e.clientY - r.top + pad + "px");
    }, { passive: true });
    const sizes = new ResizeObserver(sync);
    sizes.observe(el);
    const moves = new MutationObserver(sync);
    moves.observe(el, { attributes: true, attributeFilter: ["style", "class", "hidden"] });
    return { sync, stop() { sizes.disconnect(); moves.disconnect(); } };
  }

  // How bright (behind light text) or dark (behind dark text) glass may get, so that the theme's
  // quietest text keeps a contrast of 4.5; parts already within it are left alone.
  function limitFor(ink, light) {
    return light ? Math.min(.92, (ink + .05) * 4.5 - .05) : Math.max(.012, (ink + .05) / 4.5 - .05);
  }
  // For each brightness: the part of it to keep, or on light glass the part of the way to white.
  // `tint` of the theme's background (this bright) goes over it afterwards and does its share.
  function tableFor(limit, light, tint = 0, background = 0) {
    const all = (limit ** (1 / 2.2) - tint * background ** (1 / 2.2)) / (1 - tint);
    const edge = Math.min(.97, Math.max(.06, all));
    return Array.from({ length: 33 }, (_, i) => {
      const v = i / 32;
      if (light) {
        const knee = edge + (1 - edge) * .45, room = knee - edge;
        const to = v >= knee ? v : knee - room * (1 - Math.exp(-(knee - v) / room));
        return (v >= 1 ? 0 : (to - v) / (1 - v)).toFixed(3);
      }
      const knee = edge * .55, room = edge - knee;
      return (v <= knee ? 1 : (knee + room * (1 - Math.exp(-(v - knee) / room))) / v).toFixed(3);
    }).join(" ");
  }

  globalThis.__auralisGlass = Object.freeze({ glide, lens, limitFor, tableFor });
})();

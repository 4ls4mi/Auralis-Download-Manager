// The style nodes live in closed shadow trees. No appearance names, file paths,
// storage values or custom properties are written onto the page's own elements.
(() => {
  if (globalThis.__auralisCompanionAppearance) return;
  const ext = globalThis.browser ?? globalThis.chrome;
  const model = globalThis.__auralisAppearanceProfile;
  const selectors = ".control,.pill,.menu,.tip,.guide,.lens";
  const watchers = new Set();
  const system = matchMedia("(prefers-color-scheme:light)");
  let current = null;
  const dark = {
    background: "#102036", surface: "#19324c", text: "#f4f8ff", muted: "#c8d7e8",
    accent: "#8deaff", border: "#57748f", positive: "#74f6bf", caution: "#ffe19c", destructive: "#ffacb9",
  };
  const light = {
    background: "#e8f2ff", surface: "#f4f8ff", text: "#152841", muted: "#425d77",
    accent: "#146c89", border: "#9cb5d0", positive: "#087c59", caution: "#875200", destructive: "#b92f45",
  };
  // The glass of the app's buttons has no color of its own: milky in light themes, smoked in dark ones.
  const pane = (isLight) => isLight ? `
      --ac-pane:rgb(255 255 255 / 46%);
      --ac-hover:rgb(255 255 255 / 70%);
      --ac-press:rgb(227 232 243 / 78%);
      --ac-selected:rgb(255 255 255 / 88%);
      --ac-chip:rgb(244 246 251 / 70%);
      --ac-chip-hover:rgb(255 255 255 / 86%);
      --ac-rim:inset 0 1px #fff,inset 0 0 0 1px rgb(23 32 58 / 14%);` : `
      --ac-pane:rgb(125 132 152 / 30%);
      --ac-hover:rgb(125 132 152 / 48%);
      --ac-press:rgb(100 106 124 / 50%);
      --ac-selected:rgb(131 138 158 / 58%);
      --ac-chip:rgb(27 29 38 / 62%);
      --ac-chip-hover:rgb(66 70 84 / 74%);
      --ac-rim:inset 0 1px rgb(255 255 255 / 46%),inset 0 0 0 1px rgb(255 255 255 / 17%);`;
  const variables = (palette, isLight, radius, opaque) => {
    const inkFor = (color) => model.luminance(color) > .179 ? "#08090c" : "#ffffff";
    const accent = model.luminance(palette.accent);
    const surface = model.luminance(palette.surface);
    const contrast = (Math.max(accent, surface) + .05) / (Math.min(accent, surface) + .05);
    return `${selectors}{
      ${Object.entries(palette).map(([key, value]) => `--ac-${key}:${value};`).join("")}
      --ac-radius:${radius}px;
      --ac-accent-ink:${inkFor(palette.accent)};
      --ac-positive-ink:${inkFor(palette.positive)};
      --ac-caution-ink:${inkFor(palette.caution)};
      --ac-destructive-ink:${inkFor(palette.destructive)};
      --ac-link:${contrast >= 4.5 ? palette.accent : palette.text};
      --ac-border-soft:color-mix(in srgb,var(--ac-border) 40%,transparent);
      ${pane(isLight)}
      --ac-tint:color-mix(in srgb,var(--ac-background) 34%,transparent);
      --ac-panel:${opaque ? "var(--ac-background)" : "color-mix(in srgb,var(--ac-background) 82%,transparent)"};
      --ac-group:${opaque ? "transparent" : "color-mix(in srgb,var(--ac-surface) 38%,transparent)"};
      --ac-blur:${opaque ? "none" : "blur(22px) saturate(135%)"};
      --ac-chip-blur:blur(10px) saturate(125%);
      color-scheme:${isLight ? "light" : "dark"};
    }
    /* The pane itself, behind what it carries: it bends the page at its edge, its rim is lit from
       the upper left and a soft light follows the pointer. */
    .lens{all:unset;position:absolute;left:0;top:0;display:block;pointer-events:none;z-index:0}
    .lens[hidden]{display:none}
    .control>.lens,.pill>.lens{z-index:-1}
    .lens::before,.lens::after{content:"";position:absolute;inset:var(--pad);border-radius:var(--round)}
    .lens::before{background:radial-gradient(130px circle at calc(var(--lx,-300px) - var(--pad)) calc(var(--ly,-300px) - var(--pad)),rgb(255 255 255 / ${isLight ? 34 : 11}%),transparent),var(--ac-tint)}
    .lens::after{padding:1.3px;background:linear-gradient(145deg,rgb(255 255 255 / 78%),rgb(255 255 255 / 20%) 34%,rgb(255 255 255 / 12%) 62%,rgb(255 255 255 / 42%));
      -webkit-mask:linear-gradient(#000 0 0) content-box exclude,linear-gradient(#000 0 0);mask:linear-gradient(#000 0 0) content-box exclude,linear-gradient(#000 0 0)}
    /* One highlight that glides, instead of each choice lighting up by itself. */
    .glide{--ease:cubic-bezier(.22,.9,.3,1);all:unset;position:absolute;z-index:-1;display:block;pointer-events:none;opacity:0;background:var(--ac-hover);box-shadow:var(--ac-rim)}
    .glide.chosen{background:var(--ac-selected)}
    .glide.on{opacity:1}
    /* A slim glass scroll bar in place of the browser's. */
    .menu,.menu *{scrollbar-width:auto;scrollbar-color:auto}
    .menu::-webkit-scrollbar,.menu ::-webkit-scrollbar{width:9px;height:9px}
    .menu::-webkit-scrollbar-track,.menu ::-webkit-scrollbar-track,.menu::-webkit-scrollbar-corner{background:transparent}
    .menu::-webkit-scrollbar-button,.menu ::-webkit-scrollbar-button{display:none}
    .menu::-webkit-scrollbar-thumb,.menu ::-webkit-scrollbar-thumb{background:${isLight ? "rgb(40 52 84 / 34%)" : "rgb(214 220 238 / 34%)"};background-clip:padding-box;border:2.5px solid transparent;border-radius:9px}
    .menu::-webkit-scrollbar-thumb:hover,.menu ::-webkit-scrollbar-thumb:hover{background-color:${isLight ? "rgb(40 52 84 / 56%)" : "rgb(230 234 246 / 58%)"}}
    @supports (-moz-appearance:none){.menu,.menu *{scrollbar-width:thin;scrollbar-color:${isLight ? "rgb(40 52 84 / 40%)" : "rgb(214 220 238 / 40%)"} transparent}}`;
  };
  const fallback = variables(dark, false, 10, false)
    + `@media (prefers-color-scheme:light){${variables(light, true, 10, false)}}`;
  const styles = new Set();
  let active = 0;
  let stylesheet = fallback;
  let timer;
  let pending = false;
  let queued = false;

  let shared;
  try {
    shared = new CSSStyleSheet();
    shared.replaceSync(stylesheet);
  } catch {
    shared = null;
  }

  function attach(root) {
    if (shared) {
      try {
        root.adoptedStyleSheets = [...root.adoptedStyleSheets, shared];
        return () => { root.adoptedStyleSheets = root.adoptedStyleSheets.filter(sheet => sheet !== shared); };
      } catch {
        // Older webviews use a style node inside the same closed root.
      }
    }
    const style = document.createElement("style");
    style.textContent = stylesheet;
    root.append(style);
    styles.add(style);
    return () => {
      styles.delete(style);
      style.remove();
    };
  }

  function apply(palette) {
    const profile = palette && model.readTheme({ ...palette, id: "companion", label: "Auralis" });
    const next = profile ? variables(profile.colors, profile.light, profile.radius, profile.opaque && !profile.glass) : fallback;
    current = profile || null;
    if (stylesheet === next) return;
    stylesheet = next;
    shared?.replaceSync(stylesheet);
    for (const style of styles) style.textContent = stylesheet;
    for (const changed of watchers) changed();
  }

  // What the bending panes need to know of the theme.
  let known = "";
  let seen = null;
  function look() {
    const isLight = current ? current.light : system.matches;
    const muted = current ? current.colors.muted : (isLight ? light : dark).muted;
    const background = current ? current.colors.background : (isLight ? light : dark).background;
    if (known !== muted + background + isLight + Boolean(current?.opaque && !current.glass)) {
      known = muted + background + isLight + Boolean(current?.opaque && !current.glass);
      const glass = globalThis.__auralisGlass;
      seen = {
        opaque: Boolean(current?.opaque && !current.glass),
        light: isLight,
        table: glass.tableFor(glass.limitFor(model.luminance(muted), isLight), isLight, .34, model.luminance(background)),
        css: `blur(9px) saturate(1.45) brightness(${isLight ? 1.25 : .5})`,
      };
    }
    return seen;
  }
  // `el` becomes a pane of that glass inside its shadow root.
  function pane3d(root, el, options) {
    const made = globalThis.__auralisGlass?.lens(root, el, { ...options, look });
    if (!made) return () => {};
    watchers.add(made.sync);
    system.addEventListener("change", made.sync);
    return () => { watchers.delete(made.sync); system.removeEventListener("change", made.sync); made.stop(); };
  }

  async function refresh() {
    clearTimeout(timer);
    if (!active || document.hidden || !ext.runtime?.id) return;
    if (pending) {
      queued = true;
      return;
    }
    pending = true;
    try {
      const reply = await ext.runtime.sendMessage({ type: "companion-appearance" });
      if (reply?.ok) apply(reply.palette);
    } catch {
      // Keep the last valid palette if the extension or desktop helper is reconnecting.
    } finally {
      pending = false;
      if (queued) {
        queued = false;
        refresh();
      } else if (active && !document.hidden && ext.runtime?.id) {
        timer = setTimeout(refresh, 2500);
      }
    }
  }

  function activate() {
    if (++active === 1) refresh();
    let released = false;
    return () => {
      if (!released && --active === 0) clearTimeout(timer);
      released = true;
    };
  }

  ext.storage?.onChanged?.addListener((change, area) => {
    if (area === "local" && (change[model.choiceKey] || change[model.cacheKey])) refresh();
  });
  document.addEventListener("visibilitychange", () => {
    if (document.hidden) clearTimeout(timer);
    else refresh();
  });
  globalThis.__auralisCompanionAppearance = Object.freeze({ attach, activate, pane: pane3d });
})();

// Link destinations and the version live in the HTML, so the page works without
// scripts. This keeps the copyright year current (the HTML carries a fallback),
// keeps short last lines out of running text, and fades sections in as they
// scroll into view.
document.querySelectorAll("[data-site-year]").forEach((element) => {
  element.textContent = new Date().getFullYear();
});

// Appearance (#420): the header's System, Light and Dark menu. The inline
// script in <head> already applied a stored choice before the first paint; this
// selects the stored option, stores each new choice, and makes
// the media that names the system appearance follow the choice: theme-color
// metas and <picture> sources whose media is exactly (prefers-color-scheme:
// dark) or (prefers-color-scheme: light) become "all" or "not all" for Light or
// Dark, and get their own media back for System.
const THEME_KEY = "theme";
const SCHEME_MEDIA = /^\(prefers-color-scheme: (light|dark)\)$/;
const readTheme = () => {
  try {
    const stored = localStorage.getItem(THEME_KEY);
    return stored === "light" || stored === "dark" ? stored : "system";
  } catch {
    return "system";
  }
};
const applyTheme = (theme) => {
  const root = document.documentElement;
  if (theme === "system") root.removeAttribute("data-theme");
  else root.setAttribute("data-theme", theme);
  const scheme = document.querySelector('meta[name="color-scheme"]');
  if (scheme) scheme.setAttribute("content", theme === "system" ? "light dark" : theme);
  document.querySelectorAll('meta[name="theme-color"][media], picture source[media]').forEach((element) => {
    if (!element.dataset.media) {
      if (!SCHEME_MEDIA.test(element.getAttribute("media"))) return;
      element.dataset.media = element.getAttribute("media");
    }
    const own = element.dataset.media;
    const media = theme === "system" ? own : own.match(SCHEME_MEDIA)[1] === theme ? "all" : "not all";
    element.setAttribute("media", media);
  });
};
const themeSwitch = document.querySelector("[data-theme-switch]");
if (themeSwitch) {
  const current = readTheme();
  applyTheme(current);
  themeSwitch.value = current;
  themeSwitch.addEventListener("change", () => {
    try {
      if (themeSwitch.value === "system") localStorage.removeItem(THEME_KEY);
      else localStorage.setItem(THEME_KEY, themeSwitch.value);
    } catch {
      // Storage can be blocked; the choice still applies to this page.
    }
    applyTheme(themeSwitch.value);
  });
}

// A section's link stops clear of the sticky header (#2308): its height depends on
// how many rows the nav takes, so it is measured, never guessed per width. The
// stylesheet's value holds until this runs and without JavaScript.
const siteHeader = document.querySelector(".site-header");
if (siteHeader && "ResizeObserver" in window) {
  new ResizeObserver(() => {
    const sticky = getComputedStyle(siteHeader).position === "sticky";
    const height = sticky ? Math.ceil(siteHeader.getBoundingClientRect().height) : 0;
    document.documentElement.style.setProperty("--header-height", `${height}px`);
  }).observe(siteHeader);
}

// No line of running text ends with only one or two words: the last three words
// of each block are joined with non-breaking spaces, so they wrap together.
// CSS text-wrap: pretty only prevents a single word, and only in some browsers.
// Without JavaScript the text is unchanged. A block of fewer than six words, or
// whose last text is too short (it ends in a link, say), is left alone. The joined
// tail stays short enough for the narrowest column: three words when they fit in
// MAX_GLUED_CHARS, else two, else none.
const MIN_WORDS = 6;
const GLUED_WORDS = 3;
const MAX_GLUED_CHARS = 18;
document
  .querySelectorAll("main p:not(.command), main li, main td, main figcaption, footer p")
  .forEach((block) => {
    if (block.textContent.trim().split(/\s+/).length < MIN_WORDS) return;
    const walker = document.createTreeWalker(block, NodeFilter.SHOW_TEXT);
    let last = null;
    while (walker.nextNode()) {
      if (walker.currentNode.textContent.trim()) last = walker.currentNode;
    }
    if (!last) return;
    // the source's line breaks and indentation are ordinary spaces once rendered
    const lead = /^\s/.test(last.textContent) ? " " : "";
    const words = last.textContent.trim().split(/\s+/);
    let count = Math.min(GLUED_WORDS, words.length);
    while (count > 1 && words.slice(-count).join(" ").length > MAX_GLUED_CHARS) count -= 1;
    if (count < 2) return;
    const glued = words.splice(-count).join("\u00a0");
    const trail = /\s$/.test(last.textContent) ? " " : "";
    last.textContent = lead + [...words, glued].join(" ") + trail;
  });

// A command marked data-copy copies itself on click (or Return/Space): its copy
// icon turns into a check for a moment, in the same place and size. Without
// JavaScript it is plain text to select.
document.querySelectorAll("[data-copy]").forEach((command) => {
  const text = command.querySelector("code").textContent;
  const status = command.querySelector("[aria-live]");
  command.setAttribute("role", "button");
  command.setAttribute("tabindex", "0");
  command.setAttribute("aria-label", `Copy the command ${text}`);
  command.classList.add("is-copyable");
  // The status stands beside the button, not in it: a button's children are only its
  // name, so VoiceOver on iOS may not say what changes inside one (#2189).
  if (status) command.after(status);
  // A command written without the live span (an older fragment) still copies (#2161).
  const say = (message) => { if (status) status.textContent = message; };
  let timer;
  const copy = async () => {
    try {
      await navigator.clipboard.writeText(text);
      command.classList.add("is-copied");
      say("Copied");
    } catch {
      say("Could not copy; select the command instead");
    }
    clearTimeout(timer);
    timer = setTimeout(() => {
      command.classList.remove("is-copied");
      say("");
    }, 1800);
  };
  command.addEventListener("click", copy);
  command.addEventListener("keydown", (event) => {
    if (event.key === "Enter" || event.key === " ") { event.preventDefault(); copy(); }
  });
});

// A link to a picture, a video or an embed opens it over the page, so nobody lands on
// a bare file: Escape, the close button or a click beside it returns to the same place,
// and the arrows move between the ones of the same section. A link is media by its file
// name, or by data-view="embed" for a page. With a modifier key, or without JavaScript,
// the link works as any link.
const VIEWED = { img: /\.(avif|gif|jpe?g|png|svg|webp)$/i, video: /\.(mp4|webm)$/i };
const viewedAs = (link) => (link.dataset.view === "embed"
  ? "iframe"
  : Object.keys(VIEWED).find((tag) => VIEWED[tag].test(new URL(link.href).pathname)));
const mediaLinks = [...document.querySelectorAll("main a[href]:not([download])")].filter(viewedAs);
if (mediaLinks.length) {
  const viewer = document.createElement("dialog");
  viewer.className = "viewer";
  viewer.innerHTML = `<div class="viewer-bar"><p></p>
    <button type="button" data-turn="-1" aria-label="Previous"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="m15 6-6 6 6 6"/></svg></button>
    <button type="button" data-turn="1" aria-label="Next"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="m9 6 6 6-6 6"/></svg></button>
    <button type="button" data-close autofocus aria-label="Close"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 6l12 12M18 6 6 18"/></svg></button></div>
    <div class="viewer-stage"></div>`;
  document.body.append(viewer);
  const stage = viewer.querySelector(".viewer-stage");
  let group = [];
  let at = 0;
  const show = () => {
    const link = group[at];
    const picture = link.querySelector("img");
    const caption = link.closest("figure")?.querySelector("figcaption")?.textContent.trim() || picture?.alt || link.textContent.trim();
    const media = document.createElement(viewedAs(link));
    media.src = link.href;
    if (media.tagName === "IMG") media.alt = picture?.alt || caption;
    else media.title = caption;
    if (media.tagName === "VIDEO") media.controls = true;
    viewer.setAttribute("aria-label", caption);
    viewer.querySelector("p").textContent = caption;
    viewer.querySelectorAll("[data-turn]").forEach((button) => { button.hidden = group.length < 2; });
    stage.replaceChildren(media);
  };
  const turn = (step) => {
    if (group.length < 2) return;
    at = (at + step + group.length) % group.length;
    show();
  };
  mediaLinks.forEach((link) => link.addEventListener("click", (event) => {
    if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
    event.preventDefault();
    const section = link.closest("section");
    group = mediaLinks.filter((other) => other.closest("section") === section);
    at = group.indexOf(link);
    show();
    viewer.showModal();
  }));
  viewer.addEventListener("click", (event) => {
    const step = event.target.closest("[data-turn]");
    if (step) turn(Number(step.dataset.turn));
    else if (event.target.closest("[data-close]") || [viewer, stage].includes(event.target)) viewer.close();
  });
  viewer.addEventListener("keydown", (event) => {
    if (event.target.tagName === "VIDEO") return;
    if (event.key === "ArrowRight") turn(1);
    if (event.key === "ArrowLeft") turn(-1);
  });
  viewer.addEventListener("close", () => stage.replaceChildren());
}

// On the home page, the header link of the section in view is marked as the
// current location (Features, Download), like the current page on other pages.
const sectionLinks = [...document.querySelectorAll('.site-header nav a[href^="#"]')]
  .map((link) => [link, document.querySelector(link.getAttribute("href"))])
  .filter(([, section]) => section);
if ("IntersectionObserver" in window && sectionLinks.length) {
  const spy = new IntersectionObserver((entries) => {
    entries.forEach((entry) => {
      const link = sectionLinks.find(([, section]) => section === entry.target)[0];
      if (entry.isIntersecting) link.setAttribute("aria-current", "location");
      else link.removeAttribute("aria-current");
    });
  }, { rootMargin: "-40% 0px -55% 0px" });
  sectionLinks.forEach(([, section]) => spy.observe(section));
}

// The hidden starting state exists only under html.js with motion allowed (see
// styles/main.css), so without JavaScript or with Reduce Motion every section is
// simply visible.
const reveals = document.querySelectorAll(".reveal");
if ("IntersectionObserver" in window && reveals.length) {
  const observer = new IntersectionObserver((entries) => {
    entries.forEach((entry) => {
      if (!entry.isIntersecting) return;
      entry.target.classList.add("is-visible");
      observer.unobserve(entry.target);
    });
  }, { rootMargin: "0px 0px -8% 0px", threshold: 0.08 });
  reveals.forEach((element) => observer.observe(element));
} else {
  reveals.forEach((element) => element.classList.add("is-visible"));
}

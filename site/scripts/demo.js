// The hero demo, a game in two rounds: find the invoice with the Mac's app list, then
// with WindowHop's window list. It counts the visitor's own moves. The page already
// holds the windows and both lists as HTML, so nothing moves when this starts.
(() => {
  const demo = document.getElementById("demo");
  const desk = demo && demo.querySelector(".desk");
  if (!desk) return;
  const INVOICE = 2;
  const FIRST_ORDER = [...desk.children].map((el) => Number(el.dataset.window));
  const windows = [...desk.children].sort((a, b) => a.dataset.window - b.dataset.window);
  const names = windows.map((el) => el.querySelector("i").textContent);
  const status = demo.querySelector("[role=status]");
  const go = demo.querySelector(".foot .go");
  const play = demo.querySelector(".play");
  const result = demo.querySelector(".result");
  const headline = result.querySelector(".headline");
  const score = result.querySelector(".score");
  const onward = result.querySelector("[data-next]");
  const rounds = [...demo.querySelectorAll("[data-round]")];
  const lists = [...demo.querySelectorAll("[data-choices]")];
  const choices = [...demo.querySelectorAll(".choices button")];
  let mode, moves, order;
  let done = {};

  const say = (text) => { status.textContent = text; };
  const count = (n) => (n === 1 ? "1 move" : `${n} moves`);
  const press = (group, on) => group.forEach((button) => button.setAttribute("aria-pressed", button === on));
  const draw = (picked) => {
    order.forEach((i, z) => windows[i].style.setProperty("--z", z));
    windows.forEach((el, i) => el.classList.toggle("is-picked", i === picked));
  };
  const next = (label, act) => {
    go.hidden = !label;
    go.innerHTML = label || "";
    go.onclick = act;
  };
  // The result takes the place of the list, in the same space: a large answer, then the next step.
  const found = () => {
    done[mode] = moves;
    demo.classList.add("is-found");
    play.inert = true;
    result.hidden = false;
    const both = done.mac && done.hop;
    score.hidden = !both;
    if (both) {
      const saved = done.mac - done.hop;
      headline.textContent = saved > 0
        ? `WindowHop saved you ${count(saved)}`
        : "You found it both times";
      const most = Math.max(done.mac, done.hop);
      for (const name of ["mac", "hop"]) {
        score.querySelector(`[data-bar=${name}]`).style.setProperty("--part", done[name] / most);
        score.querySelector(`[data-count=${name}]`).textContent = count(done[name]);
      }
    } else {
      headline.textContent = `Found it in ${count(moves)}`;
    }
    const other = mode === "mac" ? "hop" : "mac";
    onward.textContent = both ? "Play again" : other === "hop" ? "Round 2: find it with WindowHop" : "Now find it with your Mac";
    onward.onclick = () => { if (both) done = {}; round(both ? "mac" : other); };
    onward.focus({ preventScroll: true });
  };
  // A move is one press of the visitor: an icon, or the Mac's key for the next window of the same app.
  const bring = (i, text) => {
    moves += 1;
    order = order.filter((other) => other !== i).concat(i);
    draw(i);
    if (i === INVOICE) found();
    else say(text);
  };
  function round(name) {
    const hadFocus = [go, onward].includes(document.activeElement);
    demo.classList.remove("is-found");
    play.inert = false;
    result.hidden = true;
    mode = name;
    moves = 0;
    order = FIRST_ORDER;
    draw(order.at(-1));
    next();
    press(rounds, rounds.find((button) => button.dataset.round === name));
    press(choices);
    lists.forEach((list) => { list.hidden = list.dataset.choices !== name; });
    say(name === "mac" ? "⌘Tab shows your apps. Which one has the invoice?" : "Same keys, same invoice. Now ⌘Tab shows your windows.");
    // The button that started the round is gone, so the focus goes to what replaced it.
    if (hadFocus) lists.find((list) => !list.hidden).querySelector("button").focus();
  }
  choices.forEach((button) => {
    button.disabled = false;
    button.addEventListener("click", () => {
      press(choices, button);
      if (mode === "hop") {
        const i = Number(button.dataset.window);
        bring(i, `That is ${names[i]}.`);
        return;
      }
      const app = button.getAttribute("aria-label");
      const own = button.dataset.own ? button.dataset.own.split(" ").map(Number) : [];
      next();
      if (!own.length) {
        moves += 1;
        say(`${app} is running, but it has no window.`);
        return;
      }
      order = order.filter((i) => !own.includes(i)).concat([...own].reverse());
      bring(own[0], `${app} opened on ${names[own[0]]}.`);
      if (own.length > 1) {
        let at = 0;
        next("Next window <kbd>⌘</kbd> <kbd>`</kbd>", () => {
          at = (at + 1) % own.length;
          bring(own[at], `That is ${names[own[at]]}.`);
        });
      }
    });
  });
  rounds.forEach((button) => button.addEventListener("click", () => round(button.dataset.round)));
  demo.querySelector(".turn").hidden = false;
  order = FIRST_ORDER;
  mode = "mac";
  moves = 0;
})();

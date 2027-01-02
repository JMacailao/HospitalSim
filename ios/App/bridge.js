// Gives the game the same window.AndroidApp it has on Android. Runs before the game starts.
// The app calls this function with its state: { file, remind, stash }.
(function (state) {
  const ask = (name, args) => webkit.messageHandlers.app.postMessage({ name, args: args || {} });
  const done = (what, ok) => window.appDone && window.appDone(what, !!ok);
  window.AndroidApp = {
    linkFile: (name) => void ask("link", { name }).then((file) => {
      if (file) state.file = file;
      done("link", file);
    }, () => done("link", false)),
    linkedName: () => state.file,
    writeLinked: (text) => ask("write", { text }).catch(() => false),
    unlink: () => {
      state.file = "";
      ask("unlink");
    },
    saveCopy: (name, type, data) => void ask("copy", { name, data }).then((ok) => done("copy", ok), () => done("copy", false)),
    reminderOn: () => state.remind,
    setReminder: (on, title, text) => void ask("remind", { on, title, text }).then((ok) => {
      state.remind = !!ok;
      done("remind", ok);
    }, () => done("remind", false)),
  };
  // The player can change the notification permission outside the game
  window.appRemind = (on) => void (state.remind = on);

  // iOS may clear web storage when the phone is full, so the app keeps its own copy
  try {
    if (!localStorage.length) for (const k in state.stash) localStorage.setItem(k, state.stash[k]);
  } catch {}
  const stash = () => {
    try {
      const all = {};
      for (let i = 0; i < localStorage.length; i++) all[localStorage.key(i)] = localStorage.getItem(localStorage.key(i));
      if (all["hospital-current"]) ask("stash", { all });
    } catch {}
  };
  // On window, so it runs after the game has saved on document
  window.addEventListener("visibilitychange", () => document.hidden && stash());
  setInterval(stash, 60000);

  // A light tap on buttons
  window.addEventListener("click", (e) => e.target.closest?.("button") && ask("tap"), true);
  // Use the whole screen; the game already leaves room for the notch and the home bar
  document.addEventListener("DOMContentLoaded", () => {
    const view = document.querySelector("meta[name=viewport]");
    if (view) view.content += ",viewport-fit=cover";
  });
})

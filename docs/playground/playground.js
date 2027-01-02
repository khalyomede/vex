// The playground: an editor whose code is checked by the real Vex compiler (vexc.js)
// as you type. The code is kept in the address (#code=...) so it can be shared.

CodeMirror.defineSimpleMode("vex", {
  start: [
    // Only the @todo that vexc --todos lists: it starts its comment, which is alone on its line.
    { regex: /(\s*\/\/\s*)(@todo)(?= \s*\S)(.*)/, sol: true, token: ["comment", "comment.todo", "comment"] },
    { regex: /\/\/.*/, token: "comment" },
    // Closed on its own line, which vexc refuses, it colors nothing below it.
    { regex: /"""(?!.*""")/, token: "string", next: "multiline" },
    { regex: /"/, token: "string", next: "string" },
    { regex: /\b(?:platform|module|from|import)\b/, token: "keyword" },
    // from vex import Random as VexRandom
    { regex: /\bas(?=\s+[A-Z])/, token: "keyword" },
    { regex: /\b(type|enumerable|union|contract)(\s+)([A-Z][A-Za-z0-9]*)/, token: ["keyword", null, "def"] },
    { regex: /\b(?:async|function|implements|variable|return|again|yield|try|match|await|spawn)\b/, token: "keyword" },
    // Before a text: title: String json "bookTitle" doc "The title on its cover."
    { regex: /\b(?:json|sql|form|doc)(?=\s+")/, token: "keyword" },
    { regex: /\b(?:Boolean|Integer|Float|String|List|Maybe|Result|Nothing|Error|Output|Assert|Test)\b/, token: "builtin" },
    { regex: /\b[A-Z][A-Za-z0-9]*\b/, token: "type" },
    { regex: /\b[a-z_][a-z0-9_]*(?=\s*\()/, token: "variable-2" },
    { regex: /-?\b\d+(?:_\d+)*(?:\.\d+(?:_\d+)*)?\b/, token: "number" },
    { regex: /->|[=:|<>{}(),.]/, token: "operator" },
    { regex: /\b[a-z_][a-z0-9_]*\b/, token: "variable-3" },
  ],
  string: [
    // A text ends on its line: one still being written colors nothing below it.
    { regex: /(?:)/, sol: true, next: "start" },
    { regex: /\$\{[^}]*\}/, token: "variable-2" },
    { regex: /(?:[^"$]|\$(?!\{))+/, token: "string" },
    { regex: /"/, token: "string", next: "start" },
  ],
  multiline: [
    // Only the """ that starts its line ends the text: any other is part of it.
    { regex: / *"""/, sol: true, token: "string", next: "start" },
    { regex: /\$\{[^}]*\}/, token: "variable-2" },
    { regex: /(?:[^$]|\$(?!\{))+/, token: "string" },
  ],
  meta: { lineComment: "//" },
});

const examples = window.vexExamples;
const select = document.getElementById("example");
const status = document.getElementById("status");
const errors = document.getElementById("errors");
const generated = document.getElementById("generated");
const cOutput = document.getElementById("c");

examples.forEach((example, index) => {
  const option = document.createElement("option");
  option.value = String(index);
  option.textContent = example.name;
  select.appendChild(option);
});

// Unicode-safe base64, for code in the address.
const encode = (text) => btoa(String.fromCharCode(...new TextEncoder().encode(text)));
const decode = (data) => new TextDecoder().decode(Uint8Array.from(atob(data), (c) => c.charCodeAt(0)));

function codeFromAddress() {
  const match = location.hash.match(/^#code=(.+)$/);
  if (!match) return null;
  try {
    return decode(decodeURIComponent(match[1]));
  } catch {
    return null;
  }
}

const editor = CodeMirror.fromTextArea(document.getElementById("code"), {
  mode: "vex",
  theme: "vex",
  lineNumbers: true,
  indentUnit: 4,
  tabSize: 4,
  indentWithTabs: false,
  matchBrackets: true,
  extraKeys: { Tab: (cm) => cm.replaceSelection("    ") },
});

let marks = [];

function clearMarks() {
  marks.forEach((clear) => clear());
  marks = [];
}

function showError(result) {
  status.className = "status error";
  generated.hidden = true;
  const found = result.errors || [result];
  status.textContent = found.length === 1 ? "1 error" : `${found.length} errors`;
  errors.replaceChildren(...found.map(showOneError));
}

// The name of an error, which opens the documentation about it when there is some.
function nameOf(error) {
  const name = document.createElement(error.documentation ? "a" : "span");
  name.className = "name";
  name.textContent = error.name;
  if (error.documentation) {
    name.href = error.documentation;
    name.target = "_blank";
    name.rel = "noopener";
    name.addEventListener("click", (event) => event.stopPropagation());
  }
  return name;
}

// One error of the list, with its line marked in the editor.
function showOneError(error) {
  const item = document.createElement("li");
  const where = document.createElement("div");
  where.className = "where";
  where.textContent = error.line > 0 ? `main.vex, line ${error.line}, column ${error.col}` : "main.vex";
  const message = document.createElement("p");
  message.className = "message";
  message.textContent = error.message;
  item.append(where, nameOf(error), message);

  if (error.line > 0) {
    const line = error.line - 1;
    const handle = editor.addLineClass(line, "background", "error-line");
    marks.push(() => editor.removeLineClass(handle, "background", "error-line"));
    // Underline the word the error points at.
    const text = editor.getLine(line) || "";
    const start = Math.max(0, error.col - 1);
    const word = text.slice(start).match(/^"[^"]*"?|^[\w.]+|^./);
    const end = start + (word ? word[0].length : 1);
    const mark = editor.markText({ line, ch: start }, { line, ch: end }, { className: "error-mark" });
    marks.push(() => mark.clear());
    item.addEventListener("click", () => {
      editor.focus();
      editor.setCursor({ line, ch: start });
    });
  }
  return item;
}

function showSuccess(result) {
  status.className = "status ok";
  status.textContent = "Ok";
  errors.replaceChildren();
  cOutput.textContent = result.c;
  generated.hidden = false;
}

const ran = document.getElementById("ran");
const output = document.getElementById("output");
const exit = document.getElementById("exit");
const runButton = document.getElementById("run");
const inputForm = document.getElementById("input");
const inputLine = document.getElementById("line");

// The program running, while it runs: how to give it a line of input, end its input, or stop it.
let running = null;

function printed(text, className) {
  if (output.classList.contains("empty")) {
    output.replaceChildren();
    output.classList.remove("empty");
  }
  const part = document.createElement("span");
  if (className) part.className = className;
  part.textContent = text;
  output.append(part);
  output.scrollTop = output.scrollHeight;
}

function finished(text, failed) {
  running = null;
  runButton.textContent = "Run";
  runButton.title = "Run the program (Ctrl+Enter)";
  inputForm.hidden = true;
  if (!output.childNodes.length) {
    output.textContent = "Nothing was printed.";
    output.classList.add("empty");
  }
  exit.textContent = text;
  exit.classList.toggle("failed", failed);
}

// Runs the program in the browser, without blocking the page: what it prints shows as it
// goes, a line of input is typed under it, and Stop ends it.
function run() {
  if (running) running.stop();
  running = null;
  const code = editor.getValue();
  clearMarks();
  const result = window.vexRun(code, {
    output: (text) => printed(text),
    input: () => {
      inputForm.hidden = false;
      inputLine.focus();
    },
    // What was typed without Enter stays in the field, for the next time it shows.
    noInput: () => {
      inputForm.hidden = true;
    },
    finish: (end) => {
      if (end.stopped !== undefined) {
        finished(end.stopped, true);
        return;
      }
      // What the program writes on its error output, when an error ended it.
      if (end.error !== null) printed(end.error + "\n", "failed");
      finished(`Exit code ${end.exit}` + (end.exit === 0 ? ": success" : ""), end.exit !== 0);
    },
  });
  if (!result.ok) {
    ran.hidden = true;
    showError(result);
    return;
  }
  running = result;
  errors.replaceChildren();
  output.replaceChildren();
  output.classList.remove("empty");
  inputForm.hidden = true;
  inputLine.value = "";
  exit.textContent = "Running…";
  exit.classList.remove("failed");
  runButton.textContent = "Stop";
  runButton.title = "Stop the program";
  ran.hidden = false;
}

function stop() {
  if (!running) return;
  running.stop();
  finished("Stopped.", true);
}

// A line typed for the program shows in its output, like in a terminal.
inputForm.addEventListener("submit", (event) => {
  event.preventDefault();
  if (!running) return;
  const line = inputLine.value;
  inputLine.value = "";
  inputForm.hidden = true;
  printed(line + "\n", "typed");
  running.send(line);
});
document.getElementById("end-input").addEventListener("click", () => {
  if (!running) return;
  inputForm.hidden = true;
  running.end();
  editor.focus();
});

runButton.addEventListener("click", () => {
  if (running) stop();
  else run();
  editor.focus();
});
editor.setOption("extraKeys", {
  ...editor.getOption("extraKeys"),
  "Ctrl-Enter": run,
  "Cmd-Enter": run,
});

function check() {
  const code = editor.getValue();
  // The output shown is the code's before this change: a program still running stops.
  if (running) stop();
  ran.hidden = true;
  clearMarks();
  const result = window.vexCheck(code);
  if (result.ok) showSuccess(result);
  else showError(result);
  history.replaceState(null, "", "#code=" + encodeURIComponent(encode(code)));
}

let timer;
editor.on("change", () => {
  clearTimeout(timer);
  timer = setTimeout(check, 250);
});

select.addEventListener("change", () => {
  editor.setValue(examples[Number(select.value)].code);
  editor.focus();
});

// Every program has one layout, and the compiler refuses another: Format rewrites it.
document.getElementById("format").addEventListener("click", () => {
  const code = editor.getValue();
  const result = window.vexFormat(code);
  if (!result.ok) {
    clearMarks();
    showError(result);
    return;
  }
  if (result.code !== code) {
    const cursor = editor.getCursor();
    editor.setValue(result.code);
    editor.setCursor({ line: Math.min(cursor.line, editor.lineCount() - 1), ch: cursor.ch });
  }
  editor.focus();
});

// The arrow next to Run opens the other actions.
const more = document.getElementById("more");
const menu = document.getElementById("menu");

function openMenu(open) {
  menu.hidden = !open;
  more.setAttribute("aria-expanded", String(open));
  if (open) menu.querySelector("button").focus();
}

more.addEventListener("click", () => openMenu(menu.hidden));
menu.addEventListener("click", () => openMenu(false));
document.addEventListener("click", (event) => {
  if (!menu.hidden && !menu.contains(event.target) && !more.contains(event.target)) openMenu(false);
});
document.addEventListener("keydown", (event) => {
  if (event.key === "Escape" && !menu.hidden) {
    openMenu(false);
    more.focus();
  }
});
menu.addEventListener("keydown", (event) => {
  if (event.key !== "ArrowDown" && event.key !== "ArrowUp") return;
  event.preventDefault();
  const items = [...menu.querySelectorAll("button")];
  const at = items.indexOf(document.activeElement);
  items[(at + (event.key === "ArrowDown" ? 1 : items.length - 1)) % items.length].focus();
});

const toast = document.getElementById("toast");
let toastTimer;
function showToast(text) {
  toast.textContent = text;
  toast.hidden = false;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => (toast.hidden = true), 2000);
}

document.getElementById("share").addEventListener("click", async () => {
  check();
  try {
    await navigator.clipboard.writeText(location.href);
    showToast("Link copied");
  } catch {
    showToast("Copy the address from the address bar");
  }
});

const shared = codeFromAddress();
if (shared === null) {
  editor.setValue(examples[0].code);
} else {
  const option = document.createElement("option");
  option.textContent = "Shared code";
  option.disabled = true;
  select.prepend(option);
  select.selectedIndex = 0;
  editor.setValue(shared);
}
check();

// The Vex extension's client for the language server: it starts `vexc --lsp`, sends it
// the .vex files as they are typed, shows the errors it finds and, in gray while Ctrl+Alt is held, the
// arguments that calls leave out, and asks it what can be written at the cursor, what the name under
// the mouse is, where it is declared, and to format.
// When the server cannot start or stops, it says so and starts it again by itself.
// It speaks the Language Server Protocol by hand, so the extension needs no npm package
// and VS Code runs it from its folder as it is.
const vscode = require("vscode");
const { spawn } = require("child_process");

const RESTART = "vex.restartLanguageServer";
const FIRST_DELAY = 2000;
const LONGEST_DELAY = 30000;
// A server that ran this long was fine: when it stops, that is a new problem to tell.
const STEADY = 60000;

// The one server, from its start until its process is gone, or null: a new one only starts
// when this is null, so there are never two.
let server = null;
let nextId = 1;
const pending = new Map();
const timers = new Map();
let diagnostics;
let status;
// Tells VS Code to ask again for what the calls leave out, once for all the files of a check.
let leftOutChanged;
let leftOutTimer;

// Starting again after a failure: when, how long to wait, and whether the user was told.
let retry;
let delay = FIRST_DELAY;
let told = false;
let restarting = null;
let closing = false;

const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

// Every message: a Content-Length header, a blank line, then the JSON in UTF-8.
function send(message) {
  if (!server || !server.process.stdin.writable) return;
  const body = Buffer.from(JSON.stringify({ jsonrpc: "2.0", ...message }), "utf8");
  server.process.stdin.write(`Content-Length: ${body.length}\r\n\r\n`);
  server.process.stdin.write(body);
}

// What happens in the editor is only sent to a server that answered "initialize": the
// documents already open by then are all sent at that moment.
function notify(method, params) {
  if (server && server.ready) send({ method, params });
}

function request(method, params) {
  const id = nextId++;
  return new Promise((resolve) => {
    pending.set(id, resolve);
    send({ id, method, params });
  });
}

let received = Buffer.alloc(0);

function receive(chunk) {
  received = Buffer.concat([received, chunk]);
  for (;;) {
    const end = received.indexOf("\r\n\r\n");
    if (end < 0) return;
    const header = /content-length:\s*(\d+)/i.exec(received.subarray(0, end).toString("ascii"));
    const length = header ? Number(header[1]) : 0;
    if (received.length < end + 4 + length) return;
    const body = received.subarray(end + 4, end + 4 + length).toString("utf8");
    received = received.subarray(end + 4 + length);
    handle(JSON.parse(body));
  }
}

function handle(message) {
  if (message.id !== undefined && pending.has(message.id)) {
    pending.get(message.id)(message.error ? null : message.result);
    pending.delete(message.id);
  } else if (message.method === "textDocument/publishDiagnostics") {
    const { uri, diagnostics: found } = message.params;
    diagnostics.set(
      vscode.Uri.parse(uri),
      found.map((d) => {
        const diagnostic = new vscode.Diagnostic(rangeOf(d.range), d.message, vscode.DiagnosticSeverity.Error);
        diagnostic.source = "vex";
        // The name of the error, which opens the documentation about it.
        if (d.codeDescription) diagnostic.code = { value: d.code, target: vscode.Uri.parse(d.codeDescription.href) };
        else diagnostic.code = d.code;
        // Code that can go, like an import never used: VS Code grays it out.
        if ((d.tags || []).includes(1)) diagnostic.tags = [vscode.DiagnosticTag.Unnecessary];
        return diagnostic;
      }),
    );
    askLeftOutAgain();
  }
}

function askLeftOutAgain() {
  clearTimeout(leftOutTimer);
  if (closing) return;
  leftOutTimer = setTimeout(() => leftOutChanged.fire(), 20);
}

// What this extension does with what can be written at the cursor: places to fill, and the
// signature of a function next to its name.
const CAPABILITIES = {
  textDocument: {
    completion: { completionItem: { snippetSupport: true, labelDetailsSupport: true } },
    hover: { contentFormat: ["markdown"] },
  },
};

const rangeOf = ({ start, end }) => new vscode.Range(start.line, start.character, end.line, end.character);
const editOf = (edit) => vscode.TextEdit.replace(rangeOf(edit.range), edit.newText);

function suggestionOf(found) {
  const { detail, description } = found.labelDetails || {};
  // The kinds of the protocol count from 1, those of VS Code from 0.
  const item = new vscode.CompletionItem({ label: found.label, detail, description }, found.kind - 1);
  const { range, newText } = found.textEdit;
  item.range = rangeOf(range);
  item.insertText = found.insertTextFormat === 2 ? new vscode.SnippetString(newText) : newText;
  item.sortText = found.sortText;
  item.filterText = found.filterText;
  item.additionalTextEdits = (found.additionalTextEdits || []).map(editOf);
  // A call that needs nothing, but can be given something: what it takes is shown at once, as
  // when its "(" is typed.
  if (newText.includes("($1)")) item.command = { command: "editor.action.triggerSuggest", title: "Suggest" };
  return item;
}

const isVex = (document) => document.languageId === "vex" && document.uri.scheme === "file";

function open(document) {
  if (!isVex(document)) return;
  notify("textDocument/didOpen", {
    textDocument: { uri: document.uri.toString(), languageId: "vex", version: document.version, text: document.getText() },
  });
}

// Sends the text as it is now: right away when formatting, a moment after typing otherwise.
function change(document) {
  clearTimeout(timers.get(document.uri.toString()));
  timers.delete(document.uri.toString());
  notify("textDocument/didChange", {
    textDocument: { uri: document.uri.toString(), version: document.version },
    contentChanges: [{ text: document.getText() }],
  });
}

function changeSoon(document) {
  if (!isVex(document)) return;
  clearTimeout(timers.get(document.uri.toString()));
  timers.set(document.uri.toString(), setTimeout(() => change(document), 200));
}

// Shows the server's state for the .vex files, so that a server that is not running does
// not look like a file without errors.
function show(state, detail) {
  const looks = {
    starting: { text: "$(loading~spin) Vex: starting", detail: "The Vex language server is starting: errors come once it runs." },
    running: { text: "$(check) Vex", detail: "The Vex language server is running." },
    failed: { text: "$(error) Vex: not running", detail, color: new vscode.ThemeColor("statusBarItem.errorBackground") },
  };
  const look = looks[state];
  status.text = look.text;
  status.tooltip = `${look.detail}\nClick to restart it.`;
  status.backgroundColor = look.color;
}

function showForVexFiles(editor) {
  if (editor && isVex(editor.document)) status.show();
  else status.hide();
}

// The command from the "vex.command" setting, run by the shell in the first folder of the
// workspace, with --lsp after it: "vexc", "/usr/local/bin/vexc", or a Docker command.
// ${workspaceFolder} in it is that folder.
function start() {
  clearTimeout(retry);
  if (server || closing) return;
  const folder = (vscode.workspace.workspaceFolders || [])[0];
  const cwd = folder ? folder.uri.fsPath : undefined;
  const command = (vscode.workspace.getConfiguration("vex").get("command") || "vexc")
    .split("${workspaceFolder}")
    .join(cwd || process.cwd());
  // In a group of its own, except on Windows, so that stopping it stops the shell and
  // everything the shell started.
  const child = spawn(`${command} --lsp`, { shell: true, cwd, detached: process.platform !== "win32" });
  const started = { process: child, command, said: "", ready: false, readySince: 0, stopped: null, ended: false };
  started.end = new Promise((resolve) => (started.resolveEnd = resolve));
  server = started;
  received = Buffer.alloc(0);
  // While it is tried again and again, the status keeps saying that it does not run.
  if (!told) show("starting");
  child.stdout.on("data", (chunk) => {
    if (server === started) receive(chunk);
  });
  child.stderr.on("data", (chunk) => {
    started.said = (started.said + chunk.toString("utf8")).slice(-2000);
  });
  // Writing to a server that just died fails here, instead of throwing: its end follows.
  child.stdin.on("error", () => {});
  child.on("error", (error) => {
    if (child.pid !== undefined) return;
    started.said = error.message;
    ended(started);
  });
  // "close" comes once nothing holds the server's output any more. When the shell exits
  // before what it started, that has to stop too.
  child.on("exit", () => kill(started));
  child.on("close", () => ended(started));
  request("initialize", { processId: process.pid, rootUri: null, capabilities: CAPABILITIES }).then((answer) => {
    if (!answer || started.stopped || started.ended) return;
    started.ready = true;
    started.readySince = Date.now();
    show("running");
    notify("initialized", {});
    vscode.workspace.textDocuments.forEach(open);
  });
}

// The server is gone: what it found may no longer be true, and nothing will answer.
function ended(gone) {
  if (gone.ended) return;
  gone.ended = true;
  gone.ready = false;
  server = null;
  pending.forEach((resolve) => resolve(null));
  pending.clear();
  diagnostics.clear();
  askLeftOutAgain();
  gone.resolveEnd();
  if (!gone.stopped) startAgainLater(gone);
}

// After a server that failed or stopped by itself: says so once, then tries again, waiting
// longer each time.
function startAgainLater(gone) {
  if (gone.readySince && Date.now() - gone.readySince >= STEADY) {
    delay = FIRST_DELAY;
    told = false;
  }
  const last = gone.said.trim().split("\n").pop().trim().replace(/\.$/, "");
  const reason = last ? `: ${last}` : "";
  const problem = gone.readySince
    ? `The Vex language server stopped${reason}.`
    : `Vex could not start "${gone.command} --lsp"${reason}.`;
  show("failed", `${problem}\nErrors are not checked. Vex keeps trying to start it.`);
  if (!told) {
    told = true;
    const advice = gone.readySince ? "" : ' Install vexc, or set "vex.command" to the command that runs it.';
    vscode.window
      .showErrorMessage(`${problem}${advice} Vex keeps trying to start it.`, "Restart Language Server")
      .then((choice) => {
        if (choice) restart();
      });
  }
  retry = setTimeout(start, delay);
  delay = Math.min(delay * 2, LONGEST_DELAY);
}

function signal(child, name) {
  try {
    if (process.platform === "win32") child.kill(name);
    else process.kill(-child.pid, name);
  } catch {
    // Already gone.
  }
}

async function kill(running) {
  if (running.ended) return;
  signal(running.process, "SIGTERM");
  await Promise.race([running.end, wait(2000)]);
  if (running.ended) return;
  signal(running.process, "SIGKILL");
  await Promise.race([running.end, wait(1000)]);
  ended(running);
}

// Stops the server on purpose, so it is not started again. Done once its process is gone.
function stop() {
  clearTimeout(retry);
  if (!server) return Promise.resolve();
  if (!server.stopped) server.stopped = stopServer(server);
  return server.stopped;
}

async function stopServer(running) {
  const wasReady = running.ready;
  running.ready = false;
  if (wasReady) await Promise.race([request("shutdown", null), wait(1000)]);
  if (running.ended) return;
  send({ method: "exit" });
  running.process.stdin.end();
  await Promise.race([running.end, wait(1000)]);
  await kill(running);
}

// Asked by the user, or after a change of "vex.command". Asked again while the server stops,
// it is the same restart: the command is read when the new server starts.
function restart() {
  if (!restarting) {
    delay = FIRST_DELAY;
    told = false;
    show("starting");
    restarting = stop().then(() => {
      restarting = null;
      start();
    });
  }
  return restarting;
}

function activate(context) {
  closing = false;
  diagnostics = vscode.languages.createDiagnosticCollection("vex");
  leftOutChanged = new vscode.EventEmitter();
  status = vscode.window.createStatusBarItem("vex.status", vscode.StatusBarAlignment.Right, 100);
  status.name = "Vex";
  status.command = RESTART;
  showForVexFiles(vscode.window.activeTextEditor);
  context.subscriptions.push(
    diagnostics,
    leftOutChanged,
    status,
    vscode.commands.registerCommand(RESTART, restart),
    vscode.window.onDidChangeActiveTextEditor(showForVexFiles),
    vscode.workspace.onDidOpenTextDocument(open),
    vscode.workspace.onDidChangeTextDocument((event) => changeSoon(event.document)),
    vscode.workspace.onDidSaveTextDocument((document) => {
      if (isVex(document)) notify("textDocument/didSave", { textDocument: { uri: document.uri.toString() } });
    }),
    vscode.workspace.onDidCloseTextDocument((document) => {
      if (!isVex(document)) return;
      clearTimeout(timers.get(document.uri.toString()));
      timers.delete(document.uri.toString());
      notify("textDocument/didClose", { textDocument: { uri: document.uri.toString() } });
    }),
    vscode.languages.registerDocumentFormattingEditProvider("vex", {
      provideDocumentFormattingEdits(document) {
        if (!server || !server.ready) return [];
        change(document);
        return request("textDocument/formatting", {
          textDocument: { uri: document.uri.toString() },
          options: { tabSize: 4, insertSpaces: true },
        }).then((edits) => (edits || []).map(editOf));
      },
    }),
    vscode.languages.registerCompletionItemProvider(
      "vex",
      {
        provideCompletionItems(document, position) {
          if (!server || !server.ready || !isVex(document)) return [];
          if (timers.has(document.uri.toString())) change(document);
          return request("textDocument/completion", {
            textDocument: { uri: document.uri.toString() },
            position: { line: position.line, character: position.character },
          }).then((found) => (found ? found.items : []).map(suggestionOf));
        },
      },
      ".",
      "(",
      ",",
      "{",
    ),
    vscode.languages.registerHoverProvider("vex", {
      provideHover(document, position) {
        if (!server || !server.ready || !isVex(document)) return null;
        if (timers.has(document.uri.toString())) change(document);
        return request("textDocument/hover", {
          textDocument: { uri: document.uri.toString() },
          position: { line: position.line, character: position.character },
        }).then((found) => found && new vscode.Hover(new vscode.MarkdownString(found.contents.value), rangeOf(found.range)));
      },
    }),
    vscode.languages.registerDefinitionProvider("vex", {
      provideDefinition(document, position) {
        if (!server || !server.ready || !isVex(document)) return null;
        // The place can be in another file that was just typed in.
        vscode.workspace.textDocuments.filter((other) => timers.has(other.uri.toString())).forEach(change);
        return request("textDocument/definition", {
          textDocument: { uri: document.uri.toString() },
          position: { line: position.line, character: position.character },
        }).then((found) => found && new vscode.Location(vscode.Uri.parse(found.uri), rangeOf(found.range)));
      },
    }),
    vscode.languages.registerInlayHintsProvider("vex", {
      onDidChangeInlayHints: leftOutChanged.event,
      provideInlayHints(document, range) {
        if (!server || !server.ready || !isVex(document)) return [];
        // The places are those of the text as it is now.
        if (timers.has(document.uri.toString())) change(document);
        return request("textDocument/inlayHint", {
          textDocument: { uri: document.uri.toString() },
          range: {
            start: { line: range.start.line, character: range.start.character },
            end: { line: range.end.line, character: range.end.character },
          },
        }).then((hints) =>
          (hints || []).map(
            (h) => new vscode.InlayHint(new vscode.Position(h.position.line, h.position.character), h.label, vscode.InlayHintKind.Parameter),
          ),
        );
      },
    }),
    vscode.workspace.onDidChangeConfiguration((event) => {
      if (event.affectsConfiguration("vex.command")) restart();
    }),
  );
  start();
}

function deactivate() {
  closing = true;
  clearTimeout(leftOutTimer);
  return stop();
}

module.exports = { activate, deactivate };

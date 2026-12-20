// The Vex extension's client for the language server: it starts `vexc --lsp`, sends it
// the .vex files as they are typed, shows the errors it finds, and asks it to format.
// It speaks the Language Server Protocol by hand, so the extension needs no npm package
// and installs by copying its folder.
const vscode = require("vscode");
const { spawn } = require("child_process");

let server = null;
let received = Buffer.alloc(0);
let nextId = 1;
const pending = new Map();
const timers = new Map();
let diagnostics;
let stopping = false;

// Every message: a Content-Length header, a blank line, then the JSON in UTF-8.
function send(message) {
  if (!server) return;
  const body = Buffer.from(JSON.stringify({ jsonrpc: "2.0", ...message }), "utf8");
  server.stdin.write(`Content-Length: ${body.length}\r\n\r\n`);
  server.stdin.write(body);
}

function notify(method, params) {
  send({ method, params });
}

function request(method, params) {
  const id = nextId++;
  return new Promise((resolve) => {
    pending.set(id, resolve);
    send({ id, method, params });
  });
}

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
        const range = new vscode.Range(d.range.start.line, d.range.start.character, d.range.end.line, d.range.end.character);
        const diagnostic = new vscode.Diagnostic(range, d.message, vscode.DiagnosticSeverity.Error);
        diagnostic.source = "vex";
        return diagnostic;
      }),
    );
  }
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

function start(context) {
  const command = vscode.workspace.getConfiguration("vex").get("path") || "vexc";
  stopping = false;
  server = spawn(command, ["--lsp"]);
  server.stdout.on("data", receive);
  server.stderr.on("data", () => {});
  server.on("error", () => {
    server = null;
    vscode.window.showErrorMessage(
      `Vex could not start "${command} --lsp". Install vexc, or set "vex.path" to where it is.`,
    );
  });
  server.on("exit", () => {
    const wasRunning = server !== null;
    server = null;
    if (wasRunning && !stopping) vscode.window.showErrorMessage("The Vex language server stopped.");
  });
  request("initialize", { processId: process.pid, rootUri: null, capabilities: {} }).then(() => {
    notify("initialized", {});
    vscode.workspace.textDocuments.forEach(open);
  });
}

function activate(context) {
  diagnostics = vscode.languages.createDiagnosticCollection("vex");
  context.subscriptions.push(
    diagnostics,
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
        if (!server) return [];
        change(document);
        return request("textDocument/formatting", {
          textDocument: { uri: document.uri.toString() },
          options: { tabSize: 4, insertSpaces: true },
        }).then((edits) =>
          (edits || []).map((e) =>
            vscode.TextEdit.replace(
              new vscode.Range(e.range.start.line, e.range.start.character, e.range.end.line, e.range.end.character),
              e.newText,
            ),
          ),
        );
      },
    }),
    vscode.workspace.onDidChangeConfiguration((event) => {
      if (event.affectsConfiguration("vex.path")) stop().then(() => start(context));
    }),
  );
  start(context);
}

function stop() {
  if (!server) return Promise.resolve();
  stopping = true;
  const running = server;
  return Promise.race([request("shutdown", null), new Promise((resolve) => setTimeout(resolve, 1000))]).then(() => {
    notify("exit", null);
    running.kill();
    server = null;
  });
}

function deactivate() {
  return stop();
}

module.exports = { activate, deactivate };

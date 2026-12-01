const vscode = require('vscode');
const fs = require('fs');
const os = require('os');
const path = require('path');

const DIR = path.join(os.homedir(), '.touchdev');
const STATE_FILE = path.join(DIR, 'vscode-state.json');
const COMMAND_FILE = path.join(DIR, 'vscode-command.json');

// Only these actions can be triggered from the Touch Bar app.
const COMMANDS = {
  run: 'workbench.action.debug.run',
  debug: 'workbench.action.debug.start',
  stop: 'workbench.action.debug.stop',
  restart: 'workbench.action.debug.restart',
  resume: 'workbench.action.debug.continue',
  pause: 'workbench.action.debug.pause',
  stepOver: 'workbench.action.debug.stepOver',
  stepInto: 'workbench.action.debug.stepInto',
  stepOut: 'workbench.action.debug.stepOut',
};

function activate(context) {
  fs.mkdirSync(DIR, { recursive: true, mode: 0o700 });

  let focused = vscode.window.state.focused;
  const sessions = new Map(); // session.id -> { debugging, paused }
  let tasks = 0;
  let lastCommandId = 0;
  try { lastCommandId = JSON.parse(fs.readFileSync(COMMAND_FILE, 'utf8')).id || 0; } catch (_) {}

  function snapshot() {
    const list = [...sessions.values()];
    return {
      running: list.length > 0 || tasks > 0,
      debugging: list.some((s) => s.debugging),
      paused: list.some((s) => s.paused),
    };
  }

  function publish() {
    if (!focused) return;
    const payload = JSON.stringify({ ...snapshot(), ts: Date.now() });
    fs.writeFile(STATE_FILE, payload, () => {});
  }

  context.subscriptions.push(
    vscode.window.onDidChangeWindowState((state) => {
      focused = state.focused;
      publish();
    }),
    vscode.debug.onDidStartDebugSession((session) => {
      const noDebug = !!(session.configuration && session.configuration.noDebug);
      sessions.set(session.id, { debugging: !noDebug, paused: false });
      publish();
    }),
    vscode.debug.onDidTerminateDebugSession((session) => {
      sessions.delete(session.id);
      publish();
    }),
    vscode.tasks.onDidStartTaskProcess(() => { tasks += 1; publish(); }),
    vscode.tasks.onDidEndTaskProcess(() => { tasks = Math.max(0, tasks - 1); publish(); }),
    // Tracks the debug adapter protocol to know when the program is paused on a breakpoint.
    vscode.debug.registerDebugAdapterTrackerFactory('*', {
      createDebugAdapterTracker(session) {
        const mark = (paused) => {
          const entry = sessions.get(session.id);
          if (entry && entry.paused !== paused) { entry.paused = paused; publish(); }
        };
        return {
          onDidSendMessage(message) {
            if (message.type !== 'event') return;
            if (message.event === 'stopped') mark(true);
            else if (message.event === 'continued') mark(false);
          },
          onWillReceiveMessage(message) {
            if (message.type === 'request' && ['continue', 'next', 'stepIn', 'stepOut'].includes(message.command)) {
              mark(false);
            }
          },
        };
      },
    }),
  );

  const heartbeat = setInterval(publish, 2000);
  context.subscriptions.push({ dispose: () => clearInterval(heartbeat) });

  fs.watchFile(COMMAND_FILE, { interval: 150 }, () => {
    if (!focused) return;
    let request;
    try { request = JSON.parse(fs.readFileSync(COMMAND_FILE, 'utf8')); } catch (_) { return; }
    if (!request || typeof request.id !== 'number' || request.id <= lastCommandId) return;
    lastCommandId = request.id;
    const command = COMMANDS[request.action];
    if (command) vscode.commands.executeCommand(command);
  });
  context.subscriptions.push({ dispose: () => fs.unwatchFile(COMMAND_FILE) });

  publish();
}

function deactivate() {}

module.exports = { activate, deactivate };

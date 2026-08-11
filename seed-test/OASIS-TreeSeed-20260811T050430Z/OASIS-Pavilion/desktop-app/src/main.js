const { app, BrowserWindow, shell } = require('electron');
const { spawn } = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');
const net = require('node:net');

const CONTROL_ROOM_URL = 'http://127.0.0.1:7888/';
let controlRoomProcess = null;

function getProjectRoot() {
  if (app.isPackaged) {
    return path.resolve(process.resourcesPath);
  }

  return path.resolve(__dirname, '..', '..');
}

function resolvePowerShell() {
  const candidates = [
    path.join(process.env.ProgramFiles || 'C:\\Program Files', 'PowerShell', '7', 'pwsh.exe'),
    'pwsh.exe',
    'powershell.exe'
  ];

  for (const candidate of candidates) {
    try {
      if (candidate.includes(':') && fs.existsSync(candidate)) {
        return candidate;
      }
      const resolved = spawnSyncLookup(candidate);
      if (resolved) {
        return resolved;
      }
    } catch {
      // Ignore and try the next candidate.
    }
  }

  throw new Error('PowerShell 7 or Windows PowerShell is required to start the Control Room server.');
}

function spawnSyncLookup(command) {
  const which = process.platform === 'win32' ? 'where' : 'which';
  try {
    const result = require('node:child_process').spawnSync(which, [command], { encoding: 'utf8' });
    if (result.status === 0) {
      return result.stdout.split(/\r?\n/).find(Boolean);
    }
  } catch {
    // Ignore lookup failures.
  }
  return null;
}

function waitForPort(host, port, timeoutMs = 30000) {
  return new Promise((resolve, reject) => {
    const deadline = Date.now() + timeoutMs;

    function probe() {
      const socket = net.createConnection({ host, port });
      socket.once('connect', () => {
        socket.end();
        resolve(true);
      });
      socket.once('error', () => {
        socket.destroy();
        if (Date.now() >= deadline) {
          reject(new Error('Control Room did not become ready in time.'));
          return;
        }
        setTimeout(probe, 250);
      });
    }

    probe();
  });
}

function startControlRoomServer() {
  const root = getProjectRoot();
  const powerShell = resolvePowerShell();
  const scriptPath = app.isPackaged
    ? path.join(process.resourcesPath, 'runtime', 'Start-OASISControlRoom.ps1')
    : path.join(root, 'runtime', 'Start-OASISControlRoom.ps1');

  const args = ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', scriptPath];
  controlRoomProcess = spawn(powerShell, args, {
    stdio: 'ignore',
    windowsHide: true
  });

  controlRoomProcess.unref();
  return controlRoomProcess;
}

async function createWindow() {
  let serverStarted = false;

  try {
    await waitForPort('127.0.0.1', 7888, 1000);
  } catch {
    startControlRoomServer();
    serverStarted = true;
    await waitForPort('127.0.0.1', 7888, 30000);
  }

  const window = new BrowserWindow({
    width: 1440,
    height: 960,
    minWidth: 1100,
    minHeight: 720,
    backgroundColor: '#05080b',
    title: 'OASIS Control Room',
    webPreferences: {
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: true
    }
  });

  window.removeMenu();
  window.webContents.setWindowOpenHandler(({ url }) => {
    if (url.startsWith(CONTROL_ROOM_URL)) {
      return { action: 'allow' };
    }
    shell.openExternal(url);
    return { action: 'deny' };
  });

  await window.loadURL(CONTROL_ROOM_URL);
}

app.setAppUserModelId('com.oasis.controlroom');
app.whenReady().then(() => {
  createWindow().catch((error) => {
    console.error(error);
    app.exit(1);
  });

  app.on('activate', () => {
    if (BrowserWindow.getAllWindows().length === 0) {
      createWindow().catch((error) => {
        console.error(error);
        app.exit(1);
      });
    }
  });
});

app.on('window-all-closed', () => {
  if (process.platform !== 'darwin') {
    app.quit();
  }
});

function stopControlRoomServer() {
  if (controlRoomProcess && !controlRoomProcess.killed) {
    try {
      controlRoomProcess.kill();
    } catch {
      // Ignore cleanup failures on exit.
    }
  }
}

app.on('before-quit', stopControlRoomServer);

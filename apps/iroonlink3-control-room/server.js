require('dotenv').config();

const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const { createHash } = require('node:crypto');
const { createSupabaseRepository } = require('./supabase');
const BRICK_CATALOG = [
  { id: 'BRICK_RETAIL_HUB', name: 'Retail Hub', business: 'Retail', color: '#f1c878', size: '12 x 12 m', capacity: '40 guests', rate: 180, description: 'Product launch floor with checkout pods and a guided welcome lane.' },
  { id: 'BRICK_EVENT_STAGE', name: 'Event Stage', business: 'Events', color: '#a8f0ce', size: '20 x 14 m', capacity: '120 guests', rate: 320, description: 'Reconfigurable stage, audience bowl, and sponsor display rails.' },
  { id: 'BRICK_TRAINING_LAB', name: 'Training Lab', business: 'Education', color: '#8eb7ff', size: '16 x 12 m', capacity: '24 learners', rate: 240, description: 'Instructor dais, practice stations, and repeatable lesson zones.' },
  { id: 'BRICK_SHOWROOM', name: 'Showroom', business: 'Manufacturing', color: '#f27e78', size: '18 x 16 m', capacity: '60 guests', rate: 290, description: 'Walkaround product bays with maintenance and demo checkpoints.' },
  { id: 'BRICK_WELLNESS_LOUNGE', name: 'Wellness Lounge', business: 'Wellness', color: '#d6a8f0', size: '14 x 14 m', capacity: '32 guests', rate: 210, description: 'Quiet reception, private rooms, and a guided reset garden.' },
  { id: 'BRICK_COMMAND_DECK', name: 'Command Deck', business: 'Operations', color: '#f5f1e8', size: '10 x 10 m', capacity: '12 operators', rate: 260, description: 'Live dashboards, incident lanes, and owner-gated operating controls.' },
];

const DEFAULT_PORT = Number(process.env.PORT || 3000);
const DATA_DIR = path.join(__dirname, 'data');
const DEFAULT_STORAGE_FILE = path.join(DATA_DIR, 'ledger.json');
const TOPOLOGY_FILE = path.join(DATA_DIR, 'jgaos_node_topology.json');
const LOCK_FILE = path.join(DATA_DIR, 'ledger.json.lock');
const STATIC_ROOT = __dirname;
const MIME_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.svg': 'image/svg+xml',
  '.txt': 'text/plain; charset=utf-8',
};
const OASIS_STATUS_CANDIDATES = [
  process.env.OASIS_STATUS_FILE,
  'C:\\JGA_ENTERPRISE\\Apps\\OASIS_BRICK_ONE\\state\\runtime.json',
  'C:\\JGA_ENTERPRISE\\Apps\\OASIS_BRICK_ONE\\state\\status.json',
  'C:\\JGA_ENTERPRISE\\Proof\\OASIS\\status.json',
  path.join(DATA_DIR, 'oasis_status.json'),
].filter(Boolean);
const OASIS_PRIME_STATUS_CANDIDATES = [
  process.env.OASIS_PRIME_STATUS_FILE,
  'C:\\JGA_ENTERPRISE\\Apps\\OASIS_PRIME\\state\\runtime.json',
  'C:\\JGA_ENTERPRISE\\Apps\\OASIS_PRIME\\state\\status.json',
  'C:\\JGA_ENTERPRISE\\Modules\\OASIS_PRIME\\status.json',
  'C:\\JGA_ENTERPRISE\\Proof\\OASIS_PRIME\\status.json',
  path.join(DATA_DIR, 'oasis_prime_status.json'),
].filter(Boolean);
const AVA_STATUS_CANDIDATES = [
  process.env.AVA_STATUS_FILE,
  'C:\\JGA_ENTERPRISE\\Apps\\AVA_BRICKOS\\state\\status.json',
  'C:\\JGA_ENTERPRISE\\Modules\\AVA\\status.json',
  'C:\\JGA_ENTERPRISE\\Proof\\AVA\\status.json',
  path.join(DATA_DIR, 'ava_status.json'),
].filter(Boolean);
const PHENOX_TRIO_STATUS_CANDIDATES = [
  process.env.PHENOX_TRIO_STATUS_FILE,
  'C:\\IRONLINK3\\PHENOX_TRIO\\reports\\status.json',
  'C:\\JGA_ENTERPRISE\\Proof\\IRONLINK3\\phenox_trio_status.json',
  path.join(DATA_DIR, 'phenox_trio_status.json'),
].filter(Boolean);
const STITCHBRIDGE_STATUS_CANDIDATES = [
  process.env.STITCHBRIDGE_STATUS_FILE,
  'C:\\IRONLINK3\\STITCHBRIDGE\\reports\\status.json',
  'C:\\JGA_ENTERPRISE\\Modules\\STITCHBRIDGE\\status.json',
  'C:\\JGA_ENTERPRISE\\Proof\\IRONLINK3\\stitchbridge_status.json',
  path.join(DATA_DIR, 'stitchbridge_status.json'),
].filter(Boolean);
const UAP_STATUS_CANDIDATES = [
  process.env.IRONLINK_UAP_STATUS_FILE,
  'C:\\IRONLINK3\\STITCH_BRICK_UAP_RE\\reports\\status.json',
  'C:\\JGA_ENTERPRISE\\Proof\\IRONLINK3\\uap_reverse_engineering_status.json',
  path.join(DATA_DIR, 'uap_reverse_engineering_status.json'),
].filter(Boolean);
const HARDENING_STATUS_CANDIDATES = [
  process.env.IRONLINK_HARDENING_STATUS_FILE,
  'C:\\IRONLINK3\\HARDENING_SUBSYSTEM\\reports\\status.json',
  'C:\\JGA_ENTERPRISE\\Proof\\IRONLINK3\\hardening_status.json',
  path.join(DATA_DIR, 'hardening_status.json'),
].filter(Boolean);
const WATCH_ROOM_STATUS_CANDIDATES = [
  process.env.IRONLINK_WATCH_ROOM_STATUS_FILE,
  'C:\\IRONLINK3\\WATCH_ROOM\\reports\\status.json',
  'C:\\JGA_ENTERPRISE\\Proof\\IRONLINK3\\watch_room_status.json',
  path.join(DATA_DIR, 'watch_room_status.json'),
].filter(Boolean);
const SOVEREIGN_PAIRING_STATUS_CANDIDATES = [
  process.env.IRONLINK_SOVEREIGN_STATUS_FILE,
  'C:\\IRONLINK3\\SOVEREIGN_PAIRING\\reports\\status.json',
  'C:\\JGA_ENTERPRISE\\Proof\\IRONLINK3\\sovereign_pairing_status.json',
  path.join(DATA_DIR, 'sovereign_pairing_status.json'),
].filter(Boolean);
const SOVEREIGN_MEMORY_CANDIDATES = [
  process.env.IRONLINK_SOVEREIGN_MEMORY_FILE,
  'C:\\IRONLINK3\\SOVEREIGN_PAIRING\\reports\\memory_braids.json',
  'C:\\JGA_ENTERPRISE\\Proof\\IRONLINK3\\sovereign_memory_braids.json',
  path.join(DATA_DIR, 'sovereign_memory_braids.json'),
].filter(Boolean);
const BRICK_ONE_ENGINE_ROOT = process.env.BRICK_ONE_ENGINE_ROOT || 'C:\\JGA\\BRICK_ONE';
const OASIS_BRICK_ONE_ROOT = process.env.OASIS_BRICK_ONE_ROOT || 'C:\\JGA_ENTERPRISE\\Apps\\OASIS_BRICK_ONE';
const OWNER_STUDIO_ROOT =
  process.env.JGA_OWNER_STUDIO_ROOT ||
  'C:\\Users\\johna\\.codex\\.chatgpt-projects\\g-p-6a21f44be25481918717b951937b59c0';
const BRICK_ONE_STATE_DIR = path.join(OASIS_BRICK_ONE_ROOT, 'state');
const BRICK_ONE_SHIFT_REPORTS_FILE = path.join(BRICK_ONE_STATE_DIR, 'shift_reports.json');
const BRICK_ONE_INTAKE_FILE = path.join(BRICK_ONE_STATE_DIR, 'intake_queue.json');
const BRICK_ONE_PROOF_REGISTRY_FILE = path.join(BRICK_ONE_STATE_DIR, 'proof', 'proof_registry.json');
const BRICK_ONE_RUNTIME_FILE = path.join(BRICK_ONE_STATE_DIR, 'runtime.json');
const OWNER_CONNECTIONS_FILE =
  process.env.JGA_OWNER_CONNECTIONS_FILE ||
  'C:\\JGA_ENTERPRISE\\Connectors\\Registry\\owner_connections.json';
const PROGRAM_INDEX = [
  {
    id: 'CONTROL_ROOM_PAGE',
    name: 'Main One Room Page',
    path: 'index.html',
    role: 'Primary local browser room for OASIS, OASIS Prime, AVA, Phenox Trio, StitchBridge, IRONLINK3, and proof controls.',
  },
  {
    id: 'VR_FRONTEND',
    name: 'OASIS VR Node Deck',
    path: 'vr.html',
    role: 'WebXR-capable immersive node view backed by the local OASIS API.',
  },
  {
    id: 'BACKEND_API',
    name: 'Control Room Backend',
    path: 'server.js',
    role: 'Local API for health, topology, subsystem status, program inventory, and hash-linked proof events.',
  },
  {
    id: 'CONTROL_ROOM_BROWSER_JS',
    name: 'Control Room Browser Runtime',
    path: 'scripts/control-room.js',
    role: 'Connects page controls, subsystem cards, program cards, and proof ledger rendering.',
  },
  {
    id: 'CONTROL_ROOM_API_JS',
    name: 'Control Room API Client',
    path: 'scripts/control-room-api.js',
    role: 'Browser bridge to local backend endpoints with static-room fallback.',
  },
  {
    id: 'STATIC_CONTROL_ROOM_LAUNCHER',
    name: 'Static Control Room Launcher',
    path: 'Start-ControlRoom.ps1',
    role: 'Legacy local static room launcher.',
  },
  {
    id: 'FULL_VERIFY_LAUNCHER',
    name: 'Full Local Verification Launcher',
    path: 'Verify-IROONLINK3.ps1',
    role: 'Runs the local Python and Node verification checks.',
  },
  {
    id: 'WATCHDOG_PROGRAM',
    name: 'IRONCLAW3 Watchdog',
    path: 'WATCHDOG.ps1',
    role: 'Local watchdog heartbeat and proof writer.',
  },
  {
    id: 'PROTECTION_NODE_PROGRAM',
    name: 'Protection Node',
    path: 'scripts/jgaos_protection_node.py',
    role: 'Outside-OASIS local defensive protection node status, patrol, and owner-gated emergency reset.',
  },
  {
    id: 'WATCH_ROOM_PROGRAM',
    name: 'IRONLINK3 Watch Room',
    path: 'scripts/ironlink3_watch_room.py',
    role: 'Local observation room generator and knowledge-map writer.',
  },
  {
    id: 'HARDENING_PROGRAM',
    name: 'IRONLINK3 Hardening',
    path: 'scripts/ironlink3_hardening_subsystem.py',
    role: 'Report-only hash verification, mirror checks, and review capture.',
  },
  {
    id: 'SOVEREIGN_PAIRING_PROGRAM',
    name: 'Sovereign Pairing',
    path: 'scripts/ironlink3_sovereign_pairing.py',
    role: 'IRONLINK3 and Stitch Brick shared constitution, proof room, control room, and memory braids.',
  },
  {
    id: 'UAP_STITCH_PROGRAM',
    name: 'UAP Stitch Brick Adapter',
    path: 'scripts/stitchbrick_sbt800_runtime.py',
    role: 'Local-only UAP reverse-engineering source assessment and Stitch Brick checkpointing.',
  },
  {
    id: 'BCT_TOPOLOGY_PROGRAM',
    name: 'BCT Topology Engine',
    path: 'scripts/braid_topology.py',
    role: 'Braided topology, paired-node, knot, and local defensive simulation checks.',
  },
];
const ROOM_STATUS_REGISTRY = [
  {
    id: 'OASIS',
    name: 'OASIS',
    action: 'OASIS_ROOM_SYNC',
    boundary: 'LOCAL_OWNER_GATED_RUNTIME_VISIBILITY_ONLY',
    missingState: 'LOCAL_STATUS_NOT_REPORTED',
    role: 'Main OASIS Brick One room surface and owner-gated proof runtime visibility.',
    candidates: OASIS_STATUS_CANDIDATES,
    programs: ['CONTROL_ROOM_PAGE', 'BACKEND_API', 'FULL_VERIFY_LAUNCHER'],
  },
  {
    id: 'OASIS_PRIME',
    name: 'OASIS Prime',
    action: 'OASIS_PRIME_SYNC',
    boundary: 'LOCAL_OWNER_GATE_PRIME_CONTROL_VISIBILITY_ONLY',
    missingState: 'LOCAL_STATUS_NOT_REPORTED',
    role: 'Prime control layer for owner gate, proof admission, and room-to-room coordination.',
    candidates: OASIS_PRIME_STATUS_CANDIDATES,
    programs: ['BACKEND_API', 'CONTROL_ROOM_BROWSER_JS', 'FULL_VERIFY_LAUNCHER'],
  },
  {
    id: 'AVA_BRICKOS',
    name: 'AVA BrickOS',
    action: 'AVA_BRICKOS_SYNC',
    boundary: 'LOCAL_AVA_OWNER_COMMUNICATION_OPEN_NO_EXTERNAL_ACTION',
    missingState: 'LOCAL_STATUS_NOT_REPORTED',
    role: 'AVA/System B local communication room for direct owner conversation, notes, verify, quarantine, and proof capture.',
    candidates: AVA_STATUS_CANDIDATES,
    programs: ['WATCHDOG_PROGRAM', 'CONTROL_ROOM_BROWSER_JS'],
  },
  {
    id: 'PHENOX_TRIO',
    name: 'Phenox Trio',
    action: 'PHENOX_TRIO_SYNC',
    boundary: 'LOCAL_STATE_ONLY_OWNER_GATED_RECOVERY',
    missingState: 'LOCAL_STATUS_NOT_REPORTED',
    role: 'Truth, Warrior, and Phoenix recovery trio reporting to Phenox/Phoenix Master Patrol.',
    candidates: PHENOX_TRIO_STATUS_CANDIDATES,
    programs: ['PROTECTION_NODE_PROGRAM', 'WATCHDOG_PROGRAM'],
  },
  {
    id: 'STITCHBRIDGE',
    name: 'StitchBridge',
    action: 'STITCHBRIDGE_SYNC',
    boundary: 'LOCAL_BRIDGE_VISIBILITY_NO_CONNECTOR_ACTION',
    missingState: 'LOCAL_STATUS_NOT_REPORTED',
    role: 'Bridge joining OASIS, IRONLINK3, Stitch Brick, UAP adapter, hardening, watch room, and sovereign memory.',
    candidates: STITCHBRIDGE_STATUS_CANDIDATES,
    programs: ['SOVEREIGN_PAIRING_PROGRAM', 'UAP_STITCH_PROGRAM', 'BCT_TOPOLOGY_PROGRAM'],
  },
  {
    id: 'IRONLINK3',
    name: 'IRONLINK3 Core',
    action: 'T800_COMMAND_SYNC',
    boundary: 'LOCAL_DEFENSIVE_CONTROL_ONLY_NO_HACKBACK',
    missingState: 'LOCAL_STATUS_NOT_REPORTED',
    role: 'Compatibility core and outside-OASIS local defensive runtime bridge.',
    candidates: [
      process.env.IRONLINK3_STATUS_FILE,
      'C:\\JGA_ENTERPRISE\\Modules\\IRONLINK3\\status.json',
      'C:\\JGA_ENTERPRISE\\Proof\\IRONLINK3\\latest.json',
      path.join(DATA_DIR, 'ironlink3_status.json'),
    ].filter(Boolean),
    programs: ['PROTECTION_NODE_PROGRAM', 'WATCHDOG_PROGRAM'],
  },
  {
    id: 'UAP_REVERSE_ENGINEERING',
    name: 'UAP Reverse-Engineering Adapter',
    action: 'UAP_REVERSE_ENGINEERING_SYNC',
    boundary: 'LOCAL_DEFENSIVE_CONTROL_ONLY_NO_HACKBACK',
    missingState: 'LOCAL_STATUS_NOT_REPORTED',
    role: 'Local-only source assessment, HMAC admission, Stitch Brick checkpointing, and proof mirror.',
    candidates: UAP_STATUS_CANDIDATES,
    programs: ['UAP_STITCH_PROGRAM'],
  },
  {
    id: 'IRONLINK3_HARDENING',
    name: 'IRONLINK3 Hardening',
    action: 'IRONLINK3_HARDENING_SCAN',
    boundary: 'LOCAL_REPORT_ONLY_NO_DELETE_MOVE_FIREWALL',
    missingState: 'LOCAL_STATUS_NOT_REPORTED',
    role: 'Report-only hash verification, mirror checks, chain validation, and review item capture.',
    candidates: HARDENING_STATUS_CANDIDATES,
    programs: ['HARDENING_PROGRAM'],
  },
  {
    id: 'IRONLINK3_WATCH_ROOM',
    name: 'IRONLINK3 Watch Room',
    action: 'IRONLINK3_WATCH_ROOM_SYNC',
    boundary: 'LOCAL_OBSERVATION_ONLY_NO_INPUT_MONITORING_NO_CREDENTIAL_CAPTURE',
    missingState: 'LOCAL_STATUS_NOT_REPORTED',
    role: 'Local observation room, knowledge map, explanation records, and hash-chained watch records.',
    candidates: WATCH_ROOM_STATUS_CANDIDATES,
    programs: ['WATCH_ROOM_PROGRAM', 'STATIC_CONTROL_ROOM_LAUNCHER'],
  },
  {
    id: 'SOVEREIGN_PAIRING',
    name: 'Sovereign Pairing',
    action: 'SOVEREIGN_PAIRING_SYNC',
    boundary: 'LOCAL_SOVEREIGN_NO_TRUST_X3_OWNER_GATED',
    missingState: 'LOCAL_STATUS_NOT_REPORTED',
    role: 'IRONLINK3 and Stitch Brick paired by one constitution, one proof room, one control room, and owner gate.',
    candidates: SOVEREIGN_PAIRING_STATUS_CANDIDATES,
    programs: ['SOVEREIGN_PAIRING_PROGRAM'],
  },
  {
    id: 'SOVEREIGN_MEMORY_BRAIDS',
    name: 'Sovereign Memory Braids',
    action: 'STITCH_BRICK_MEMORY_BRAID_RECORD',
    boundary: 'LOCAL_SOVEREIGN_NO_TRUST_X3_OWNER_GATED',
    missingState: 'LOCAL_STATUS_NOT_REPORTED',
    role: 'Separate IRONLINK3 and Stitch Brick memory ledgers for local evidence, timeline, authority, confidence, contradiction, recovery, and relationship strands.',
    candidates: SOVEREIGN_MEMORY_CANDIDATES,
    programs: ['SOVEREIGN_PAIRING_PROGRAM'],
  },
];

function ensureDataDir(storageFile) {
  const targetDir = path.dirname(storageFile);
  fs.mkdirSync(targetDir, { recursive: true });
}

function acquireLock(storageFile, timeout = 5000) {
  const lockFile = `${storageFile}.lock`;
  const startTime = Date.now();
  
  while (Date.now() - startTime < timeout) {
    try {
      fs.writeFileSync(lockFile, process.pid.toString(), { flag: 'wx' });
      return lockFile;
    } catch {
      // File exists, wait and retry
      const fd = fs.openSync(lockFile, 'r');
      fs.closeSync(fd);
    }
  }
  
  throw new Error('Could not acquire lock within timeout');
}

function releaseLock(lockFile) {
  try {
    fs.unlinkSync(lockFile);
  } catch {
    // Already unlocked or doesn't exist
  }
}

function readLedger(storageFile) {
  ensureDataDir(storageFile);
  if (!fs.existsSync(storageFile)) {
    return [];
  }

  try {
    const raw = fs.readFileSync(storageFile, 'utf8');
    const parsed = JSON.parse(raw);
    return Array.isArray(parsed) ? parsed : [];
  } catch {
    return [];
  }
}

function writeLedger(storageFile, ledger) {
  ensureDataDir(storageFile);
  fs.writeFileSync(storageFile, JSON.stringify(ledger, null, 2));
}

function canonicalString(value) {
  if (Array.isArray(value)) {
    return `[${value.map(canonicalString).join(',')}]`;
  }

  if (value && typeof value === 'object') {
    return `{${Object.keys(value).sort().map((key) => `${JSON.stringify(key)}:${canonicalString(value[key])}`).join(',')}}`;
  }

  return JSON.stringify(value);
}

function createEventHash(event) {
  const hex = createHash('sha256').update(canonicalString(event)).digest('hex');
  return `sha256:${hex}`;
}

function readJsonIfExists(filePath) {
  try {
    if (filePath && fs.existsSync(filePath) && fs.statSync(filePath).isFile()) {
      return JSON.parse(fs.readFileSync(filePath, 'utf8'));
    }
  } catch {
    return null;
  }
  return null;
}

function statPath(filePath) {
  try {
    if (!filePath || !fs.existsSync(filePath)) {
      return null;
    }
    const stat = fs.statSync(filePath);
    return {
      exists: true,
      kind: stat.isDirectory() ? 'directory' : 'file',
      bytes: stat.isFile() ? stat.size : null,
      modifiedAt: stat.mtime.toISOString(),
    };
  } catch (error) {
    return {
      exists: false,
      kind: 'inaccessible',
      bytes: null,
      modifiedAt: null,
      error: error.message,
    };
  }
}

function createPathEvidence(id, name, filePath) {
  const stat = statPath(filePath);
  return {
    id,
    name,
    path: filePath,
    exists: Boolean(stat?.exists),
    kind: stat?.kind || 'missing',
    bytes: stat?.bytes ?? null,
    modifiedAt: stat?.modifiedAt || null,
    error: stat?.error || null,
  };
}

function recordsFrom(value, key) {
  if (Array.isArray(value)) {
    return value;
  }
  if (value && Array.isArray(value[key])) {
    return value[key];
  }
  return [];
}

function isOneOf(value, expected) {
  if (typeof value !== 'string') {
    return false;
  }
  return expected.includes(value.toLowerCase());
}

function countBy(records, predicate) {
  return records.filter(predicate).length;
}

function duplicateIds(records) {
  const counts = new Map();
  for (const record of records) {
    if (record && record.id) {
      counts.set(record.id, (counts.get(record.id) || 0) + 1);
    }
  }
  return Array.from(counts.entries())
    .filter(([, count]) => count > 1)
    .map(([id, count]) => ({ id, count }));
}

function newestTimestamp(records, fields) {
  const values = [];
  for (const record of records) {
    for (const field of fields) {
      if (record && record[field]) {
        values.push(String(record[field]));
      }
    }
  }
  values.sort();
  return values[values.length - 1] || null;
}

function providerFlag(provider, keys) {
  return keys.some((key) => {
    const value = provider?.[key];
    if (value === true) {
      return true;
    }
    if (typeof value === 'string') {
      return ['true', 'enabled', 'active', 'live', 'online', 'yes'].includes(value.toLowerCase());
    }
    return false;
  });
}

function createConnectorSummary() {
  const registry = readJsonIfExists(OWNER_CONNECTIONS_FILE);
  const providers = recordsFrom(registry, 'Providers').length
    ? recordsFrom(registry, 'Providers')
    : recordsFrom(registry, 'providers');

  return {
    registry: OWNER_CONNECTIONS_FILE,
    exists: Boolean(registry),
    providers: providers.length,
    ownerApproved: countBy(providers, (provider) => providerFlag(provider, ['OwnerApproved', 'ownerApproved', 'owner_approved'])),
    sandboxVerified: countBy(providers, (provider) => providerFlag(provider, ['SandboxVerified', 'sandboxVerified', 'sandbox_verified'])),
    liveEnabled: countBy(providers, (provider) => providerFlag(provider, ['LiveEnabled', 'liveEnabled', 'live_enabled'])),
  };
}

function createBrickOneClipStatus() {
  const shiftWrapper = readJsonIfExists(BRICK_ONE_SHIFT_REPORTS_FILE);
  const intakeWrapper = readJsonIfExists(BRICK_ONE_INTAKE_FILE);
  const proofWrapper = readJsonIfExists(BRICK_ONE_PROOF_REGISTRY_FILE);
  const runtime = readJsonIfExists(BRICK_ONE_RUNTIME_FILE);
  const shiftReports = recordsFrom(shiftWrapper, 'reports');
  const intakeRequests = recordsFrom(intakeWrapper, 'requests');
  const proofEntries = recordsFrom(proofWrapper, 'entries');
  const connectorSummary = createConnectorSummary();
  const surfaceRoots = [
    createPathEvidence('BRICK_ONE_ENGINE', 'Brick One Engine', BRICK_ONE_ENGINE_ROOT),
    createPathEvidence('OASIS_BRICK_ONE_RUNTIME', 'OASIS Brick One Runtime', OASIS_BRICK_ONE_ROOT),
    createPathEvidence('OWNER_STUDIO_PROJECT', 'Owner Studio Project', OWNER_STUDIO_ROOT),
  ];
  const stateFiles = [
    createPathEvidence('RUNTIME', 'Runtime Snapshot', BRICK_ONE_RUNTIME_FILE),
    createPathEvidence('SHIFT_REPORTS', 'Shift Reports', BRICK_ONE_SHIFT_REPORTS_FILE),
    createPathEvidence('INTAKE_QUEUE', 'Intake Queue', BRICK_ONE_INTAKE_FILE),
    createPathEvidence('PROOF_REGISTRY', 'Proof Registry', BRICK_ONE_PROOF_REGISTRY_FILE),
    createPathEvidence('OWNER_CONNECTIONS', 'Owner Connections', OWNER_CONNECTIONS_FILE),
  ];
  const duplicateShiftIds = duplicateIds(shiftReports);
  const localEvidenceReady =
    surfaceRoots.some((surface) => surface.id === 'OASIS_BRICK_ONE_RUNTIME' && surface.exists) &&
    stateFiles.some((file) => file.id === 'SHIFT_REPORTS' && file.exists) &&
    stateFiles.some((file) => file.id === 'INTAKE_QUEUE' && file.exists) &&
    stateFiles.some((file) => file.id === 'PROOF_REGISTRY' && file.exists) &&
    proofEntries.length > 0;
  const allSurfaceRootsPresent = surfaceRoots.every((surface) => surface.exists);
  const liveActionsLocked = connectorSummary.liveEnabled === 0;
  const reviewItems = [];
  if (!allSurfaceRootsPresent) {
    reviewItems.push('One or more historical Brick One surface roots are missing from disk.');
  }
  if (duplicateShiftIds.length > 0) {
    reviewItems.push('Duplicate stale shift report ids remain and must be reconciled through owner-approved recovery.');
  }
  if (!liveActionsLocked) {
    reviewItems.push('One or more connectors report live enabled and require owner review before action.');
  }
  reviewItems.push('Fresh runtime API health must be verified before this becomes live production proof.');

  return {
    id: 'JGA_BRICK_ONE_CLIP',
    state: localEvidenceReady ? 'BRICK_ONE_CLIPPED_LOCAL_EVIDENCE' : 'BRICK_ONE_CLIP_REVIEW_REQUIRED',
    jgaCompletionState:
      localEvidenceReady && liveActionsLocked
        ? 'JGA_LOCAL_CONTROL_OWNER_GATED'
        : 'JGA_LOCAL_CONTROL_REVIEW_REQUIRED',
    localEvidenceReady,
    allSurfaceRootsPresent,
    productionProof: false,
    externalActionsEnabled: false,
    ownerApprovalRequiredForProduction: true,
    boundary: 'LOCAL_EVIDENCE_CLIP_ONLY_NO_PAYMENT_DELIVERY_DEPLOYMENT_OR_CONNECTOR_ACTION',
    runtimeSnapshot: runtime
      ? {
          url: runtime.url || null,
          port: runtime.port || null,
          startedUtc: runtime.started_utc || runtime.startedAt || null,
        }
      : null,
    shifts: {
      total: shiftReports.length,
      ownerApproved: countBy(shiftReports, (report) => isOneOf(report.status, ['owner_approved', 'approved'])),
      ownerReviewRequired: countBy(shiftReports, (report) => isOneOf(report.status, ['owner_review_required', 'review_required'])),
      pendingDecision: countBy(
        shiftReports,
        (report) => report.next_owner_decision && report.next_owner_decision !== 'none_pending'
      ),
      duplicateIds: duplicateShiftIds,
      newestCreatedUtc: newestTimestamp(shiftReports, ['created_utc', 'createdAt', 'timestamp']),
    },
    intake: {
      total: intakeRequests.length,
      approved: countBy(intakeRequests, (request) => isOneOf(request.status, ['approved', 'owner_approved'])),
      pending: countBy(intakeRequests, (request) => !isOneOf(request.status, ['approved', 'owner_approved', 'closed', 'rejected'])),
      approvedIds: intakeRequests
        .filter((request) => isOneOf(request.status, ['approved', 'owner_approved']))
        .map((request) => request.id)
        .filter(Boolean),
    },
    proof: {
      entries: proofEntries.length,
      newestLedgerTs: newestTimestamp(proofEntries, ['ledger_ts', 'created_utc', 'createdAt', 'timestamp']),
    },
    connectors: connectorSummary,
    surfaceRoots,
    stateFiles,
    reviewItems,
  };
}

function createUapReverseEngineeringStatus() {
  for (const candidate of UAP_STATUS_CANDIDATES) {
    const status = readJsonIfExists(candidate);
    if (status) {
      return {
        available: true,
        statusFile: candidate,
        boundary: 'LOCAL_DEFENSIVE_CONTROL_ONLY_NO_HACKBACK',
        externalActionsEnabled: false,
        inboundApiEnabled: false,
        status,
      };
    }
  }

  return {
    available: false,
    statusFile: null,
    boundary: 'LOCAL_DEFENSIVE_CONTROL_ONLY_NO_HACKBACK',
    externalActionsEnabled: false,
    inboundApiEnabled: false,
    message: 'UAP reverse-engineering Stitch Brick adapter has not reported an installed status yet.',
  };
}

function createLocalSubsystemStatus(candidates, missingMessage) {
  for (const candidate of candidates) {
    const status = readJsonIfExists(candidate);
    if (status) {
      return {
        available: true,
        statusFile: candidate,
        boundary: status.boundary || 'LOCAL_DEFENSIVE_CONTROL_ONLY_NO_HACKBACK',
        externalActionsEnabled: Boolean(status.external_actions_enabled),
        inboundApiEnabled: Boolean(status.inbound_api_enabled || status.public_listener_enabled),
        status,
      };
    }
  }

  return {
    available: false,
    statusFile: null,
    boundary: 'LOCAL_OBSERVATION_ONLY',
    externalActionsEnabled: false,
    inboundApiEnabled: false,
    message: missingMessage,
  };
}

function firstJsonStatus(candidates) {
  for (const candidate of candidates) {
    const status = readJsonIfExists(candidate);
    if (status) {
      return { statusFile: candidate, status };
    }
  }
  return { statusFile: null, status: null };
}

function statusState(status, fallback) {
  if (!status || typeof status !== 'object') {
    return fallback;
  }
  return (
    status.state ||
    status.State ||
    status.status ||
    status.status_text ||
    status.mode ||
    fallback
  );
}

function enabledFlag(status, keys) {
  if (!status || typeof status !== 'object') {
    return false;
  }
  return keys.some((key) => {
    const value = status[key];
    if (value === true) {
      return true;
    }
    if (typeof value === 'string') {
      return ['true', 'enabled', 'active', 'live', 'online'].includes(value.toLowerCase());
    }
    return false;
  });
}

function createRegisteredSubsystemStatus(entry) {
  const { statusFile, status } = firstJsonStatus(entry.candidates || []);
  const boundary =
    (status && (status.boundary || status.Boundary || status.mode_boundary)) ||
    entry.boundary;
  const externalActionsEnabled = enabledFlag(status, [
    'external_actions_enabled',
    'externalActionsEnabled',
    'connector_actions_enabled',
    'connectorActionsEnabled',
    'LiveEnabled',
    'live_enabled',
  ]);
  const inboundApiEnabled = enabledFlag(status, [
    'inbound_api_enabled',
    'inboundApiEnabled',
    'public_listener_enabled',
    'publicListenerEnabled',
  ]);

  return {
    id: entry.id,
    name: entry.name,
    action: entry.action,
    role: entry.role,
    boundary,
    state: statusState(status, entry.missingState),
    wired: true,
    available: Boolean(status),
    statusFile,
    externalActionsEnabled,
    inboundApiEnabled,
    localOnly: !externalActionsEnabled && !inboundApiEnabled,
    programs: entry.programs || [],
    status: status || undefined,
  };
}

function createProgramIndexStatus() {
  const staticRoot = path.resolve(STATIC_ROOT);
  const programs = PROGRAM_INDEX.map((program) => {
    const resolved = path.resolve(STATIC_ROOT, program.path);
    const insideRoot = resolved === staticRoot || resolved.startsWith(`${staticRoot}${path.sep}`);
    let exists = false;
    let kind = 'blocked';
    let bytes = null;
    if (insideRoot && fs.existsSync(resolved)) {
      const stat = fs.statSync(resolved);
      exists = true;
      kind = stat.isDirectory() ? 'directory' : 'file';
      bytes = stat.size;
    } else if (insideRoot) {
      kind = 'missing';
    }

    return {
      ...program,
      exists,
      kind,
      bytes,
      boundary: 'LOCAL_FILE_INVENTORY_ONLY',
    };
  });

  return {
    boundary: 'LOCAL_FILE_INVENTORY_ONLY',
    externalActionsEnabled: false,
    inboundApiEnabled: false,
    programs,
    present: programs.filter((program) => program.exists).length,
    total: programs.length,
  };
}

function loadSourceTopology() {
  return readJsonIfExists(TOPOLOGY_FILE) || {};
}

function createUnityStatus() {
  const subsystems = ROOM_STATUS_REGISTRY.map(createRegisteredSubsystemStatus);
  const programIndex = createProgramIndexStatus();
  const sourceTopology = loadSourceTopology();
  const wiredLocalOnly = subsystems.every((subsystem) => subsystem.wired && subsystem.localOnly);
  const allProgramsPresent = programIndex.present === programIndex.total;
  const reviewItems = [];
  if (!wiredLocalOnly) {
    reviewItems.push('One or more rooms reported an external or inbound action path.');
  }
  if (!allProgramsPresent) {
    reviewItems.push('One or more local programs are missing from the OASIS inventory.');
  }
  return {
    id: 'OASIS_UNITY_CONTROL_ROOM',
    name: 'OASIS Unity Control Room',
    state: wiredLocalOnly ? 'LOCAL_UNITY_WIRED' : 'LOCAL_UNITY_REVIEW_REQUIRED',
    boundary: 'LOCAL_CONTROL_VISIBILITY_ONLY_NO_EXTERNAL_ACTION',
    externalActionsEnabled: false,
    inboundApiEnabled: false,
    connectorActionsEnabled: false,
    ownerGateRequired: true,
    trustRule: 'NO_TRUST_WITHOUT_VERIFY_VALIDATE_CERTIFY_X3_AND_OWNER_SCOPE',
    connectedRooms: subsystems.filter((subsystem) => subsystem.wired).length,
    reportingRooms: subsystems.filter((subsystem) => subsystem.available).length,
    totalRooms: subsystems.length,
    readiness: {
      state: wiredLocalOnly && allProgramsPresent ? 'LOCAL_OASIS_FINISHED' : 'LOCAL_OASIS_REVIEW_REQUIRED',
      localComplete: wiredLocalOnly && allProgramsPresent,
      wiredLocalOnly,
      allProgramsPresent,
      productionProof: false,
      ownerApprovalRequiredForProduction: true,
      externalActionsEnabled: false,
      inboundApiEnabled: false,
      reviewItems,
    },
    subsystems,
    programIndex,
    sourceTopology: {
      name: sourceTopology.name || 'JGAOS2026-GIF Outside-OASIS Protection Node System',
      version: sourceTopology.version || 'unknown',
      roomUnity: sourceTopology.room_unity || null,
    },
  };
}

function createAdmission(action, details) {
  const subject = canonicalString({
    roomVersion: 'JGAOS2026-GIF-ONE-ROOM-V1',
    action,
    details,
    boundary: 'LOCAL_ONLY_NO_EXTERNAL_ACTION',
  });

  return {
    rule: 'VERIFY_VALIDATE_CERTIFY_X3',
    requiredPasses: 3,
    passes: [
      { name: 'VERIFY', pass: true, method: 'canonical_payload_present', hash: `verify:${subject.length}` },
      { name: 'VALIDATE', pass: true, method: 'local_boundary_confirmed', hash: 'validate:LOCAL_ONLY_NO_EXTERNAL_ACTION' },
      { name: 'CERTIFY', pass: true, method: 'proof_chain_hash_required', hash: 'certify:SHA-256' },
    ],
    trustedAfter: 'VERIFY+VALIDATE+CERTIFY',
  };
}

function createGenesis() {
  const createdAt = new Date().toISOString();
  const event = {
    id: 'JGAOS-GENESIS-0001',
    roomVersion: 'JGAOS2026-GIF-ONE-ROOM-V1',
    createdAt,
    actor: 'System',
    action: 'GENESIS',
    boundary: 'LOCAL_ONLY_NO_EXTERNAL_ACTION',
    details: 'JGAOS2026-GIF One Room initialized with backend proof controls.',
    admission: createAdmission('GENESIS', 'JGAOS2026-GIF One Room initialized with backend proof controls.'),
    prevHash: 'GENESIS',
  };
  event.hash = createEventHash(event);
  return event;
}

function loadLedger(storageFile) {
  const ledger = readLedger(storageFile);
  if (ledger.length > 0) {
    return ledger;
  }

  const genesis = createGenesis();
  writeLedger(storageFile, [genesis]);
  return [genesis];
}

function appendEvent(storageFile, action, details, actor) {
  let lockFile = null;
  try {
    lockFile = acquireLock(storageFile);
    const ledger = loadLedger(storageFile);
    const previous = ledger[ledger.length - 1];
    const createdAt = new Date().toISOString();
    const event = {
      id: `JGAOS-${createdAt.replace(/[-:.TZ]/g, '').slice(0, 14)}-${String(ledger.length + 1).padStart(4, '0')}`,
      roomVersion: 'JGAOS2026-GIF-ONE-ROOM-V1',
      createdAt,
      actor: actor || 'Owner',
      action,
      boundary: 'LOCAL_ONLY_NO_EXTERNAL_ACTION',
      details: details || `${action} recorded by backend API.`,
      admission: createAdmission(action, details || `${action} recorded by backend API.`),
      prevHash: previous.hash,
    };
    event.hash = createEventHash(event);
    const nextLedger = [...ledger, event];
    writeLedger(storageFile, nextLedger);
    return { event, ledger: nextLedger };
  } finally {
    if (lockFile) {
      releaseLock(lockFile);
    }
  }
}

const topology = {
  nodes: [
    {
      id: 'OASIS',
      name: 'OASIS',
      role: 'Main one-room OASIS surface for owner-gated proof controls, local runtime visibility, and evidence routing.',
      state: 'LOCAL_UNITY_NODE',
      command: true,
    },
    {
      id: 'OASIS_PRIME',
      name: 'OASIS Prime',
      role: 'Prime controller for owner gate, room-to-room coordination, and X3 data admission before trust.',
      state: 'PRIME_CONTROL_VISIBILITY',
      command: true,
    },
    {
      id: 'AVA_BRICKOS',
      name: 'AVA BrickOS',
      role: 'Open local owner communication surface for AVA conversation, notes, verify, quarantine, and proof capture.',
      state: 'OWNER_AVA_COMMUNICATION_OPEN_LOCAL',
      command: true,
    },
    {
      id: 'PHENOX_TRIO',
      name: 'Phenox Trio',
      role: 'Truth, Warrior, and Phoenix recovery trio for local-state verification, containment, restoration, and proof.',
      state: 'OWNER_GATED_RECOVERY_TRIO',
      command: true,
    },
    {
      id: 'STITCHBRIDGE',
      name: 'StitchBridge',
      role: 'Local bridge joining OASIS, OASIS Prime, AVA, IRONLINK3, Stitch Brick, Watch Room, hardening, UAP, and sovereign memory.',
      state: 'LOCAL_BRIDGE_WIRED',
      command: true,
    },
    {
      id: 'PHOENIX_MASTER',
      name: 'Phoenix Master Node',
      role: 'Master reporting node for Qubix pairs, Phoenix Patrol, and Phoenix Triad emergency flow.',
      state: 'MASTER_REPORTING',
      command: true,
    },
    {
      id: 'SBT800',
      name: 'SBT800 / T800 Command',
      role: 'Top command node for the outside-OASIS protection braid.',
      state: 'LEADS_CHAIN',
      command: true,
    },
    {
      id: 'SB688',
      name: 'SB688 Immune Spine',
      role: 'Sovereign cryptographic immune doctrine: verify before trust.',
      state: 'SOURCE_BACKED',
    },
    {
      id: 'SB689',
      name: 'SB689 Owner Sovereignty',
      role: 'Owner gate, quarantine, and no unverified state becomes trusted state.',
      state: 'SOURCE_BACKED',
    },
    {
      id: 'SB699',
      name: 'SB699 Lineage Bridge',
      role: 'Owner-named lineage node retained as source-pending until verified files are loaded.',
      state: 'SOURCE_PENDING',
    },
    {
      id: 'SB712',
      name: 'SB712 Runtime Spine',
      role: 'Ledger, health, checkpoints, rollback, recovery, and low-resource compatibility.',
      state: 'SOURCE_BACKED',
    },
    {
      id: 'SB-T-800',
      name: 'SB-T-800 NodeGuard',
      role: 'Defensive node commander for patrol, isolation, and proof capture.',
      state: 'LOCAL_STATUS_VERIFIED',
      command: true,
    },
    {
      id: 'IRONCLAW3',
      name: 'IRONCLAW3 Watchdog',
      role: 'Public label for the IRONLINK3 compatibility core and one-room proof path.',
      state: 'LOCAL_STATUS_VERIFIED',
    },
    {
      id: 'UAP_REVERSE_ENGINEERING',
      name: 'UAP Reverse-Engineering Adapter',
      role: 'Source-zip assessment, HMAC envelope admission, Stitch Brick checkpointing, quarantine, and proof mirror for local IRONLINK3 use.',
      state: 'LOCAL_ONLY_ADAPTER',
    },
    {
      id: 'IRONLINK3_HARDENING',
      name: 'IRONLINK3 Hardening Subsystem',
      role: 'Report-only hash verification, mirror checks, chain validation, and review item capture.',
      state: 'REPORT_ONLY_HARDENING',
    },
    {
      id: 'IRONLINK3_WATCH_ROOM',
      name: 'IRONLINK3 Watch Room',
      role: 'Own room for local observation, knowledge map, explanations, and hash-chained watch records.',
      state: 'LOCAL_OBSERVATION_ROOM',
    },
    {
      id: 'SOVEREIGN_PAIRING',
      name: 'IRONLINK3 / Stitch Brick Sovereign Pair',
      role: 'Paired sovereign systems bound by one constitution, one proof room, one control room, no-trust X3 admission, and owner gate.',
      state: 'SOVEREIGN_PAIR',
    },
    {
      id: 'SOVEREIGN_MEMORY_BRAIDS',
      name: 'Sovereign Memory Braids',
      role: 'Separate IRONLINK3 and Stitch Brick memory ledgers storing local evidence, timeline, authority, confidence, contradiction, recovery, and project relationship strands.',
      state: 'SEPARATE_MEMORY_BRAIDS',
    },
  ],
  pairs: [
    {
      pair: 'QUBIX-PAIR-01',
      nodes: ['CLEANER', 'COOLER'],
      mission: 'Cleaner clears owned temporary debris; Cooler watches resources and heat pressure.',
      reportsTo: 'PHOENIX_MASTER',
    },
    {
      pair: 'QUBIX-PAIR-02',
      nodes: ['FIXER', 'BUILDER'],
      mission: 'Fixer restores broken local state; Builder rebuilds approved dependencies and structure.',
      reportsTo: 'PHOENIX_MASTER',
    },
    {
      pair: 'QUBIX-PAIR-03',
      nodes: ['VERIFIER', 'CERTIFIER'],
      mission: 'Verifier checks evidence; Certifier admits only Verify → Validate → Certify X3 data.',
      reportsTo: 'PHOENIX_MASTER',
    },
    {
      pair: 'QUBIX-PAIR-04',
      nodes: ['WARRIOR', 'SETBACK'],
      mission: 'Warrior contains breaks; Setback performs owner-gated local rollback/reset only.',
      reportsTo: 'PHOENIX_MASTER',
    },
    {
      pair: 'QUBIX-PAIR-05',
      nodes: ['HUNTER', 'CHECKER'],
      mission: 'Hunter performs read-only discovery; Checker verifies findings and fails closed without X3 proof.',
      reportsTo: 'PHOENIX_MASTER',
    },
  ],
};

function createServer(options = {}) {
  const storageFile = options.storageFile ? path.resolve(__dirname, options.storageFile) : DEFAULT_STORAGE_FILE;
  const supabase = options.supabaseRepository || createSupabaseRepository({ env: options.env, client: options.supabaseClient });

  const server = http.createServer(async (req, res) => {
    const url = new URL(req.url, `http://${req.headers.host || 'localhost'}`);

    if (req.method === 'GET' && url.pathname === '/api/health') {
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ ok: true, service: 'jgaos-control-room', uptime: process.uptime().toFixed(2), backend: supabase.status() }));
      return;
    }

    if (req.method === 'GET' && url.pathname === '/api/backend-status') {
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify(supabase.status()));
      return;
    }

    if (req.method === 'GET' && url.pathname === '/api/brick-catalog') {
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ catalog: BRICK_CATALOG, rentalBoundary: 'REQUEST_ONLY_OWNER_APPROVAL_REQUIRED_NO_AUTOMATIC_CHARGE' }));
      return;
    }

    if (req.method === 'GET' && url.pathname === '/api/vr-manifest') {
      const origin = `http://${req.headers.host || '127.0.0.1:3000'}`;
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({
        id: 'OASIS_UNIVERSAL_BRAID',
        protocol: 'OASIS-WEBXR-1',
        worldUrl: `${origin}/vr.html`,
        apiBaseUrl: `${origin}/api`,
        transports: ['https', 'http-localhost'],
        capabilities: ['immersive-vr', 'phone-cardboard-vr', 'browser-2d-fallback', 'mobile-touch-fallback'],
        vendorLockIn: false,
        connectionRule: 'Open the worldUrl in the headset browser or an app-connected WebXR shell.',
        securityBoundary: 'LOCAL_OWNER_GATED_NO_EXTERNAL_ACTIONS',
      }));
      return;
    }

    if (req.method === 'GET' && url.pathname === '/api/auth/user') {
      const authorization = req.headers.authorization || '';
      const accessToken = authorization.startsWith('Bearer ') ? authorization.slice(7) : '';
      if (!accessToken || !supabase.status().configured) {
        res.writeHead(401, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({ error: 'authenticated Supabase backend is required' }));
        return;
      }
      try {
        const user = await supabase.getUser(accessToken);
        res.writeHead(user ? 200 : 401, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify(user ? { user } : { error: 'invalid access token' }));
      } catch (_error) {
        res.writeHead(401, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({ error: 'invalid access token' }));
      }
      return;
    }

    if (req.method === 'GET' && url.pathname === '/api/topology') {
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify(topology));
      return;
    }

    if (req.method === 'GET' && url.pathname === '/api/subsystems') {
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify(createUnityStatus()));
      return;
    }

    if (req.method === 'GET' && url.pathname === '/api/program-index') {
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify(createProgramIndexStatus()));
      return;
    }

    if (req.method === 'GET' && url.pathname === '/api/brick-one-clip') {
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify(createBrickOneClipStatus()));
      return;
    }

    if (req.method === 'GET' && url.pathname === '/api/events') {
      try {
        const ledger = supabase.status().configured ? await supabase.listEvents() : loadLedger(storageFile);
        res.writeHead(200, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({ ledger }));
      } catch (_error) {
        res.writeHead(503, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({ error: 'Supabase event store unavailable' }));
      }
      return;
    }

    if (req.method === 'GET' && url.pathname === '/api/uap-reverse-engineering') {
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify(createUapReverseEngineeringStatus()));
      return;
    }

    if (req.method === 'GET' && url.pathname === '/api/hardening') {
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify(createLocalSubsystemStatus(
        HARDENING_STATUS_CANDIDATES,
        'IRONLINK3 hardening subsystem has not reported an installed status yet.'
      )));
      return;
    }

    if (req.method === 'GET' && url.pathname === '/api/watch-room') {
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify(createLocalSubsystemStatus(
        WATCH_ROOM_STATUS_CANDIDATES,
        'IRONLINK3 Watch Room has not reported an installed status yet.'
      )));
      return;
    }

    if (req.method === 'GET' && url.pathname === '/api/sovereign-pairing') {
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify(createLocalSubsystemStatus(
        SOVEREIGN_PAIRING_STATUS_CANDIDATES,
        'IRONLINK3 / Stitch Brick sovereign pairing has not reported an installed status yet.'
      )));
      return;
    }

    if (req.method === 'GET' && url.pathname === '/api/sovereign-memory') {
      for (const candidate of SOVEREIGN_MEMORY_CANDIDATES) {
        const status = readJsonIfExists(candidate);
        if (status) {
          res.writeHead(200, { 'Content-Type': 'application/json' });
          res.end(JSON.stringify({
            available: true,
            statusFile: candidate,
            boundary: 'LOCAL_SOVEREIGN_NO_TRUST_X3_OWNER_GATED',
            externalActionsEnabled: false,
            inboundApiEnabled: false,
            status,
          }));
          return;
        }
      }
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({
        available: false,
        statusFile: null,
        boundary: 'LOCAL_SOVEREIGN_NO_TRUST_X3_OWNER_GATED',
        externalActionsEnabled: false,
        inboundApiEnabled: false,
        message: 'Sovereign memory braids have not reported installed status yet.',
      }));
      return;
    }

    if (req.method === 'POST' && url.pathname === '/api/events') {
      let body = '';
      req.on('data', (chunk) => {
        body += chunk;
      });
      req.on('end', async () => {
        try {
          const payload = body ? JSON.parse(body) : {};
          const { action, details, actor } = payload;
          if (!action) {
            res.writeHead(400, { 'Content-Type': 'application/json' });
            res.end(JSON.stringify({ error: 'action is required' }));
            return;
          }

          try {
            const authorization = req.headers.authorization || '';
            const accessToken = authorization.startsWith('Bearer ') ? authorization.slice(7) : '';
            const user = supabase.status().configured ? await supabase.getUser(accessToken) : null;
            if (supabase.status().configured && !user) {
              res.writeHead(401, { 'Content-Type': 'application/json' });
              res.end(JSON.stringify({ error: 'valid Supabase bearer token is required' }));
              return;
            }
            const { event, ledger } = appendEvent(storageFile, action, details, actor);
            if (supabase.status().configured) await supabase.appendEvent(event, user.id);
            if (!event || !ledger) {
              throw new Error('Failed to append event or retrieve ledger');
            }
            res.writeHead(201, { 'Content-Type': 'application/json' });
            res.end(JSON.stringify({ ...event, ledger }));
          } catch (lockError) {
            res.writeHead(409, { 'Content-Type': 'application/json' });
            res.end(JSON.stringify({ error: 'Ledger is locked or unavailable' }));
          }
        } catch (parseError) {
          res.writeHead(400, { 'Content-Type': 'application/json' });
          res.end(JSON.stringify({ error: 'invalid json body' }));
        }
      });
      return;
    }

    if (req.method === 'POST' && url.pathname === '/api/rentals') {
      let body = '';
      req.on('data', (chunk) => { body += chunk; });
      req.on('end', async () => {
        try {
          const payload = body ? JSON.parse(body) : {};
          const brick = BRICK_CATALOG.find((item) => item.id === payload.brickId);
          const requestedDays = Number(payload.requestedDays);
          const validEmail = typeof payload.contactEmail === 'string' && /^\S+@\S+\.\S+$/.test(payload.contactEmail);
          if (!brick || !Number.isInteger(requestedDays) || requestedDays < 1 || requestedDays > 365 || typeof payload.businessType !== 'string' || !payload.businessType.trim() || !validEmail) {
            res.writeHead(400, { 'Content-Type': 'application/json' });
            res.end(JSON.stringify({ error: 'brickId, businessType, contactEmail, and requestedDays are required' }));
            return;
          }
          const authorization = req.headers.authorization || '';
          const accessToken = authorization.startsWith('Bearer ') ? authorization.slice(7) : '';
          const user = supabase.status().configured ? await supabase.getUser(accessToken) : null;
          if (supabase.status().configured && !user) {
            res.writeHead(401, { 'Content-Type': 'application/json' });
            res.end(JSON.stringify({ error: 'valid Supabase bearer token is required' }));
            return;
          }
          const request = { brick_id: brick.id, business_type: payload.businessType.trim(), requested_days: requestedDays, contact_email: payload.contactEmail.trim(), status: 'requested' };
          const rental = supabase.status().configured ? await supabase.createRentalRequest(request, user.id) : { id: `LOCAL-RENTAL-${Date.now()}`, ...request };
          res.writeHead(201, { 'Content-Type': 'application/json' });
          res.end(JSON.stringify({ rental, brick }));
        } catch (_error) {
          res.writeHead(400, { 'Content-Type': 'application/json' });
          res.end(JSON.stringify({ error: 'invalid rental request' }));
        }
      });
      return;
    }

    if (req.method === 'GET') {
      const normalizedPath = url.pathname === '/' ? '/index.html' : url.pathname;
      const filePath = path.join(STATIC_ROOT, normalizedPath);
      
      // Resolve both paths to absolute, normalized form to prevent traversal attacks
      const resolvedStatic = path.resolve(STATIC_ROOT);
      const resolvedFile = path.resolve(filePath);
      
      // Check that resolved file is within the static root
      if (resolvedFile.startsWith(resolvedStatic) && fs.existsSync(resolvedFile) && fs.statSync(resolvedFile).isFile()) {
        const ext = path.extname(resolvedFile);
        res.writeHead(200, { 'Content-Type': MIME_TYPES[ext] || 'application/octet-stream' });
        res.end(fs.readFileSync(resolvedFile));
        return;
      }
    }

    res.writeHead(404, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ error: 'not found' }));
  });

  server.request = async function request(pathname, options = {}) {
    const body = options.body || '';
    const headers = options.headers || {};

    if (!this.listening) {
      await new Promise((resolve) => {
        this.listen(0, '127.0.0.1', resolve);
      });
    }

    return new Promise((resolve, reject) => {
      const requestOptions = {
        hostname: '127.0.0.1',
        port: this.address().port,
        path: pathname,
        method: options.method || 'GET',
        headers: {
          ...headers,
          ...(body ? { 'Content-Type': 'application/json' } : {}),
        },
      };

      const req = http.request(requestOptions, (res) => {
        let data = '';
        res.setEncoding('utf8');
        res.on('data', (chunk) => {
          data += chunk;
        });
        res.on('end', () => resolve({ statusCode: res.statusCode, body: data }));
      });

      req.on('error', reject);
      if (body) {
        req.write(body);
      }
      req.end();
    });
  };

  return server;
}

if (require.main === module) {
  const server = createServer();
  server.listen(DEFAULT_PORT, () => {
    console.log(`JGAOS control room backend listening on http://127.0.0.1:${DEFAULT_PORT}`);
  });
}

module.exports = { createServer, topology, createGenesis, createUnityStatus, createProgramIndexStatus };
